#include "mixer.h"
#include <cstring>

std::vector<float> Mixer::decode(const Bytes& b, int& ch) {
    static const int STEP[89] = {7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767};
    static const int NEXT[8] = {-1, -1, -1, -1, 2, 4, 6, 8};
    ch = 1;
    if (b.size() < 16 || memcmp(b.data(), "ADP1", 4)) return {};
    uint32_t h[3];
    memcpy(h, &b[4], 12);
    ch = int(h[1]);
    size_t n = h[2], per = (n + 1) / 2;
    if (ch < 1 || ch > 2 || b.size() < 16 + per * ch) return {};
    std::vector<float> out(n * ch);
    for (int c = 0; c < ch; c++) {
        int pred = 0, idx = 0;
        const uint8_t* d = &b[16 + per * c];
        for (size_t i = 0; i < n; i++) {
            int code = i & 1 ? d[i / 2] >> 4 : d[i / 2] & 15, s = STEP[idx];
            int diff = s >> 3;
            if (code & 4) diff += s;
            if (code & 2) diff += s >> 1;
            if (code & 1) diff += s >> 2;
            pred = std::min(32767, std::max(-32768, code & 8 ? pred - diff : pred + diff));
            idx = std::min(88, std::max(0, idx + NEXT[code & 7]));
            out[i * ch + c] = pred / 32768.f;
        }
    }
    return out;
}

int Mixer::clip(const std::string& name) {
    auto it = index_.find(name);
    if (it != index_.end()) return it->second;
    int id = -1;
    if (clipCount_ < int(clips_.size())) {
        Clip c;
        Bytes b = read_("audio/" + name + ".adp");
        c.data = decode(b, c.channels);
        uint32_t rate = RATE;
        if (b.size() > 8) memcpy(&rate, &b[4], 4);
        c.step = clampf(float(rate) / RATE, 0.1f, 2);
        c.frames = int(c.data.size()) / c.channels;
        if (c.frames > 2) { id = clipCount_++; clips_[id] = std::move(c); }
        else LOGE("son absent : %s", name.c_str());
    }
    return index_[name] = id;
}
float Mixer::seconds(const std::string& name) { int c = clip(name); return c < 0 ? 0 : float(clips_[c].frames) / (RATE * clips_[c].step); }

void Mixer::play(const std::string& name, const Play& p) { int c = clip(name); if (c >= 0) push({Cmd::Start, c, p}); }

void Mixer::push(const Cmd& c) {
    unsigned h = head_.load(std::memory_order_relaxed);
    if (h - tail_.load(std::memory_order_acquire) >= ring_.size()) return;  // full: drop a sound rather than block
    ring_[h % ring_.size()] = c;
    head_.store(h + 1, std::memory_order_release);
}

void Mixer::listener(Vec3 p, Quat q) {
    float v[7] = {p.x, p.y, p.z, q.x, q.y, q.z, q.w};
    for (int i = 0; i < 7; i++) ear_[i].store(v[i], std::memory_order_relaxed);
}

