#include "input.h"
#include <cmath>

namespace {
constexpr float STEP_TIMEOUT = 20, QUIET = 0.45f, ON = 0.55f, OFF = 0.35f;
constexpr Action ORDER[ACTIONS] = {Action::Reload, Action::Weapon, Action::Focus, Action::Pause, Action::Fire, Action::Cover, Action::Up, Action::Down, Action::Left, Action::Right};
}

const char* actionLabel(Action a) {
    static const char* n[] = {"TIRER", "SE COUVRIR", "RECHARGER", "CHANGER D'ARME", "ŒIL DE FAUCON", "PAUSE",
                              "JOYSTICK HAUT", "JOYSTICK BAS", "JOYSTICK GAUCHE", "JOYSTICK DROITE"};
    return n[int(a)];
}
const char* buttonLabel(Action a) {
    static const char* n[] = {"GÂCHETTE DU HAUT", "GÂCHETTE DU BAS", "BOUTON A", "BOUTON B", "BOUTON C", "BOUTON D",
                              "JOYSTICK VERS LE HAUT", "JOYSTICK VERS LE BAS", "JOYSTICK VERS LA GAUCHE", "JOYSTICK VERS LA DROITE"};
    return n[int(a)];
}
Action Input::learningAction() const { return ORDER[learn_ < 0 ? 0 : learn_]; }

Bindings defaultBindings() {
    Bindings b;
    b[int(Action::Fire)] = {SRC_KEY, 103};      // KEYCODE_BUTTON_R1
    b[int(Action::Cover)] = {SRC_KEY, 102};     // KEYCODE_BUTTON_L1
    b[int(Action::Reload)] = {SRC_KEY, 96};     // KEYCODE_BUTTON_A
    b[int(Action::Weapon)] = {SRC_KEY, 97};     // KEYCODE_BUTTON_B
    b[int(Action::Focus)] = {SRC_KEY, 99};      // KEYCODE_BUTTON_X
    b[int(Action::Pause)] = {SRC_KEY, 100};  // KEYCODE_BUTTON_Y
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
        for (auto& l : learned_)
            if (l == b) { duplicate_ = 1.5f; quiet_ = QUIET; return; }
        Action a = learningAction();
        learned_[int(a)] = b;
        any_ = true;
        // A real stick: the opposite direction follows from the first one.
        if ((a == Action::Up || a == Action::Left) && (b.source == SRC_AXIS_POS || b.source == SRC_AXIS_NEG)) {
            learned_[int(a) + 1] = {b.source == SRC_AXIS_POS ? SRC_AXIS_NEG : SRC_AXIS_POS, b.code};
            learn_++;
        }
        advanceLearn();
        return;
    }
    for (int i = 0; i < ACTIONS; i++) {
        if (!(bindings[i] == b)) continue;
        if (i == int(Action::Pause) && down && !held_[i]) pause_ = true;
        if (down && !held_[i]) edge_[i] = true;
        held_[i] = down;
    }
}

void Input::releaseAll() {
    held_.fill(false); edge_.fill(false); axis_.fill(0);
}

void Input::tick(float dt) {
    quiet_ = std::fmax(0.f, quiet_ - dt);
    duplicate_ = std::fmax(0.f, duplicate_ - dt);
    if (learn_ >= 0) {
        if (any_) learnLeft_ -= dt;
        if (learnLeft_ <= 0) advanceLearn();  // button missing on this remote: skip it
    }
}

void Input::endFrame() { edge_.fill(false); pause_ = false; }

void Input::beginLearn() {
    releaseAll();
    learned_ = {};
    learn_ = 0;
    any_ = false;
    learnLeft_ = STEP_TIMEOUT;
    quiet_ = QUIET;
}

void Input::advanceLearn() {
    quiet_ = QUIET;
    learnLeft_ = STEP_TIMEOUT;
    if (++learn_ < ACTIONS) return;
    learn_ = -1;
    bindings = learned_;
}
