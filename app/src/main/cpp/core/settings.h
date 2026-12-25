#pragma once
#include <array>
#include <set>
#include <string>
#include "input.h"

struct Settings {
    // Headset fit. The Inovalley F1595 adjusts from 58 to 68 mm.
    float ipdMm = 63, lensDistMm = 42, offsetXMm = 0, offsetYMm = 0, imageScale = 1;
    float k1 = 0.24f, k2 = 0.16f;
    float volume = 1, music = 0.6f;
    int difficulty = 1;  // 0 easy, 1 normal, 2 hard
    bool aimAssist = true, subtitles = true, setupDone = false, movingScenery = true;
    bool padDone = false;  // remote learned once: never asked again
    bool fast = false;     // 120 images per second instead of 60: smoother, but hotter
    // Progress
    int unlocked = 1;
    std::array<int, 12> honorBy{};   // earned in each mission: playing one again replaces its share
    std::set<std::string> flags;     // people spared
    int honorWithout(int mission) const { int n = 0; for (int i = 0; i < 12; i++) if (i != mission - 1) n += honorBy[i]; return n; }
    Bindings bindings = defaultBindings();

    void sanitize();
    std::string serialize() const;
    static Settings parse(const std::string& text);  // never fails: bad values become defaults
};
