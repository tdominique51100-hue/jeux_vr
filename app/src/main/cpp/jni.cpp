#include <aaudio/AAudio.h>
#include <android/asset_manager_jni.h>
#include <jni.h>
#include <atomic>
#include <memory>
#include <thread>
#include "app/app.h"

namespace {
std::unique_ptr<App> app;
AAssetManager* assets = nullptr;
jobject assetsRef = nullptr;

Bytes readAsset(const std::string& name) {
    AAsset* a = AAssetManager_open(assets, name.c_str(), AASSET_MODE_BUFFER);
    if (!a) return {};
    Bytes b(size_t(AAsset_getLength64(a)));
    int n = AAsset_read(a, b.data(), b.size());
    AAsset_close(a);
    if (n != int(b.size())) return {};
    return b;
}

// Audio output. The stream dies when headphones are plugged or a Bluetooth headset connects: it is then reopened.
AAudioStream* stream = nullptr;
std::atomic<bool> audioBroken{false}, audioWanted{false};

aaudio_data_callback_result_t audioData(AAudioStream*, void*, void* out, int32_t frames) {
    app->mixer.render(static_cast<float*>(out), frames);
    return AAUDIO_CALLBACK_RESULT_CONTINUE;
}
void audioError(AAudioStream*, void*, aaudio_result_t) { audioBroken = true; }

void audioClose() {
    if (!stream) return;
    AAudioStream_requestStop(stream);
    AAudioStream_close(stream);
    stream = nullptr;
}
void audioOpen() {
    audioClose();
    audioBroken = false;
    AAudioStreamBuilder* b = nullptr;
    if (AAudio_createStreamBuilder(&b) != AAUDIO_OK) return;
    AAudioStreamBuilder_setFormat(b, AAUDIO_FORMAT_PCM_FLOAT);
    AAudioStreamBuilder_setChannelCount(b, 2);
    AAudioStreamBuilder_setSampleRate(b, Mixer::RATE);
    AAudioStreamBuilder_setPerformanceMode(b, AAUDIO_PERFORMANCE_MODE_LOW_LATENCY);
    AAudioStreamBuilder_setUsage(b, AAUDIO_USAGE_GAME);
    AAudioStreamBuilder_setDataCallback(b, audioData, nullptr);
    AAudioStreamBuilder_setErrorCallback(b, audioError, nullptr);
    aaudio_result_t r = AAudioStreamBuilder_openStream(b, &stream);
    AAudioStreamBuilder_delete(b);
    if (r != AAUDIO_OK) { LOGE("audio : %s", AAudio_convertResultToText(r)); stream = nullptr; return; }
    AAudioStream_setBufferSizeInFrames(stream, AAudioStream_getFramesPerBurst(stream) * 2);
    AAudioStream_requestStart(stream);
}
}

#define JNI(ret, name) extern "C" JNIEXPORT ret JNICALL Java_com_redhollow_vr_Native_##name

JNI(void, create)(JNIEnv* env, jobject, jobject mgr, jstring saved) {
    if (app) return;  // activity recreated in the same process: keep the game
    assetsRef = env->NewGlobalRef(mgr);
    assets = AAssetManager_fromJava(env, assetsRef);
    app = std::make_unique<App>();
    const char* s = env->GetStringUTFChars(saved, nullptr);
    app->start(readAsset, s);
    env->ReleaseStringUTFChars(saved, s);
}
JNI(void, surfaceCreated)(JNIEnv*, jobject, jboolean freshContext) { if (freshContext) app->glLost(); app->glCreated(); }
JNI(void, surfaceChanged)(JNIEnv*, jobject, jint w, jint h, jfloat wm, jfloat hm) { app->glResized({wm, hm, w, h}); }

// q: game rotation vector (device to east-north-up); w: angular speed in the device frame, rad/s
JNI(void, frame)(JNIEnv*, jobject, jfloat dt, jfloat qx, jfloat qy, jfloat qz, jfloat qw, jfloat wx, jfloat wy, jfloat wz, jfloat ahead, jboolean flipped) {
    if (audioBroken && audioWanted) audioOpen();
    Quat q = normalize({qx, qy, qz, qw});
    Vec3 w{wx, wy, wz};
    float a = len(w) * ahead;  // where the head will be when the image reaches the eyes
    if (a > 1e-5f && a < 0.5f) q = normalize(q * Quat::axis(w, a));
    Quat screen = Quat::axis({0, 0, 1}, flipped ? PI / 2 : -PI / 2);
    app->frame(dt, Quat::pitch(-PI / 2) * q * screen);
}
JNI(void, key)(JNIEnv*, jobject, jint source, jint code, jboolean down) { app->input.rawKey(source, code, down); }
JNI(void, axis)(JNIEnv*, jobject, jint axis, jfloat v) { app->input.rawAxis(axis, v); }
JNI(void, touch)(JNIEnv*, jobject) { app->input.touch(); }
JNI(void, back)(JNIEnv*, jobject) { app->input.requestPause(); }
JNI(void, controllerLost)(JNIEnv*, jobject) { app->controllerLost(); }
JNI(void, thermal)(JNIEnv*, jobject, jint s) { app->thermal(s); }
JNI(jint, fps)(JNIEnv*, jobject) { return app->wantedFps(); }
JNI(void, info)(JNIEnv* env, jobject, jstring t) {
    const char* s = env->GetStringUTFChars(t, nullptr);
    app->diagnostics = s;
    env->ReleaseStringUTFChars(t, s);
}
JNI(void, resume)(JNIEnv*, jobject) { audioWanted = true; audioOpen(); }
JNI(void, pause)(JNIEnv*, jobject) { audioWanted = false; audioClose(); }
JNI(void, suspend)(JNIEnv*, jobject) { app->suspend(); }
// Packed as duration << 16 | amplitude; 0 when nothing to play.
JNI(jint, haptic)(JNIEnv*, jobject) {
    int best = 0;
    for (auto& h : app->takeHaptics()) best = std::max(best, h.ms << 16 | h.amplitude);
    return best;
}
JNI(jstring, save)(JNIEnv* env, jobject) { std::string s; return app->takeSave(s) ? env->NewStringUTF(s.c_str()) : nullptr; }
