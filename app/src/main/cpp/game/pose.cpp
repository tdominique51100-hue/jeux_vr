#include "pose.h"

namespace {
Pose makeRest() {
    Pose r;
    auto& p = r.p;
    p[J_PELVIS] = {0, 0.95f, 0}; p[J_SPINE] = {0, 1.10f, 0}; p[J_CHEST] = {0, 1.28f, 0}; p[J_NECK] = {0, 1.50f, 0}; p[J_HEAD] = {0, 1.76f, 0};
    for (int s = 0; s < 2; s++) {
        float x = s ? 1.f : -1.f;  // facing -Z: the left side is -X
        int a = s ? J_SHR : J_SHL, l = s ? J_HIR : J_HIL;
        p[a] = {x * 0.18f, 1.44f, 0}; p[a + 1] = {x * 0.38f, 1.24f, 0}; p[a + 2] = {x * 0.56f, 1.06f, 0}; p[a + 3] = {x * 0.68f, 0.94f, 0};
        p[l] = {x * 0.10f, 0.92f, 0}; p[l + 1] = {x * 0.11f, 0.50f, -0.01f}; p[l + 2] = {x * 0.12f, 0.08f, 0.02f}; p[l + 3] = {x * 0.13f, 0.02f, -0.18f};
    }
    return r;
}
struct BoneDef { int a, b; };
const BoneDef DEF[BONES] = {{J_PELVIS, J_SPINE}, {J_SPINE, J_CHEST}, {J_CHEST, J_NECK}, {J_NECK, J_HEAD},
                            {J_SHL, J_ELL}, {J_ELL, J_WRL}, {J_WRL, J_HAL}, {J_SHR, J_ELR}, {J_ELR, J_WRR}, {J_WRR, J_HAR},
                            {J_HIL, J_KNL}, {J_KNL, J_ANL}, {J_ANL, J_TOL}, {J_HIR, J_KNR}, {J_KNR, J_ANR}, {J_ANR, J_TOR}};
float restLen(int a, int b) { return len(restPose().p[a] - restPose().p[b]); }

// Middle joint of a two-bone chain; target is pulled in when out of reach.
Vec3 ik(Vec3 root, Vec3& target, float l1, float l2, Vec3 pole) {
    Vec3 d = target - root;
    float L = clampf(len(d), std::fabs(l1 - l2) + 0.01f, l1 + l2 - 0.004f);
    Vec3 dir = norm(d);
    target = root + dir * L;
    float a = (l1 * l1 - l2 * l2 + L * L) / (2 * L), h = std::sqrt(std::fmax(0.f, l1 * l1 - a * a));
    Vec3 side = norm(pole - dir * dot(pole, dir), {0, 0, -1});
    return root + dir * a + side * h;
}
// Smallest rotation taking a to b (unit vectors).
Quat between(Vec3 a, Vec3 b) {
    float d = dot(a, b);
    if (d < -0.9999f) return Quat::axis(cross(a, std::fabs(a.x) < 0.8f ? Vec3{1, 0, 0} : Vec3{0, 1, 0}), PI);
    Vec3 c = cross(a, b);
    return normalize({c.x, c.y, c.z, 1 + d});
}
}

Pose& restPose() { static Pose r = makeRest(); return r; }

