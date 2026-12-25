#include "fx.h"

void Fx::puff(Vec3 p, Vec3 dir, Color c, int n, float speed, float size, float life, float spread) {
    for (int i = 0; i < n; i++) {
        Vec3 r{rng_.range(-1, 1), rng_.range(-1, 1), rng_.range(-1, 1)};
        add({p, (dir + r * spread) * (speed * rng_.range(0.4f, 1.2f)), c, size * rng_.range(0.7f, 1.3f), size * 2.2f, 0, life * rng_.range(0.7f, 1.3f), 0, rng_.unit(), -0.25f, 2.6f});
    }
}
void Fx::muzzle(Vec3 p, Vec3 d, float s) {
    add({p + d * 0.08f * s, {}, {1, 0.72f, 0.35f, 1}, 0.16f * s, 1.2f, 0, 0.05f, 4, 0, 0, 0});
    for (int i = 0; i < 6; i++) add({p + d * (0.04f * i * s), d * 3.f + Vec3{rng_.range(-1, 1), rng_.range(-1, 1), rng_.range(-1, 1)}, {1, 0.55f, 0.2f, 0.9f}, 0.05f * s, 0.5f, 0, 0.06f, 4, 0, 0, 2});
    puff(p, d, {0.85f, 0.83f, 0.8f, 0.42f}, 5, 1.7f * s, 0.055f * s, 1.5f, 0.22f);  // black powder: thick white smoke
}
void Fx::explosion(Vec3 p, float s) {
    blast_ = 1; blastAt_ = p;
    add({p + Vec3{0, s * 0.2f, 0}, {}, {1, 0.8f, 0.45f, 1}, s * 0.5f, s * 6, 0, 0.16f, 4, 0, 0, 0});
    for (int i = 0; i < 16; i++) add({p + Vec3{rng_.range(-1, 1), rng_.range(0, 1.2f), rng_.range(-1, 1)} * (s * 0.16f), Vec3{rng_.range(-1, 1), rng_.range(0.2f, 1.4f), rng_.range(-1, 1)} * (s * 0.9f), {1, 0.5f, 0.15f, 1}, s * 0.14f, s * 0.6f, 0, 0.45f, 4, 0, -0.1f, 3});
    puff(p, {0, 0.8f, 0}, {0.10f, 0.09f, 0.08f, 0.85f}, 14, s * 0.7f, s * 0.20f, 3.2f, 0.9f);
    puff(p, {0, 0.2f, 0}, {0.60f, 0.48f, 0.36f, 0.6f}, 12, s * 1.1f, s * 0.13f, 2.2f, 1.2f);
    for (int i = 0; i < 34; i++) add({p, {rng_.range(-6, 6), rng_.range(2, 10), rng_.range(-6, 6)}, i % 3 ? Color{0.2f, 0.14f, 0.09f, 1} : Color{1, 0.55f, 0.2f, 1}, rng_.range(0.015f, 0.05f), 0, 0, 1.7f, i % 3 ? 3.f : 4.f, 0, 1, 0.25f});
}
void Fx::rain(std::vector<QuadVertex>& out, Vec3 eye, float time, Quat head) const {
    // Drops fall in a box that follows the player; each one keeps its own column and phase.
    auto h = [](int i, float k) { float v = std::sin(i * k) * 43758.547f; return v - std::floor(v); };
    Vec3 right = head.right();
    right.y = 0; right = norm(right, {1, 0, 0});
    for (int i = 0; i < 420; i++) {
        auto wrapTo = [](float v, float c, float r) { return c + std::remainder(v - c, 2 * r); };
        float x = wrapTo(h(i, 12.9898f) * 24, eye.x, 12), z = wrapTo(h(i, 78.233f) * 24, eye.z, 12), y = eye.y + 6 - std::fmod(h(i, 37.719f) * 9 + time * 9.5f, 9.f);
        if (std::fabs(x - eye.x) + std::fabs(z - eye.z) < 1.2f) continue;
        Renderer::quad(out, {x, y, z}, right * 0.004f, {0.03f, 0.17f, 0}, {0.55f, 0.62f, 0.75f, 0.20f}, 1);
    }
}
void Fx::dust(Vec3 eye, float dt) {
    if (rng_.unit() < dt * 5) add({eye + Vec3{rng_.range(-16, 4), rng_.range(-1.5f, -0.6f), rng_.range(-26, 6)}, {rng_.range(1.2f, 2.6f), 0.12f, rng_.range(-0.3f, 0.3f)}, {0.72f, 0.56f, 0.40f, 0.20f}, rng_.range(0.5f, 1.1f), 0.5f, 0, 5, 0, rng_.unit(), 0, 0.05f});
}
void Fx::locomotive(Vec3 c, float dt) {
    if (rng_.unit() < dt * 9) add({c + Vec3{rng_.range(-.1f, .1f), 0.2f, 0}, {rng_.range(-.5f, .5f), rng_.range(1.6f, 2.6f), 9}, {0.16f, 0.155f, 0.15f, 0.5f}, 0.5f, 0.9f, 0, 4.5f, 0, rng_.unit(), -0.10f, 0.02f});
    if (rng_.unit() < dt * 8) add({c, {rng_.range(-1, 1), rng_.range(1.5f, 4), 9}, {1, 0.45f, 0.12f, 1}, 0.022f, 0, 0, 2.2f, 4, 0, 0.02f, 0.05f});
}
void Fx::burn(Vec3 p, float size, float dt) {
    if (rng_.unit() < dt * 5) add({p + Vec3{rng_.range(-.5f, .5f) * size, size * 1.3f, rng_.range(-.5f, .5f) * size}, {rng_.range(.1f, .5f), 1.5f, rng_.range(-.2f, .2f)}, {0.10f, 0.09f, 0.085f, 0.42f}, size * 0.45f, 0.6f, 0, 5.5f, 0, rng_.unit(), -0.12f, 0.12f});
    if (rng_.unit() < dt * 7) add({p + Vec3{rng_.range(-.5f, .5f) * size, size * 0.6f, rng_.range(-.5f, .5f) * size}, {rng_.range(-.4f, .8f), rng_.range(1.2f, 2.8f), rng_.range(-.4f, .4f)}, {1, 0.45f, 0.12f, 1}, 0.022f, 0, 0, 2.2f, 4, 0, -0.1f, 0.3f});
}
void Fx::event(const Event& e) {
    auto chips = [&](Color c, int n, float size) {
        for (int i = 0; i < n; i++) add({e.pos, e.dir * rng_.range(1, 3.5f) + Vec3{rng_.range(-1.6f, 1.6f), rng_.range(0, 2.6f), rng_.range(-1.6f, 1.6f)}, c, size * rng_.range(0.5f, 1.4f), 0, 0, 0.9f, 3, 0, 1, 0.3f});
    };
    switch (e.type) {
        case Ev::ImpactWood: puff(e.pos, e.dir, {0.62f, 0.5f, 0.36f, 0.5f}, 4, 1.2f, 0.06f, 0.8f, 0.5f); chips({0.55f, 0.38f, 0.2f, 1}, 7, 0.014f); marks_.push_back({e.pos + e.dir * 0.01f, e.dir, 0.018f}); break;
        case Ev::ImpactStone: puff(e.pos, e.dir, {0.7f, 0.66f, 0.6f, 0.55f}, 5, 1.5f, 0.07f, 0.9f, 0.5f); chips({0.5f, 0.47f, 0.42f, 1}, 5, 0.012f); marks_.push_back({e.pos + e.dir * 0.01f, e.dir, 0.02f}); break;
        case Ev::ImpactMetal: for (int i = 0; i < 9; i++) add({e.pos, e.dir * 3.f + Vec3{rng_.range(-3, 3), rng_.range(-1, 4), rng_.range(-3, 3)}, {1, 0.7f, 0.3f, 1}, 0.012f, 0, 0, 0.4f, 4, 0, 1, 0.5f}); break;
        case Ev::ImpactDirt: puff(e.pos, {0, 1, 0}, {0.66f, 0.5f, 0.35f, 0.6f}, 7, 2.f, 0.09f, 1.3f, 0.35f); chips({0.4f, 0.3f, 0.2f, 1}, 4, 0.014f); break;
        case Ev::ImpactBody: puff(e.pos, -e.dir, {0.35f, 0.03f, 0.02f, 0.6f}, 4, 0.9f, 0.05f, 0.45f, 0.5f); break;
        case Ev::Blast: explosion(e.pos, float(e.value) * 0.8f); break;
        case Ev::Rope: chips({0.5f, 0.4f, 0.25f, 1}, 16, 0.012f); break;
        case Ev::Glass: chips({0.35f, 0.6f, 0.4f, 0.9f}, 22, 0.017f); break;
        case Ev::ShotEnemy: if (len(e.dir) > 0) muzzle(e.pos, e.dir, 1.2f); break;
        default: break;
    }
    if (marks_.size() > 60) marks_.erase(marks_.begin());
}
void Fx::step(float dt) {
    blast_ = std::fmax(0.f, blast_ - dt * 2.6f);
    for (auto& p : parts_) {
        p.age += dt;
        p.v = p.v * std::exp(-p.drag * dt) + Vec3{0, -9.81f * p.gravity * dt, 0} * (p.kind == 0 ? 0.3f : 1.f);
        p.p += p.v * dt;
        if (p.p.y < 0.01f && p.gravity > 0) { p.p.y = 0.01f; p.v = {}; }
        p.size += p.grow * dt * (p.kind == 0 ? std::exp(-p.age) : 1.f);
    }
    parts_.erase(std::remove_if(parts_.begin(), parts_.end(), [](auto& p) { return p.age >= p.life; }), parts_.end());
}
void Fx::build(std::vector<QuadVertex>& out, Quat head, Vec3 eye, const World& w) const {
    for (auto& m : marks_) {
        Vec3 r = norm(cross(std::fabs(m.n.y) > 0.9f ? Vec3{1, 0, 0} : Vec3{0, 1, 0}, m.n)), u = cross(m.n, r);
        Renderer::quad(out, m.p, r * m.size, u * m.size, {0.02f, 0.015f, 0.01f, 0.95f}, 3);
    }
    std::vector<const Part*> order;
    for (auto& p : parts_) order.push_back(&p);
    std::sort(order.begin(), order.end(), [&](auto a, auto b) { return len(a->p - eye) > len(b->p - eye); });
    // Billboards face the eye without rolling with the head, otherwise smoke visibly twists in stereo.
    for (auto p : order) {
        Vec3 f = norm(p->p - eye), r = norm(cross(f, {0, 1, 0}), head.right()), u = cross(r, f);
        Color c = p->c;
        float t = p->age / p->life;
        c.a *= p->kind == 0 ? std::fmin(1.f, p->age * 14) * (1 - t) * (1 - t) : 1 - t * t;
        float near = len(p->p - eye);
        if (p->kind == 0) c.a *= clampf((near - 0.25f) / 0.6f, 0, 1);
        Renderer::quad(out, p->p, r * p->size, u * p->size, c, p->kind, p->seed);
    }
    for (auto& t : w.tracers) {
        Vec3 d = t.b - t.a;
        float L = len(d), head_ = clampf(t.age / 0.12f, 0, 1);
        if (L < 1) continue;
        Vec3 a = t.a + d * std::fmax(0.f, head_ - 0.25f), b = t.a + d * std::fmin(1.f, head_ + 0.15f), m = (a + b) * 0.5f;
        Vec3 side = norm(cross(d, m - eye)) * (t.enemy ? 0.012f : 0.008f);
        Renderer::quad(out, m, (b - a) * 0.5f, side, {1, 0.8f, 0.5f, t.enemy ? 0.75f : 0.4f}, 1);
    }
}
