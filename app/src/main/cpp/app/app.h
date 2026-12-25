#pragma once
#include <functional>
#include <utility>
#include "../audio/mixer.h"
#include "../core/input.h"
#include "../game/world.h"
#include "../render/fx.h"
#include "../render/renderer.h"

struct Haptic { int ms, amplitude; };
enum class Screen { Learn, Fit, Menu, Missions, Options, Game, Pause, Result, Loading };

// Glue between the rules, the picture, the sound and the platform. Everything here runs on the GL thread.
class App {
public:
    void scene(FrameInput& f, float dt);  // everything the mission shows, seen from f.eye
    Input input;
    Settings settings;
    World world;
    Renderer renderer;
    Mixer mixer;

    void start(AssetReader r, const std::string& savedSettings);  // logic and sound, no GL needed
    void glCreated();
    void glLost() { glReady_ = false; }                           // Android destroyed the context
    void glResized(const ScreenInfo& s);
    void frame(float dt, Quat rawHead);
    void suspend();                                               // app sent to the background
    void controllerLost();
    void thermal(int level) { thermal_ = level; }                 // Android PowerManager status, 0..6

    std::vector<Haptic> takeHaptics() { return std::exchange(haptics_, {}); }
    int wantedFps() const { return settings.fast && thermal_ < 2 ? 120 : 60; }
    bool takeSave(std::string& out);
    Screen screen() const { return screen_; }
    void open(Screen s);
    void startMission(int number);
    void askMission(int number) { wanted_ = number; loadFrames_ = 0; open(Screen::Loading); }  // shows a message while the files load
    std::string diagnostics;

private:
    struct Item { std::string label, value; std::function<void()> act; std::function<void(int)> change; };
    void buildMenu();
    void menuFrame(FrameInput& f, float dt);
    void learnFrame(FrameInput& f);
    void fitFrame(FrameInput& f);
    void gameFrame(FrameInput& f, float dt);
    void hud(FrameInput& f, float dt);
    void weaponModel(FrameInput& f, float dt);
    void events();
    void panel(FrameInput& f, Vec3 c, Quat q, float w, float h, Color col);
    void adaptQuality(float dt);
    void save() { save_ = true; }
    void loadWorld(int number);
    void ambience();

    AssetReader read_;
    std::vector<Haptic> haptics_;
    std::vector<Item> items_;
    std::string title_, notice_, music_;
    Screen screen_ = Screen::Menu, fitReturn_ = Screen::Menu;
    Quat head_, gun_, hudQ_;
    float yaw0_ = 0, time_ = 0, scale_ = 1, slowFrames_ = 0, goodFrames_ = 0, card_ = 0, hudYaw_ = 0, hitMark_ = 0, killMark_ = 0, noticeLeft_ = 0, grace_ = 0;
    int selected_ = 0, mission_ = 1, thermal_ = 0, honorBefore_ = 0;
    bool save_ = false, recenter_ = true, glReady_ = false;
    std::vector<std::string> titles_;
    std::vector<DrawItem> props_;      // fixed scenery, then the mission's props in their order
    std::vector<DrawItem> passing_;
    struct Fire { Vec3 pos; float size; std::string model; };
    std::vector<Fire> fires_;
    std::vector<Light> lamps_;
    std::vector<Vec3> glows_;
    void storyCard(FrameInput& f);
    int wanted_ = 1, loadFrames_ = 0;
    float thunder_ = 6;
    Fx fx_;
};
