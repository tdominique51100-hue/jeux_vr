#include "input.h"
#include <cmath>

namespace {
constexpr float LONG_PRESS = 0.8f, STEP_TIMEOUT = 20, QUIET = 0.45f, ON = 0.55f, OFF = 0.35f;
}

const char* actionLabel(Action a) {
    static const char* n[] = {"TIRER", "SE COUVRIR", "RECHARGER", "CHANGER D'ARME", "ŒIL DE FAUCON", "RECENTRER / PAUSE",
                              "JOYSTICK HAUT", "JOYSTICK BAS", "JOYSTICK GAUCHE", "JOYSTICK DROITE"};
    return n[int(a)];
}

Bindings defaultBindings() {
    Bindings b;
    b[int(Action::Fire)] = {SRC_KEY, 103};      // KEYCODE_BUTTON_R1
    b[int(Action::Cover)] = {SRC_KEY, 102};     // KEYCODE_BUTTON_L1
    b[int(Action::Reload)] = {SRC_KEY, 96};     // KEYCODE_BUTTON_A
    b[int(Action::Weapon)] = {SRC_KEY, 97};     // KEYCODE_BUTTON_B
    b[int(Action::Focus)] = {SRC_KEY, 99};      // KEYCODE_BUTTON_X
    b[int(Action::Recenter)] = {SRC_KEY, 100};  // KEYCODE_BUTTON_Y
    b[int(Action::Up)] = {SRC_AXIS_NEG, 1};
    b[int(Action::Down)] = {SRC_AXIS_POS, 1};
    b[int(Action::Left)] = {SRC_AXIS_NEG, 0};
    b[int(Action::Right)] = {SRC_AXIS_POS, 0};
    return b;
}

void Input::rawKey(int source, int code, bool down) { signal({source, code}, down); }

void Input::rawAxis(int axis, float v) {
    if (axis < 0 || axis >= int(axis_.size()) || !std::isfinite(v)) return;
    float old = axis_[axis];
    // Hysteresis: a stick resting near the threshold must not flicker.
    float state = old;
    if (v > ON) state = 1;
    else if (v < -ON) state = -1;
    else if (std::fabs(v) < OFF) state = 0;
    if (state == old) return;
    axis_[axis] = state;
    if (old != 0) signal({old > 0 ? SRC_AXIS_POS : SRC_AXIS_NEG, axis}, false);
    if (state != 0) signal({state > 0 ? SRC_AXIS_POS : SRC_AXIS_NEG, axis}, true);
}

void Input::signal(Binding b, bool down) {
    if (down) {
        static const char* n[] = {"?", "touche", "souris", "axe +", "axe -"};
        last_ = std::string(n[b.source]) + " " + std::to_string(b.code);
    }
    if (learn_ >= 0) {
        if (!down || quiet_ > 0) return;  // one press can emit several signals: keep the first
        for (int i = 0; i < learn_; i++)
            if (learned_[i] == b) { duplicate_ = 1.5f; quiet_ = QUIET; return; }
        learned_[learn_] = b;
        advanceLearn();
        return;
    }
    for (int i = 0; i < ACTIONS; i++) {
        if (!(bindings[i] == b)) continue;
        if (i == int(Action::Recenter)) {
            if (down && !held_[i]) { hold_ = 0; longFired_ = false; }
            if (!down && held_[i] && !longFired_) recenterTap_ = true;
        }
        if (down && !held_[i]) edge_[i] = true;
        held_[i] = down;
    }
}

void Input::releaseAll() {
    held_.fill(false); edge_.fill(false); axis_.fill(0);
    recenterTap_ = longFired_ = false;
}

void Input::tick(float dt) {
    quiet_ = std::fmax(0.f, quiet_ - dt);
    duplicate_ = std::fmax(0.f, duplicate_ - dt);
    if (learn_ >= 0) {
        learnLeft_ -= dt;
        if (learnLeft_ <= 0) advanceLearn();  // button missing on this remote: skip it
        return;
    }
    if (held_[int(Action::Recenter)] && !longFired_) {
        hold_ += dt;
        if (hold_ >= LONG_PRESS) { longFired_ = true; pause_ = true; }
    }
}

void Input::endFrame() { edge_.fill(false); recenterTap_ = pause_ = false; }

void Input::beginLearn() {
    releaseAll();
    learned_ = {};
    learn_ = 0;
    learnLeft_ = STEP_TIMEOUT;
    quiet_ = QUIET;
}

void Input::advanceLearn() {
    quiet_ = QUIET;
    learnLeft_ = STEP_TIMEOUT;
    if (++learn_ < ACTIONS) return;
    learn_ = -1;
    // Nothing learned at all (remote switched off): keep what worked before.
    for (auto& b : learned_)
        if (b.source) { bindings = learned_; break; }
}
