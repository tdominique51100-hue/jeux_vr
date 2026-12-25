#pragma once
#include <array>
#include <string>

// Logical game actions. The order is saved in the settings file: append only.
enum class Action { Fire, Cover, Reload, Weapon, Focus, Pause, Up, Down, Left, Right, Count };
constexpr int ACTIONS = int(Action::Count);
const char* actionLabel(Action a);
const char* buttonLabel(Action a);  // where it sits on the remote

// A physical signal. These remotes speak several dialects (gamepad, mouse, media keys, stick axes),
// so every one of them is reduced to the same on/off form.
enum Source { SRC_NONE = 0, SRC_KEY = 1, SRC_MOUSE = 2, SRC_AXIS_POS = 3, SRC_AXIS_NEG = 4 };
struct Binding {
    int source = SRC_NONE, code = 0;
    bool operator==(const Binding& o) const { return source == o.source && code == o.code; }
};
using Bindings = std::array<Binding, ACTIONS>;
Bindings defaultBindings();

class Input {
public:
    Bindings bindings = defaultBindings();

    void rawKey(int source, int code, bool down);
    void rawAxis(int axis, float value);
    void touch() { edge_[int(Action::Fire)] = true; lastSignal_ = 0; }  // screen tap: always fires
    void releaseAll();

    bool pressed(Action a) const { return edge_[int(a)]; }
    bool held(Action a) const { return held_[int(a)]; }
    bool pauseRequested() const { return pause_; }
    void requestPause() { pause_ = true; }
    void tick(float dt);   // before the frame: long presses, wizard timing
    void endFrame();       // after the frame: clears edges

    // Learning wizard: asks for A, B, C, D, the two triggers, then the stick. Waits for ever for the first button
    // (the player is still putting the headset on); after that, a missing button is skipped.
    void beginLearn();
    void cancelLearn() { learn_ = -1; any_ = false; }  // keeps the previous buttons
    bool learning() const { return learn_ >= 0; }
    bool learnStarted() const { return any_; }
    bool learnSucceeded() const { return any_ && learn_ < 0; }
    int learnStep() const { return learn_; }
    Action learningAction() const;
    bool duplicateRefused() const { return duplicate_ > 0; }
    float learnTimeLeft() const { return learnLeft_; }
    std::string lastSignal() const { return last_; }

private:
    void signal(Binding b, bool down);
    void advanceLearn();
    std::array<bool, ACTIONS> edge_{}, held_{};
    std::array<float, 64> axis_{};
    float quiet_ = 0, learnLeft_ = 0, duplicate_ = 0, lastSignal_ = 0;
    bool pause_ = false, any_ = false;
    int learn_ = -1;
    Bindings learned_{};
    std::string last_;
};
