#pragma once
#include <array>
#include <atomic>
#include <map>
#include <string>
#include <vector>
#include "../core/assets.h"
#include "../core/math.h"

// 48 kHz stereo mixer with headphone spatialisation: interaural delay, head shadow, distance and echo.
// play()/stop() run on the game thread; render() runs on the audio thread and never locks or allocates.
class Mixer {
public:
    static constexpr int RATE = 48000;
    struct Play { Vec3 pos; float gain = 1, pitch = 1; bool spatial = true, loop = false, music = false, voice = false; float echo = 0.25f; };

    void load(AssetReader r) { read_ = std::move(r); }
    bool has(const std::string& name) { return clip(name) >= 0; }
    float seconds(const std::string& name);
    void play(const std::string& name, const Play& p);
    void stopMusic() { push({Cmd::StopMusic, -1, {}}); }
    void stopVoices() { push({Cmd::StopVoices, -1, {}}); }
    void stopAll() { push({Cmd::StopAll, -1, {}}); }
    void listener(Vec3 pos, Quat head);
    void setVolume(float master, float music) { master_ = master; musicGain_ = music; }
    void setSlow(float rate) { slow_ = rate; }   // slow motion lowers the pitch of effects
    void render(float* out, int frames);          // interleaved stereo

    // "ADP1", u32 rate (voices and long loops are stored at a lower one), u32 channels, u32 samples per channel, then 4-bit IMA ADPCM, channels one after the other
    static std::vector<float> decode(const Bytes& b, int& channels);

private:
    struct Clip { std::vector<float> data; int channels = 1; int frames = 0; float step = 1; };
    struct Cmd { enum Type { Start, StopMusic, StopVoices, StopAll } type; int clip; Play p; };
    struct Voice { const Clip* clip = nullptr; Play p; double at = 0; float gl = 0, gr = 0, lp[2]{}, fade = 1, fadeStep = 0; bool fresh = true; };
    int clip(const std::string& name);
    void push(const Cmd& c);

    AssetReader read_;
    std::map<std::string, int> index_;
    std::array<Clip, 480> clips_;   // fixed storage: the audio thread keeps pointers into it
    int clipCount_ = 0;
    std::array<Cmd, 256> ring_;
    std::atomic<unsigned> head_{0}, tail_{0};
    std::array<Voice, 48> voices_;
    std::atomic<float> master_{1}, musicGain_{0.6f}, slow_{1};
    std::array<std::atomic<float>, 7> ear_{};
    static constexpr int ECHO = 1 << 15;
    std::array<float, ECHO> echo_[2]{};
    int echoAt_ = 0;
    float echoLp_[2]{}, limit_ = 1;
};