std::array<Mat4, BONES> boneMatrices(const Pose& pose) {
    const auto& p = pose.p;
    const auto& r = restPose().p;
    // Body frames from hips and shoulders carry the twist; limbs swing from them.
    auto frame = [](Vec3 right, Vec3 up) {
        Vec3 y = norm(up, {0, 1, 0}), x = norm(right - y * dot(right, y), {1, 0, 0});
        return Mat4::basis(x, y, cross(x, y), {});
    };
    auto quatOf = [](const Mat4& m) {
        Quat q;
        float t = m.m[0] + m.m[5] + m.m[10];
        if (t > 0) { float s = std::sqrt(t + 1) * 2; q = {(m.m[6] - m.m[9]) / s, (m.m[8] - m.m[2]) / s, (m.m[1] - m.m[4]) / s, s / 4}; }
        else if (m.m[0] > m.m[5] && m.m[0] > m.m[10]) { float s = std::sqrt(1 + m.m[0] - m.m[5] - m.m[10]) * 2; q = {s / 4, (m.m[1] + m.m[4]) / s, (m.m[8] + m.m[2]) / s, (m.m[6] - m.m[9]) / s}; }
        else if (m.m[5] > m.m[10]) { float s = std::sqrt(1 + m.m[5] - m.m[0] - m.m[10]) * 2; q = {(m.m[1] + m.m[4]) / s, s / 4, (m.m[6] + m.m[9]) / s, (m.m[8] - m.m[2]) / s}; }
        else { float s = std::sqrt(1 + m.m[10] - m.m[0] - m.m[5]) * 2; q = {(m.m[8] + m.m[2]) / s, (m.m[6] + m.m[9]) / s, s / 4, (m.m[1] - m.m[4]) / s}; }
        return normalize(q);
    };
    auto body = [&](Vec3 right, Vec3 up, Vec3 rr, Vec3 ru) { return quatOf(frame(right, up)) * quatOf(frame(rr, ru)).conj(); };
    Quat hips = body(p[J_HIR] - p[J_HIL], p[J_SPINE] - p[J_PELVIS], r[J_HIR] - r[J_HIL], r[J_SPINE] - r[J_PELVIS]);
    Quat chest = body(p[J_SHR] - p[J_SHL], p[J_NECK] - p[J_CHEST], r[J_SHR] - r[J_SHL], r[J_NECK] - r[J_CHEST]);
    std::array<Quat, BONES> q;
    auto swing = [&](int bone, Quat parent) {
        Vec3 restDir = norm(r[DEF[bone].b] - r[DEF[bone].a]), dir = norm(p[DEF[bone].b] - p[DEF[bone].a]);
        q[bone] = normalize(between(parent.rot(restDir), dir) * parent);
    };
    q[B_PELVIS] = hips;
    q[B_CHEST] = chest;
    swing(B_SPINE, nlerp(hips, chest, 0.5f));
    swing(B_NECKHEAD, chest);
    for (int b : {B_UARML, B_UARMR}) { swing(b, chest); swing(b + 1, q[b]); swing(b + 2, q[b + 1]); }
    for (int b : {B_THIGHL, B_THIGHR}) { swing(b, hips); swing(b + 1, q[b]); swing(b + 2, q[b + 1]); }
    std::array<Mat4, BONES> out;
    for (int b = 0; b < BONES; b++) out[b] = Mat4::trs(p[DEF[b].a], q[b]);
    return out;
}

std::array<Mat4, BONES> skinMatrices(const Pose& pose) {
    auto m = boneMatrices(pose);
    for (int b = 0; b < BONES; b++) {
        Vec3 o = restPose().p[DEF[b].a];
        m[b] = m[b] * Mat4::trs(-o, {});
    }
    return m;
}

