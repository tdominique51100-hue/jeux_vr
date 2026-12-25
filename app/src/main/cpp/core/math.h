#pragma once
#include <algorithm>
#include <cmath>

constexpr float PI = 3.14159265f;
inline float clampf(float v, float a, float b) { return v < a ? a : v > b ? b : v; }
inline float lerpf(float a, float b, float t) { return a + (b - a) * t; }
inline float smooth(float t) { t = clampf(t, 0, 1); return t * t * (3 - 2 * t); }
inline float rad(float d) { return d * PI / 180; }
// Moves v towards target with an exponential response that does not depend on the frame rate.
inline float damp(float v, float target, float rate, float dt) { return lerpf(target, v, std::exp(-rate * dt)); }

struct Vec3 {
    float x = 0, y = 0, z = 0;
    Vec3 operator+(Vec3 o) const { return {x + o.x, y + o.y, z + o.z}; }
    Vec3 operator-(Vec3 o) const { return {x - o.x, y - o.y, z - o.z}; }
    Vec3 operator*(float s) const { return {x * s, y * s, z * s}; }
    Vec3 operator-() const { return {-x, -y, -z}; }
    Vec3& operator+=(Vec3 o) { return *this = *this + o; }
    Vec3& operator-=(Vec3 o) { return *this = *this - o; }
};
inline float dot(Vec3 a, Vec3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline Vec3 cross(Vec3 a, Vec3 b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
inline float len(Vec3 a) { return std::sqrt(dot(a, a)); }
inline Vec3 norm(Vec3 a, Vec3 fallback = {0, 0, -1}) { float l = len(a); return l > 1e-6f ? a * (1 / l) : fallback; }
inline Vec3 lerp(Vec3 a, Vec3 b, float t) { return a + (b - a) * t; }

struct Quat {
    float x = 0, y = 0, z = 0, w = 1;
    static Quat axis(Vec3 a, float r) { float s = std::sin(r / 2); a = norm(a); return {a.x * s, a.y * s, a.z * s, std::cos(r / 2)}; }
    static Quat yaw(float r) { return axis({0, 1, 0}, r); }
    static Quat pitch(float r) { return axis({1, 0, 0}, r); }
    Quat conj() const { return {-x, -y, -z, w}; }
    Quat operator*(Quat b) const {
        return {w * b.x + x * b.w + y * b.z - z * b.y, w * b.y - x * b.z + y * b.w + z * b.x,
                w * b.z + x * b.y - y * b.x + z * b.w, w * b.w - x * b.x - y * b.y - z * b.z};
    }
    Vec3 rot(Vec3 v) const { Vec3 q{x, y, z}, t = cross(q, v) * 2; return v + t * w + cross(q, t); }
    Vec3 forward() const { return rot({0, 0, -1}); }
    Vec3 right() const { return rot({1, 0, 0}); }
    Vec3 up() const { return rot({0, 1, 0}); }
    // Heading of the gaze; stays stable when looking straight up or down.
    float heading() const {
        Vec3 f = forward();
        if (std::fabs(f.y) > 0.95f) f = up() * (f.y > 0 ? -1.f : 1.f);
        return std::atan2(-f.x, -f.z);
    }
};
inline Quat normalize(Quat q) {
    float l = std::sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w);
    return l > 1e-6f ? Quat{q.x / l, q.y / l, q.z / l, q.w / l} : Quat{};
}
inline Quat nlerp(Quat a, Quat b, float t) {
    float s = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w < 0 ? -1.f : 1.f;
    return normalize({lerpf(a.x, b.x * s, t), lerpf(a.y, b.y * s, t), lerpf(a.z, b.z * s, t), lerpf(a.w, b.w * s, t)});
}

struct Mat4 {
    float m[16] = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1};  // column-major
    Mat4 operator*(const Mat4& b) const {
        Mat4 r;
        for (int c = 0; c < 4; c++)
            for (int i = 0; i < 4; i++) {
                float s = 0;
                for (int k = 0; k < 4; k++) s += m[k * 4 + i] * b.m[c * 4 + k];
                r.m[c * 4 + i] = s;
            }
        return r;
    }
    Vec3 point(Vec3 p) const {
        return {m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12], m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13],
                m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14]};
    }
    static Mat4 basis(Vec3 x, Vec3 y, Vec3 z, Vec3 t) {
        Mat4 r;
        float v[16] = {x.x, x.y, x.z, 0, y.x, y.y, y.z, 0, z.x, z.y, z.z, 0, t.x, t.y, t.z, 1};
        std::copy(v, v + 16, r.m);
        return r;
    }
    static Mat4 trs(Vec3 t, Quat q, Vec3 s = {1, 1, 1}) {
        return basis(q.rot({s.x, 0, 0}), q.rot({0, s.y, 0}), q.rot({0, 0, s.z}), t);
    }
    // Inverse of a rotation + translation matrix.
    Mat4 rigidInverse() const {
        Vec3 x{m[0], m[1], m[2]}, y{m[4], m[5], m[6]}, z{m[8], m[9], m[10]}, t{m[12], m[13], m[14]};
        return basis({x.x, y.x, z.x}, {x.y, y.y, z.y}, {x.z, y.z, z.z}, {-dot(x, t), -dot(y, t), -dot(z, t)});
    }
    // l, r, b, t are tangents of the half angles.
    static Mat4 frustum(float l, float r, float b, float t, float n, float f) {
        Mat4 p;
        float v[16] = {2 / (r - l), 0, 0, 0, 0, 2 / (t - b), 0, 0, (r + l) / (r - l), (t + b) / (t - b), -(f + n) / (f - n), -1, 0, 0, -2 * f * n / (f - n), 0};
        std::copy(v, v + 16, p.m);
        return p;
    }
    static Mat4 ortho(float l, float r, float b, float t, float n, float f) {
        Mat4 p;
        float v[16] = {2 / (r - l), 0, 0, 0, 0, 2 / (t - b), 0, 0, 0, 0, -2 / (f - n), 0, -(r + l) / (r - l), -(t + b) / (t - b), -(f + n) / (f - n), 1};
        std::copy(v, v + 16, p.m);
        return p;
    }
};

struct Rng {
    unsigned s = 0x9E3779B9;
    float unit() { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return (s & 0xFFFFFF) / 16777216.f; }
    float range(float a, float b) { return a + (b - a) * unit(); }
};
