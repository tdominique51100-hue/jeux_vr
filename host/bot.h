#pragma once
// Plays a mission the way a careful person would: look, aim, shoot, reload, take cover, move, use things.
#include "../app/src/main/cpp/game/world.h"

inline Quat lookAt(Vec3 from, Vec3 to) {
    Vec3 d = norm(to - from);
    return Quat::yaw(std::atan2(-d.x, -d.z)) * Quat::pitch(std::asin(clampf(d.y, -1, 1)));
}
struct Bot {
    bool spare = true, earlyShot = false, passiveFirstDuel = false;
    Quat head;
    int i = 0;
    bool fouled = false;
    float idle = 0;  // seconds since an enemy was last visible

    Controls think(const World& w, float dt) {
        Controls c;
        i++;
        Vec3 eye = w.eye(), from = eye;
        from.y = w.mission.node(w.nodeId)->pos.y + 1.62f;
        const Enemy* foe = nullptr;
        float best = 1e9f;
        Vec3 look = eye + Quat::yaw(w.coverHeading()).forward() * 5.f, aim;
        for (auto& e : w.enemies) {
            if (!e.alive() || e.friendly() || (!e.hostile() && !w.choosing)) continue;
            for (Vec3 t : {lerp(e.pose.p[J_CHEST], e.pose.p[J_NECK], 0.7f), lerp(e.pose.p[J_NECK], e.pose.p[J_HEAD], 0.6f)}) {
                auto h = w.raycast(from, norm(t - from), 0);
                float score = len(t - from) + (h.enemy < 0 ? 1000 : 0);
                if (score < best) { best = score; foe = &e; aim = t; }
            }
        }
        bool visible = foe && best < 1000;
        if (foe) look = aim;
        idle = visible ? 0 : idle + dt;
        // A powder barrel beside a hidden enemy is worth a bullet
        if (!visible) for (auto& t : w.targets) {
            if (t.broken) continue;
            Vec3 at = t.pos + Vec3{0, t.height() / 2, 0};
            bool near = false;
            for (auto& e : w.enemies) near = near || (e.hostile() && len(e.pos - t.pos) < 4.5f && len(eye - t.pos) > 7);
            if ((!t.needed && !near) || w.raycast(from, norm(at - from), 0).target < 0) continue;
            look = at; visible = true;
            break;
        }
        bool use = w.usable.active && !foe;
        if (use) look = w.usable.pos;
        if (w.travelTo >= 0 && !w.hostiles() && w.travelTo != w.nodeId) {
            look = w.mission.node(w.mission.next(w.nodeId, w.travelTo))->pos + Vec3{0, 1.2f, 0};
            if (i % 20 == 0) c.moveY = 1;
        }
        head = nlerp(head, lookAt(eye, look), 0.25f);
        if (w.duel == DuelPhase::Stare) { if (earlyShot && !fouled) { fouled = w.honor < 0; c.fire = !fouled && i % 30 == 0; } }
        else if (w.duel == DuelPhase::Draw) c.fire = !(passiveFirstDuel && !w.stats.deaths) && i % 6 == 0;
        else if (w.choosing) { if (spare) c.cover = i % 60 == 0; else c.fire = i % 60 == 0; }
        else if (use) c.fire = i % 30 == 0;
        else if (visible && i % 24 == 0) c.fire = true;
        else if (!visible && !w.covered && i % 30 == 0 && w.hostiles()) c.cover = true;
        if (use || w.choosing || w.duel != DuelPhase::None) return c;
        if (w.health < 0.45f && !w.covered) { c.fire = false; c.cover = true; }
        if (w.health < 0.8f && w.covered) c.fire = false;
        return c;
    }
};
