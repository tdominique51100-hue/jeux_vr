#pragma once
#include <array>
#include "../core/math.h"

// A character is a set of joint points; bones are oriented from them. Animation and
// ragdoll both write the same points, so a falling body starts exactly where it stood.
enum Joint { J_PELVIS, J_SPINE, J_CHEST, J_NECK, J_HEAD, J_SHL, J_ELL, J_WRL, J_HAL, J_SHR, J_ELR, J_WRR, J_HAR,
             J_HIL, J_KNL, J_ANL, J_TOL, J_HIR, J_KNR, J_ANR, J_TOR, JOINTS };
enum Bone { B_PELVIS, B_SPINE, B_CHEST, B_NECKHEAD, B_UARML, B_FARML, B_HANDL, B_UARMR, B_FARMR, B_HANDR,
            B_THIGHL, B_SHINL, B_FOOTL, B_THIGHR, B_SHINR, B_FOOTR, BONES };

struct Pose { std::array<Vec3, JOINTS> p; };
Pose& restPose();  // facing -Z, feet at y=0; replaced by the values exported with the character meshes
std::array<Mat4, BONES> boneMatrices(const Pose&);
std::array<Mat4, BONES> skinMatrices(const Pose&);  // bone * inverse(rest bone)

struct PoseInput {
    Vec3 root;             // on the ground
    float yaw = 0;         // body heading, 0 = facing -Z
    float crouch = 0;      // 0 standing .. 1 behind a low cover
    float walkPhase = 0, speed = 0;
    float lean = 0;        // sideways, metres
    float aim = 0;         // 0 weapon low .. 1 on target
    Vec3 aimAt;
    bool longGun = false;
    float recoil = 0, flinch = 0, breath = 0;
    float draw = 0;        // duel: 0 hand near the holster .. 1 drawn (used when duel is true)
    bool duel = false, kneel = false, lying = false;
};
Pose animate(const PoseInput&);

struct Ragdoll {
    std::array<Vec3, JOINTS> p, prev;
    float age = 0, acc = 0;
    void start(const Pose& pose, Vec3 velocity, Joint hit, Vec3 impulse);
    void step(float dt, float groundY);
    Pose pose() const { return {p}; }
};
