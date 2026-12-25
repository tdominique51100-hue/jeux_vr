#include "settings.h"
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <sstream>

namespace {
struct FloatField { const char* name; float Settings::*p; float lo, hi; };
const FloatField FLOATS[] = {
    {"ipd", &Settings::ipdMm, 58, 68}, {"lens", &Settings::lensDistMm, 32, 55},
    {"offx", &Settings::offsetXMm, -12, 12}, {"offy", &Settings::offsetYMm, -12, 12},
    {"scale", &Settings::imageScale, 0.7f, 1.2f}, {"k1", &Settings::k1, 0, 0.6f}, {"k2", &Settings::k2, 0, 0.6f},
    {"volume", &Settings::volume, 0, 1}, {"music", &Settings::music, 0, 1}};
struct IntField { const char* name; int Settings::*p; int lo, hi; };
const IntField INTS[] = {{"difficulty", &Settings::difficulty, 0, 2}, {"unlocked", &Settings::unlocked, 1, 12}};
struct BoolField { const char* name; bool Settings::*p; };
const BoolField BOOLS[] = {{"assist", &Settings::aimAssist}, {"subs", &Settings::subtitles}, {"setup", &Settings::setupDone}, {"moving", &Settings::movingScenery}, {"pad", &Settings::padDone}, {"fast", &Settings::fast}};
}

void Settings::sanitize() {
    Settings d;
    for (auto& f : FLOATS) {
        float& v = this->*f.p;
        v = std::isfinite(v) ? std::fmin(std::fmax(v, f.lo), f.hi) : d.*f.p;
    }
    for (auto& f : INTS) this->*f.p = std::min(std::max(this->*f.p, f.lo), f.hi);
    for (int& h : honorBy) h = std::min(std::max(h, -9), 9);
}

std::string Settings::serialize() const {
    std::ostringstream o;
    char b[64];
    for (auto& f : FLOATS) { snprintf(b, sizeof b, "%s=%g\n", f.name, this->*f.p); o << b; }
    for (auto& f : INTS) o << f.name << '=' << this->*f.p << '\n';
    for (auto& f : BOOLS) o << f.name << '=' << (this->*f.p ? 1 : 0) << '\n';
    for (int i = 0; i < ACTIONS; i++) o << "bind" << i << '=' << bindings[i].source << ',' << bindings[i].code << '\n';
    for (int i = 0; i < 12; i++) o << "honor" << i + 1 << '=' << honorBy[i] << '\n';
    for (auto& f : flags) o << "flag_" << f << "=1\n";
    return o.str();
}

Settings Settings::parse(const std::string& text) {
    Settings s;
    std::istringstream in(text);
    std::string line;
    while (std::getline(in, line)) {
        size_t e = line.find('=');
        if (e == std::string::npos) continue;
        std::string k = line.substr(0, e);
        const char* v = line.c_str() + e + 1;
        char* end = nullptr;
        float num = std::strtof(v, &end);
        if (end == v || !std::isfinite(num) || std::fabs(num) > 1e6f) continue;
        for (auto& f : FLOATS) if (k == f.name) s.*f.p = num;
        for (auto& f : INTS) if (k == f.name) s.*f.p = int(num);
        for (auto& f : BOOLS) if (k == f.name) s.*f.p = num != 0;
        if (k == "honor") s.honorBy[0] = int(num);  // version 0.1 kept a single total
        if (k.rfind("flag_", 0) == 0 && k.size() < 24 && num != 0) s.flags.insert(k.substr(5));
        int i, a, c;
        if (sscanf(line.c_str(), "honor%d=", &i) == 1 && i >= 1 && i <= 12) s.honorBy[i - 1] = int(num);
        if (sscanf(line.c_str(), "bind%d=%d,%d", &i, &a, &c) == 3 && i >= 0 && i < ACTIONS && a >= SRC_NONE && a <= SRC_AXIS_NEG) s.bindings[i] = {a, c};
    }
    s.sanitize();
    return s;
}
