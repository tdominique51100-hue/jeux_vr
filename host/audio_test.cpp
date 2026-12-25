#include <cstdio>
#include <cstring>
#include "../app/src/main/cpp/audio/mixer.h"
static int fails = 0;
#define CHECK(c) do { if (!(c)) { fails++; printf("ÉCHEC %d %s\n", __LINE__, #c); } } while (0)
int main() {
    // One second of a loud square wave, hand-made in the ADPCM container
    Bytes b(16 + 24000, 0);
    memcpy(b.data(), "ADP1", 4);
    uint32_t h[3] = {48000, 1, 48000};
    memcpy(&b[4], h, 12);
    for (int i = 0; i < 24000; i++) b[16 + i] = (i / 50) & 1 ? 0xFF : 0x77;
    int ch;
    auto pcm = Mixer::decode(b, ch);
    CHECK(pcm.size() == 48000 && ch == 1);
    b.resize(100); CHECK(Mixer::decode(b, ch).empty());  // truncated file
    b.assign(16 + 24000, 0); memcpy(b.data(), "ADP1", 4); memcpy(&b[4], h, 12);
    for (int i = 0; i < 24000; i++) b[16 + i] = (i / 50) & 1 ? 0xFF : 0x77;
    auto energy = [&](Vec3 pos, Quat head, float& L, float& R, int n = 1, float gain = 0.3f) {
        Mixer m;
        m.load([&](const std::string&) { return b; });
        m.listener({}, head);
        for (int i = 0; i < n; i++) m.play("x", {pos, gain, 1, true, false, false, false, 0});
        std::vector<float> out(960 * 2);
        L = R = 0;
        float peak = 0;
        for (int k = 0; k < 20; k++) { m.render(out.data(), 960); for (int i = 0; i < 960; i++) { L += out[i * 2] * out[i * 2]; R += out[i * 2 + 1] * out[i * 2 + 1]; peak = std::fmax(peak, std::fabs(out[i * 2])); } }
        return peak;
    };
    float L, R, L2, R2;
    energy({5, 0, 0}, {}, L, R); CHECK(R > L * 2);
    energy({-5, 0, 0}, {}, L, R); CHECK(L > R * 2);
    energy({5, 0, 0}, Quat::yaw(PI), L, R); CHECK(L > R * 2);   // turning round swaps the sides
    energy({0, 0, -2}, {}, L, R); energy({0, 0, -40}, {}, L2, R2); CHECK(L > L2 * 4 && std::fabs(L - R) < L * 0.05f);
    CHECK(energy({0, 0, -1}, {}, L, R, 40, 2) <= 1.f && std::isfinite(L));  // 40 shots at once stay under full scale
    puts(fails ? "ÉCHEC audio" : "ok    audio");
    return fails != 0;
}
