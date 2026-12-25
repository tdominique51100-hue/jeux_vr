#include "mission.h"
#include <cstdlib>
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
                    {"duel", Cmd::Duel, 4}, {"choice", Cmd::Choice, 2}, {"music", Cmd::Music, 1}, {"end", Cmd::End, 0}, {"toast", Cmd::Toast, 1}, {"give", Cmd::Give, 1}};
}

const Node* Mission::node(int id) const { for (auto& n : nodes) if (n.id == id) return &n; return nullptr; }
const Cover* Mission::cover(int id) const { for (auto& c : covers) if (c.id == id) return &c; return nullptr; }

std::string Mission::parse(const std::string& text, Mission& m) {
    m = {};
    int ln = 0;
    auto err = [&](const std::string& s) { return "ligne " + std::to_string(ln) + " : " + s; };
    for (auto& line : split(text, '\n')) {
        ln++;
        if (line.empty() || line[0] == '#') continue;
        auto a = split(line, '|');
        std::string k = a[0];
        a.erase(a.begin());
        auto need = [&](size_t n) { return a.size() >= n; };
        if (k == "title" && need(1)) m.title = a[0];
        else if (k == "env" && need(1)) m.env = a[0];
        else if (k == "prop" && need(4)) m.props.push_back({a[0], {num(a[1]), need(5) ? num(a[4]) : 0, num(a[2])}, rad(num(a[3]))});
        else if (k == "node" && need(5)) {
            Node n{int(num(a[0])), {num(a[1]), 0, num(a[2])}, rad(num(a[3])), {}};
            for (auto& l : split(a[4], ',')) if (!l.empty()) n.links.push_back(int(num(l)));
            if (m.nodes.empty()) m.startNode = n.id;
            m.nodes.push_back(n);
        } else if (k == "cover" && need(5)) m.covers.push_back({int(num(a[0])), {num(a[1]), num(a[2]), num(a[3])}, a[4] == "low", need(6) ? num(a[5]) : 0});
        else {
            const Def* d = nullptr;
            for (auto& x : DEFS) if (k == x.name) d = &x;
            if (!d) return err("commande inconnue « " + k + " »");
            if (!need(d->args)) return err("arguments manquants pour « " + k + " »");
            m.steps.push_back({d->cmd, a, ln});
        }
    }
    if (m.nodes.empty()) return "aucun abri pour le joueur";
    for (auto& n : m.nodes) for (int l : n.links) if (!m.node(l)) return "abri " + std::to_string(n.id) + " : lien vers un abri absent " + std::to_string(l);
    for (auto& s : m.steps) {
        ln = s.line;
        if (s.cmd == Cmd::Travel && !m.node(int(num(s.args[0])))) return err("abri absent");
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
        if (in >> b.centre.x >> b.centre.y >> b.centre.z >> b.half.x >> b.half.y >> b.half.z) { b.material = mat; c[name].push_back(b); }
    }
    return c;
}
