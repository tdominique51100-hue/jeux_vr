#include "lens.h"
#include <cmath>

namespace {
constexpr float MAX_TAN = 1.19f;  // ~50 degrees: beyond this the lens shows nothing useful
constexpr float CHROMA[3] = {-0.006f, 0, 0.014f};
struct Centre { float x, y; };  // lens axis on the screen, metres from the screen centre
Centre lensCentre(const Settings& s, int eye) {
    return {(eye ? 1 : -1) * s.ipdMm * 0.0005f + s.offsetXMm * 0.001f, s.offsetYMm * 0.001f};
}
}

float distort(float r, float k1, float k2) { float q = r * r; return r * (1 + q * (k1 + k2 * q)); }

float undistort(float r, float k1, float k2) {
    float x = r / (1 + k1 * r * r);
    for (int i = 0; i < 12; i++) {
        float q = x * x;
        x -= (distort(x, k1, k2) - r) / (1 + 3 * k1 * q + 5 * k2 * q * q);
    }
    return x;
}

EyeFov eyeFov(const Settings& s, const ScreenInfo& scr, int eye) {
    Centre c = lensCentre(s, eye);
    float d = s.lensDistMm * 0.001f * s.imageScale;
    auto edge = [&](float m) { return std::fmin(distort(std::fmax(m, 0.002f) / d, s.k1, s.k2), MAX_TAN); };
    float left = eye ? c.x : scr.widthM / 2 + c.x, right = eye ? scr.widthM / 2 - c.x : -c.x;
    return {-edge(left), edge(right), -edge(scr.heightM / 2 + c.y), edge(scr.heightM / 2 - c.y)};
}

std::vector<WarpVertex> warpMesh(const Settings& s, const ScreenInfo& scr, int eye, const EyeFov& f) {
    Centre c = lensCentre(s, eye);
    float d = s.lensDistMm * 0.001f * s.imageScale;
    std::vector<WarpVertex> out;
    out.reserve((WARP_N + 1) * (WARP_N + 1));
    for (int j = 0; j <= WARP_N; j++)
        for (int i = 0; i <= WARP_N; i++) {
            float sx = (eye ? 0.f : -1.f) + float(i) / WARP_N, sy = -1 + 2.f * j / WARP_N;
            float tx = (sx * scr.widthM / 2 - c.x) / d, ty = (sy * scr.heightM / 2 - c.y) / d;
            float r = std::sqrt(tx * tx + ty * ty), k = r > 1e-5f ? distort(r, s.k1, s.k2) / r : 1;
            WarpVertex v{sx, sy, {}, {}, 1};
            for (int ch = 0; ch < 3; ch++) {
                float q = k * (1 + CHROMA[ch] * r * r);
                v.u[ch] = (tx * q - f.l) / (f.r - f.l);
                v.v[ch] = (ty * q - f.b) / (f.t - f.b);
            }
            float e = std::fmin(std::fmin(v.u[1], 1 - v.u[1]), std::fmin(v.v[1], 1 - v.v[1]));
            v.fade = std::fmin(std::fmax(e / 0.04f, -1.f), 1.f);  // soft edge, black outside
            out.push_back(v);
        }
    return out;
}