Pose animate(const PoseInput& in) {
    const auto& r = restPose().p;
    Pose out;
    auto& p = out.p;
    float stride = clampf(in.speed / 3.2f, 0, 1), phase = in.walkPhase;
    float kneel = in.kneel ? 1.f : 0.f, c = std::fmax(in.crouch, kneel);
    float hipH = lerpf(r[J_PELVIS].y - 0.03f, 0.50f, c) + std::sin(phase * 2) * 0.025f * stride;
    float bend = lerpf(0.05f, 0.35f, in.crouch) + stride * 0.18f + kneel * 0.35f + in.flinch * 0.3f;  // forward lean, rad
    // Local space: -Z forward, +X right. Turned into the world at the end.
    Vec3 pelvis{in.lean * 0.7f, hipH, 0};
    float twist = in.longGun ? -0.45f * in.aim : 0.22f * in.aim;
    twist += std::sin(phase) * 0.12f * stride;
    Quat torso = Quat::yaw(twist) * Quat::pitch(-bend) * Quat::axis({0, 0, 1}, -in.lean * 0.35f);
    auto up = [&](int j) { return pelvis + torso.rot(r[j] - r[J_PELVIS]); };
    p[J_PELVIS] = pelvis;
    for (int j : {J_SPINE, J_CHEST, J_NECK}) p[j] = up(j);
    float br = std::sin(in.breath) * 0.006f;
    for (int j : {J_SHL, J_SHR}) { p[j] = up(j); p[j].y += br; }

    Quat world = Quat::yaw(in.yaw), inv = world.conj();
    Vec3 look = inv.rot(in.aimAt - in.root);
    Vec3 aimDir = norm(look - p[J_NECK] - Vec3{0, 0.05f, 0});
    Vec3 headUp = norm(lerp(Vec3{0, 1, 0}, torso.rot({0, 1, 0}), 0.4f) + aimDir * 0.12f + Vec3{0, 0, in.kneel ? -0.5f : 0.f});
    p[J_HEAD] = p[J_NECK] + headUp * restLen(J_NECK, J_HEAD);

    // Legs
    float th = restLen(J_HIL, J_KNL), sh = restLen(J_KNL, J_ANL), ft = restLen(J_ANL, J_TOL);
    for (int s = 0; s < 2; s++) {
        int h = s ? J_HIR : J_HIL;
        float x = s ? 1.f : -1.f, ph = phase + (s ? PI : 0);
        p[h] = pelvis + Quat::yaw(twist * 0.3f).rot(r[h] - r[J_PELVIS]);
        float lift = std::fmax(0.f, std::cos(ph)) * 0.16f * stride;
        Vec3 ankle{x * lerpf(0.13f, 0.17f, c) + in.lean * 0.3f, r[h + 2].y + lift, -std::sin(ph) * 0.38f * stride};
        ankle.z += lerpf(s ? 0.08f : -0.10f, s ? 0.30f : -0.22f, c) * (1 - stride);
        if (in.kneel && s) ankle = {0.14f, 0.09f, 0.42f};
        Vec3 pole{x * 0.18f, 0, -1};
        p[h + 1] = ik(p[h], ankle, th, sh, pole);
        p[h + 2] = ankle;
        Vec3 toe = norm(Vec3{x * 0.15f, (r[h + 3].y - r[h + 2].y) / ft - lift * 2.5f, -1});
        if (in.kneel && s) toe = {0.05f, -0.55f, 0.83f};
        p[h + 3] = ankle + norm(toe) * ft;
    }

    // Arms
    float ua = restLen(J_SHL, J_ELL), fa = restLen(J_ELL, J_WRL), ha = restLen(J_WRL, J_HAL);
    Vec3 kick = aimDir * (-0.07f * in.recoil) + Vec3{0, 0.10f * in.recoil, 0};
    Vec3 shoulder = p[J_SHR], eye = p[J_NECK] + Vec3{0, 0.13f, 0};
    Vec3 wrR, wrL, dirR, dirL;
    if (in.longGun) {
        Vec3 high = shoulder + aimDir * 0.24f + Vec3{-0.03f, -0.02f, 0}, low = shoulder + Vec3{-0.02f, -0.34f, -0.24f};
        Vec3 gunLow = norm({-0.75f, -0.15f, -0.65f});
        dirR = norm(lerp(gunLow, aimDir, in.aim));
        wrR = lerp(low, high, in.aim) + kick;
        wrL = wrR + dirR * 0.36f + Vec3{0, 0.01f, 0};
        dirL = norm(dirR + Vec3{0.3f, 0.3f, 0});
    } else {
        Vec3 high = eye + aimDir * 0.56f + Vec3{0.05f, -0.09f, 0}, low = p[J_HIR] + Vec3{0.16f, 0.02f, -0.12f};
        float a = in.duel ? in.draw : in.aim;
        if (stride > 0.05f && !in.duel) low += Vec3{0, 0.12f, std::sin(phase) * 0.22f * stride - 0.1f};
        wrR = lerp(low, high, smooth(a)) + Vec3{0, std::sin(a * PI) * 0.05f, 0} + kick;
        dirR = norm(lerp(Vec3{-0.05f, -1, -0.25f}, aimDir + Vec3{0, in.recoil * 0.5f, 0}, smooth(a)));
        Vec3 rest = p[J_HIL] + Vec3{-0.17f, 0.0f, -0.08f - std::sin(phase) * 0.24f * stride};
        wrL = in.duel || in.kneel ? rest : lerp(rest, wrR + Vec3{-0.05f, -0.05f, 0.02f}, smooth(a));
        dirL = in.duel || in.kneel ? norm({0.05f, -1, -0.3f}) : norm(lerp(Vec3{0.05f, -1, -0.2f}, dirR + Vec3{0.4f, 0, 0}, smooth(a)));
    }
    if (in.kneel) { wrL = p[J_CHEST] + torso.rot({0.05f, -0.06f, -0.14f}); dirL = {1, 0, 0}; wrR = {0.32f, 0.20f, -0.32f}; dirR = {0, -0.5f, -0.8f}; }
    p[J_ELR] = ik(shoulder, wrR, ua, fa, {0.55f, -1, 0.35f});
    p[J_WRR] = wrR; p[J_HAR] = wrR + norm(dirR) * ha;
    p[J_ELL] = ik(p[J_SHL], wrL, ua, fa, {-0.55f, -1, 0.25f});
    p[J_WRL] = wrL; p[J_HAL] = wrL + norm(dirL) * ha;

    if (in.lying) {  // propped against a wall: sitting, back tilted, legs out
        Vec3 pv{0, 0.16f, 0};
        Quat back = Quat::pitch(0.42f);
        for (int j : {J_PELVIS, J_SPINE, J_CHEST, J_NECK, J_SHL, J_SHR}) p[j] = pv + back.rot(r[j] - r[J_PELVIS]);
        for (int j : {J_SHL, J_SHR}) p[j].y += br * 2;
        p[J_HEAD] = p[J_NECK] + norm({0.02f, 1, -0.12f + br * 6}) * restLen(J_NECK, J_HEAD);
        for (int s = 0; s < 2; s++) {
            int h = s ? J_HIR : J_HIL;
            float x = s ? 1.f : -1.f;
            p[h] = pv + Vec3{x * 0.1f, -0.03f, -0.02f};
            Vec3 an = s ? Vec3{0.26f, 0.08f, -0.86f} : Vec3{-0.2f, 0.08f, -0.55f};
            p[h + 1] = ik(p[h], an, th, sh, {x * 0.4f, 1, 0});
            p[h + 2] = an; p[h + 3] = an + norm({x * 0.4f, 0.9f, -0.35f}) * ft;
        }
        Vec3 l = pv + Vec3{0.03f, 0.18f, -0.17f}, rr = pv + Vec3{0.42f, -0.08f, -0.16f};
        p[J_ELL] = ik(p[J_SHL], l, ua, fa, {-1, -0.6f, 0.1f}); p[J_WRL] = l; p[J_HAL] = l + Vec3{1, 0, 0.05f} * ha;
        p[J_ELR] = ik(p[J_SHR], rr, ua, fa, {1, -0.4f, 0.4f}); p[J_WRR] = rr; p[J_HAR] = rr + norm({0.3f, -0.1f, -1}) * ha;
    }
    for (auto& v : p) v = in.root + world.rot(v);
    return out;
}