void Mixer::render(float* out, int frames) {
    std::fill(out, out + frames * 2, 0.f);
    unsigned t = tail_.load(std::memory_order_relaxed);
    for (; t != head_.load(std::memory_order_acquire); t++) {
        const Cmd& c = ring_[t % ring_.size()];
        if (c.type == Cmd::Start) {
            Voice* v = nullptr;
            for (auto& x : voices_) if (!x.clip) { v = &x; break; }
            if (!v) for (auto& x : voices_) if (!x.p.loop && !x.p.voice && (!v || x.at > v->at)) v = &x;  // steal the oldest effect
            if (v) { *v = {}; v->clip = &clips_[c.clip]; v->p = c.p; if (c.p.music) { v->fade = 0; v->fadeStep = 1.f / RATE; } }
        } else for (auto& x : voices_) {
            bool m = c.type == Cmd::StopAll || (c.type == Cmd::StopMusic && x.p.music) || (c.type == Cmd::StopVoices && x.p.voice);
            if (x.clip && m) x.fadeStep = -(x.p.music ? 0.7f : 20.f) / RATE;
        }
    }
    tail_.store(t, std::memory_order_release);

    float e[7];
    for (int i = 0; i < 7; i++) e[i] = ear_[i].load(std::memory_order_relaxed);
    Vec3 ear{e[0], e[1], e[2]};
    Quat q = normalize({e[3], e[4], e[5], e[6]});
    float slow = slow_, master = master_, music = musicGain_;
    int start = echoAt_;
    for (auto& v : voices_) {
        if (!v.clip) continue;
        const Clip& c = *v.clip;
        float gl = v.p.gain, gr = v.p.gain, dl = 0, dr = 0, cutL = 1, cutR = 1, echo = v.p.echo;
        if (v.p.music) { gl *= music; gr *= music; echo = 0; }
        if (v.p.spatial) {
            Vec3 d = v.p.pos - ear;
            float dist = len(d);
            Vec3 l = q.conj().rot(norm(d));
            float side = clampf(l.x, -1, 1), att = 1 / (1 + dist * (v.p.voice ? 0.07f : 0.11f));
            float pan = side * PI / 2;
            float delay = 0.00033f * (std::sin(pan) + pan) * 0.77f * RATE;  // Woodworth head model
            dl = std::fmax(0.f, delay); dr = std::fmax(0.f, -delay);
            float rear = l.z > 0 ? 1 - 0.25f * l.z : 1;
            gl *= att * rear * (1 - 0.55f * std::fmax(0.f, side)); gr *= att * rear * (1 + 0.55f * std::fmin(0.f, side));
            float air = 1 / (1 + dist * 0.012f);
            cutL = clampf(air * (1 - 0.72f * std::fmax(0.f, side)) * (rear * 1.2f - 0.2f), 0.08f, 1);
            cutR = clampf(air * (1 + 0.72f * std::fmin(0.f, side)) * (rear * 1.2f - 0.2f), 0.08f, 1);
            echo *= 1 + dist * 0.05f;
        }
        if (v.fresh) { v.gl = gl; v.gr = gr; v.fresh = false; }
        float sl = (gl - v.gl) / frames, sr = (gr - v.gr) / frames;
        dl *= c.step; dr *= c.step;
        double rate = c.step * v.p.pitch * (v.p.music || v.p.voice ? 1.f : slow);
        for (int i = 0; i < frames; i++) {
            v.fade = std::fmin(1.f, v.fade + v.fadeStep);
            if (v.fade < 0) { v.clip = nullptr; break; }
            auto sample = [&](double at, int ch) -> float {
                if (at < 0) return 0;
                size_t k = size_t(at);
                if (k + 1 >= size_t(c.frames)) { if (!v.p.loop) return 0; return c.data[(k % c.frames) * c.channels + ch]; }
                float f = float(at - k);
                return c.data[k * c.channels + ch] * (1 - f) + c.data[(k + 1) * c.channels + ch] * f;
            };
            float a = sample(v.at - dl, 0), b = sample(v.at - dr, c.channels - 1);
            v.lp[0] += (a - v.lp[0]) * cutL; v.lp[1] += (b - v.lp[1]) * cutR;
            v.gl += sl; v.gr += sr;
            float L = v.lp[0] * v.gl * v.fade, R = v.lp[1] * v.gr * v.fade;
            out[i * 2] += L; out[i * 2 + 1] += R;
            if (echo > 0) {  // slap-back between the two sides of the street
                int w = start + i;
                echo_[0][(w + 6100) % ECHO] += R * echo * 0.5f; echo_[1][(w + 7900) % ECHO] += L * echo * 0.5f;
            }
            v.at += rate;
            if (v.at >= c.frames + 40) { if (v.p.loop) v.at = std::fmod(v.at, double(c.frames)); else { v.clip = nullptr; break; } }
        }
    }
    for (int i = 0; i < frames; i++) {
        int r = (start + i) % ECHO;
        for (int ch = 0; ch < 2; ch++) {
            echoLp_[ch] += (echo_[ch][r] - echoLp_[ch]) * 0.32f;
            echo_[ch][r] = 0;
            float x = echoLp_[ch];
            out[i * 2 + ch] += x;
            echo_[1 - ch][(r + 9700 + ch * 1300) % ECHO] += x * 0.42f;
        }
        // Limiter: fast attack, slow release, then a soft knee as a safety net.
        float peak = std::fmax(std::fabs(out[i * 2]), std::fabs(out[i * 2 + 1])) * master;
        float want = peak > 0.9f ? 0.9f / peak : 1;
        limit_ += (want - limit_) * (want < limit_ ? 0.2f : 0.00015f);
        for (int ch = 0; ch < 2; ch++) out[i * 2 + ch] = std::tanh(out[i * 2 + ch] * master * limit_ * 1.05f) * 0.97f;
    }
    echoAt_ = (start + frames) % ECHO;
}
