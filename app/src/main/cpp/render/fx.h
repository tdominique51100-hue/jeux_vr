#pragma once
#include "../game/world.h"
#include "renderer.h"

// Smoke, dust, sparks, splinters and flames. Purely visual: the rules never read it.
class Fx {
public:
    void clear() { parts_.clear(); marks_.clear(); }
    void event(const Event& e);
    void step(float dt);
    void muzzle(Vec3 p, Vec3 dir, float size);
    void explosion(Vec3 p, float size);
    void rain(std::vector<QuadVertex>& out, Vec3 eye, float time, Quat head) const;
    void dust(Vec3 eye, float dt);
    void locomotive(Vec3 chimney, float dt);   // smoke and sparks blown back over the train
    float blast() const { return blast_; }
    Vec3 blastAt() const { return blastAt_; }
    void burn(Vec3 p, float size, float dt);  // call every frame for each fire
    void build(std::vector<QuadVertex>& out, Quat head, Vec3 eye, const World& w) const;
private:
    struct Part { Vec3 p, v; Color c; float size, grow, age, life, kind, seed, gravity, drag; };
    struct Mark { Vec3 p, n; float size; };
    void add(const Part& p) { if (parts_.size() < 700) parts_.push_back(p); }
    void puff(Vec3 p, Vec3 dir, Color c, int n, float speed, float size, float life, float spread);
    std::vector<Part> parts_;
    std::vector<Mark> marks_;
    Rng rng_;
    float blast_ = 0;
    Vec3 blastAt_;
};