void Ragdoll::start(const Pose& pose, Vec3 velocity, Joint hit, Vec3 impulse) {
    age = acc = 0;
    p = pose.p;
    constexpr float dt = 1 / 120.f;
    for (int j = 0; j < JOINTS; j++) {
        // The impulse fades with the distance to the wound, so a head shot whips the head back first.
        float w = std::exp(-len(p[j] - p[hit]) * 3.2f);
        prev[j] = p[j] - (velocity + impulse * w) * dt;
    }
}

void Ragdoll::step(float frame, float ground) {
    struct Link { int a, b; float min; };
    // min = 1: rigid; below 1: may fold down to that fraction (keeps the body from collapsing on itself).
    static const Link L[] = {
        {J_PELVIS, J_SPINE, 1}, {J_SPINE, J_CHEST, 1}, {J_CHEST, J_NECK, 1}, {J_NECK, J_HEAD, 1}, {J_PELVIS, J_CHEST, .93f}, {J_SPINE, J_NECK, .93f}, {J_CHEST, J_HEAD, .86f},
        {J_SHL, J_SHR, 1}, {J_SHL, J_NECK, 1}, {J_SHR, J_NECK, 1}, {J_SHL, J_CHEST, 1}, {J_SHR, J_CHEST, 1}, {J_SHL, J_PELVIS, .9f}, {J_SHR, J_PELVIS, .9f}, {J_SHL, J_HIR, .85f}, {J_SHR, J_HIL, .85f}, {J_HEAD, J_SHL, .8f}, {J_HEAD, J_SHR, .8f},
        {J_HIL, J_HIR, 1}, {J_HIL, J_PELVIS, 1}, {J_HIR, J_PELVIS, 1}, {J_HIL, J_SPINE, 1}, {J_HIR, J_SPINE, 1},
        {J_SHL, J_ELL, 1}, {J_ELL, J_WRL, 1}, {J_WRL, J_HAL, 1}, {J_SHL, J_WRL, .35f}, {J_ELL, J_HAL, .75f},
        {J_SHR, J_ELR, 1}, {J_ELR, J_WRR, 1}, {J_WRR, J_HAR, 1}, {J_SHR, J_WRR, .35f}, {J_ELR, J_HAR, .75f},
        {J_HIL, J_KNL, 1}, {J_KNL, J_ANL, 1}, {J_ANL, J_TOL, 1}, {J_HIL, J_ANL, .5f}, {J_KNL, J_TOL, .9f}, {J_SPINE, J_KNL, .6f},
        {J_HIR, J_KNR, 1}, {J_KNR, J_ANR, 1}, {J_ANR, J_TOR, 1}, {J_HIR, J_ANR, .5f}, {J_KNR, J_TOR, .9f}, {J_SPINE, J_KNR, .6f},
        {J_KNL, J_KNR, -1}, {J_ANL, J_ANR, -1}};
    age += frame;
    if (age > 6) return;  // settled: frozen for the rest of the mission
    acc += frame * 120;  // fixed steps, so slow motion really slows the fall
    int n = std::min(8, int(acc));
    acc -= n;
    constexpr float dt = 1 / 120.f;
    const auto& r = restPose().p;
    for (int s = 0; s < n; s++) {
        for (int j = 0; j < JOINTS; j++) {
            Vec3 v = (p[j] - prev[j]) * (age > 3 ? 0.95f : 0.994f);
            prev[j] = p[j];
            p[j] += v + Vec3{0, -9.81f * dt * dt, 0};
        }
        for (int it = 0; it < 10; it++) {
            for (auto& l : L) {
                Vec3 d = p[l.b] - p[l.a];
                float dist = std::fmax(len(d), 1e-4f), rest = len(r[l.b] - r[l.a]);
                float want = l.min < 0 ? std::fmax(dist, 0.13f) : l.min >= 1 ? rest : clampf(dist, rest * l.min, rest * 1.0f);
                Vec3 c = d * ((dist - want) / dist * 0.5f);
                p[l.a] += c; p[l.b] -= c;
            }
            for (int j = 0; j < JOINTS; j++) {
                float rad = j == J_PELVIS || j == J_CHEST || j == J_SPINE ? 0.12f : j == J_HEAD || j == J_NECK ? 0.10f : 0.05f;
                if (p[j].y < ground + rad) {
                    p[j].y = ground + rad;
                    prev[j].x = lerpf(prev[j].x, p[j].x, 0.12f);  // friction
                    prev[j].z = lerpf(prev[j].z, p[j].z, 0.12f);
                }
            }
        }
    }
}
