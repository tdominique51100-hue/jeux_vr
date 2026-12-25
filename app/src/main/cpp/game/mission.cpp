#include "mission.h"
#include <cstdlib>
#include <deque>
#include <sstream>

namespace {
std::vector<std::string> split(const std::string& s, char sep) {
    std::vector<std::string> v;
    std::string cur;
    for (char c : s) {
        if (c == sep) { v.push_back(cur); cur.clear(); }
        else if (c != '\r') cur += c;
    }
    v.push_back(cur);
    return v;
}
float num(const std::string& s) { return std::strtof(s.c_str(), nullptr); }
struct Def { const char* name; Cmd cmd; size_t args; };
const Def DEFS[] = {{"say", Cmd::Say, 3}, {"wait", Cmd::Wait, 1}, {"objective", Cmd::Objective, 1}, {"enemy", Cmd::Enemy, 5}, {"clear", Cmd::WaitClear, 1},
                    {"waittargets", Cmd::WaitTargets, 0}, {"target", Cmd::Target, 3}, {"travel", Cmd::Travel, 1}, {"checkpoint", Cmd::Checkpoint, 0},
                    {"duel", Cmd::Duel, 4}, {"choice", Cmd::Choice, 2}, {"music", Cmd::Music, 1}, {"end", Cmd::End, 0}, {"toast", Cmd::Toast, 1}, {"give", Cmd::Give, 1},
                    {"use", Cmd::Use, 5}, {"goto", Cmd::Goto, 1}, {"hide", Cmd::Hide, 1}, {"show", Cmd::Show, 1}, {"blast", Cmd::Blast, 4}, {"fall", Cmd::Fall, 0},
                    {"countdown", Cmd::Countdown, 1}, {"disarm", Cmd::Disarm, 0}, {"card", Cmd::Card, 2}, {"remember", Cmd::Remember, 1}, {"remove", Cmd::Remove, 1}, {"honor", Cmd::Honor, 1}, {"speed", Cmd::Speed, 1}};
Vec3 triple(const std::string& s) { Vec3 v{1, 1, 1}; std::sscanf(s.c_str(), "%f,%f,%f", &v.x, &v.y, &v.z); return v; }
}

const Node* Mission::node(int id) const { for (auto& n : nodes) if (n.id == id) return &n; return nullptr; }
const Cover* Mission::cover(int id) const { for (auto& c : covers) if (c.id == id) return &c; return nullptr; }

int Mission::next(int from, int to) const {
    std::map<int, int> via{{from, from}};
    std::deque<int> q{from};
    while (!q.empty() && !via.count(to)) {
        int n = q.front(); q.pop_front();
        if (auto* x = node(n)) for (int l : x->links) if (via.emplace(l, n).second) q.push_back(l);
    }
    if (!via.count(to)) return to;
    while (via[to] != from) to = via[to];
    return to;
}

std::string Mission::parse(const std::string& text, Mission& m) {
    m = {};
    int ln = 0;
    auto err = [&](const std::string& s) { return "ligne " + std::to_string(ln) + " : " + s; };
    for (auto& line : split(text, '\n')) {
        ln++;
        if (line.empty() || line[0] == '#') continue;
        auto a = split(line, '|');
        std::string k = a[0], cond;
        a.erase(a.begin());
        if (k[0] == '?') {  // ?condition|command|...
            if (a.empty()) return err("condition sans commande");
            cond = k.substr(1); k = a[0]; a.erase(a.begin());
        }
        auto need = [&](size_t n) { return a.size() >= n; };
        if (k == "title" && need(1)) m.title = a[0];
        else if (k == "env" && need(1)) m.env = a[0];
        else if (k == "weather" && need(1)) m.weather = a[0];
        else if (k == "ambience" && need(1)) m.ambience = a[0];
        else if (k == "scene") { m.scene.clear(); for (auto& g : a) if (!g.empty()) m.scene.push_back(g); }
        else if (k == "scroll" && need(2)) { m.scroll = num(a[0]); m.period = std::fmax(1.f, num(a[1])); }
        else if (k == "floor" && need(1)) m.floor = num(a[0]);
        else if (k == "light" && need(5)) m.lamps.push_back({{num(a[0]), num(a[1]), num(a[2])}, num(a[3]), triple(a[4])});
        else if (k == "powder" && need(3)) m.powder.push_back({num(a[0]), num(a[1]), num(a[2])});
        else if (k == "cast" && need(2)) m.cast[a[0]] = {a[1], need(3) ? a[2] : "stand"};
        else if ((k == "prop" || k == "passing") && need(4))  // model | x | z | yaw | y | scale | tint
            (k == "prop" ? m.props : m.passing).push_back({a[0], {num(a[1]), need(5) ? num(a[4]) : 0, num(a[2])}, rad(num(a[3])), need(6) && num(a[5]) > 0 ? num(a[5]) : 1, need(7) ? triple(a[6]) : Vec3{1, 1, 1}});
        else if (k == "node" && need(5)) {
            Node n{int(num(a[0])), {num(a[1]), need(6) ? num(a[5]) : 0, num(a[2])}, rad(num(a[3])), {}};
            for (auto& l : split(a[4], ',')) if (!l.empty()) n.links.push_back(int(num(l)));
            if (m.nodes.empty()) m.startNode = n.id;
            m.nodes.push_back(n);
        } else if (k == "cover" && need(5)) m.covers.push_back({int(num(a[0])), {num(a[1]), num(a[2]), num(a[3])}, a[4] == "low", need(6) ? num(a[5]) : 0});
        else {
            const Def* d = nullptr;
            for (auto& x : DEFS) if (k == x.name) d = &x;
            if (!d) return err("commande inconnue « " + k + " »");
            if (!need(d->args)) return err("arguments manquants pour « " + k + " »");
            m.steps.push_back({d->cmd, a, ln, cond});
        }
    }
    if (m.nodes.empty()) return "aucun abri pour le joueur";
    for (auto& n : m.nodes) for (int l : n.links) if (!m.node(l)) return "abri " + std::to_string(n.id) + " : lien vers un abri absent " + std::to_string(l);
    for (auto& s : m.steps) {
        ln = s.line;
        if ((s.cmd == Cmd::Travel || s.cmd == Cmd::Goto) && !m.node(int(num(s.args[0])))) return err("abri absent");
        if (s.cmd == Cmd::Enemy)
            for (auto& c : split(s.args[4], ',')) if (!c.empty() && !m.cover(int(num(c)))) return err("couvert ennemi absent " + c);
    }
    if (m.steps.empty() || m.steps.back().cmd != Cmd::End) return "la mission doit finir par « end »";
    return "";
}

Colliders parseColliders(const std::string& text) {
    Colliders c;
    for (auto& line : split(text, '\n')) {
        std::istringstream in(line);
        std::string name;
        char mat;
        Box b;
        if (!(in >> name >> mat) || name[0] == '#') continue;
        if (in >> b.centre.x >> b.centre.y >> b.centre.z >> b.half.x >> b.half.y >> b.half.z) { float yaw; if (in >> yaw) b.yaw = rad(yaw); b.material = mat; c[name].push_back(b); }
    }
    return c;
}
