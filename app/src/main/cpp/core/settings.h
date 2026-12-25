#pragma once
#include <string>
#include "input.h"

struct Settings {
    // Headset fit. The Inovalley F1595 adjusts from 58 to 68 mm.
    float ipdMm = 63, lensDistMm = 42, offsetXMm = 0, offsetYMm = 0, imageScale = 1;
    float k1 = 0.24f, k2 = 0.16f;
    float volume = 1, music = 0.6f;
    int difficulty = 1;  // 0 easy, 1 normal, 2 hard
    bool aimAssist = true, subtitles = true, setupDone = false;
    // Progress
    int unlocked = 1, honor = 0;
    Bindings bindings = defaultBindings();

    void sanitize();
    std::string serialize() const;
    static Settings parse(const std::string& text);  // never fails: bad values become defaults
};
