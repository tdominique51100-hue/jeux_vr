#include "world.h"
#include <sstream>
#include <utility>

namespace {
const WeaponSpec SPECS[] = {{"Revolver", 6, 1, 0.42f, 0.45f, 0.42f, 0.35f, 0.75f, 1.0f},
                            {"Carabine", 12, 1, 0.75f, 0.35f, 0.38f, 0.12f, 1.1f, 0.8f},
                            {"Fusil à pompe", 5, 8, 1.0f, 0.4f, 0.55f, 3.2f, 0.3f, 1.6f}};
struct Difficulty { float hitChance, damage, aimTime; int shooters; float duel; };
const Difficulty DIFF[] = {{0.22f, 0.10f, 1.5f, 2, 1.35f}, {0.36f, 0.15f, 1.1f, 3, 1.f}, {0.52f, 0.22f, 0.75f, 4, 0.72f}};
float wrap(float a) { while (a > PI) a -= 2 * PI; while (a < -PI) a += 2 * PI; return a; }
float headingTo(Vec3 a, Vec3 b) { return std::atan2(-(b.x - a.x), -(b.z - a.z)); }

bool rayBox(Vec3 o, Vec3 d, Vec3 c, Vec3 h, float& t) {
    float t0 = 0, t1 = 1e9f;
    const float oo[] = {o.x - c.x, o.y - c.y, o.z - c.z}, dd[] = {d.x, d.y, d.z}, hh[] = {h.x, h.y, h.z};
    for (int i = 0; i < 3; i++) {
        if (std::fabs(dd[i]) < 1e-7f) { if (std::fabs(oo[i]) > hh[i]) return false; continue; }
        float a = (-hh[i] - oo[i]) / dd[i], b = (hh[i] - oo[i]) / dd[i];
        if (a > b) std::swap(a, b);
        t0 = std::fmax(t0, a); t1 = std::fmin(t1, b);
        if (t0 > t1) return false;
    }
    t = t0;
    return true;
}
// Closest approach between a ray and a segment: distance and position along the ray.
float raySegment(Vec3 o, Vec3 d, Vec3 a, Vec3 b, float& t) {
    Vec3 u = b - a, w = o - a;
    float B = dot(d, u), C = dot(u, u), D = dot(d, w), E = dot(u, w), den = C - B * B;
    float s = den > 1e-6f ? clampf((E - B * D) / den, 0, 1) : 0;
    t = std::fmax(0.f, dot(a + u * s - o, d));
    return len(o + d * t - (a + u * s));
}
struct Zone { int a, b; float r; Joint joint; };
const Zone ZONES[] = {{J_NECK, J_HEAD, 0.115f, J_HEAD}, {J_PELVIS, J_NECK, 0.19f, J_CHEST}, {J_SHL, J_SHR, 0.11f, J_CHEST},
                      {J_SHL, J_ELL, .065f, J_ELL}, {J_ELL, J_HAL, .055f, J_WRL}, {J_SHR, J_ELR, .065f, J_ELR}, {J_ELR, J_HAR, .055f, J_WRR},
                      {J_HIL, J_KNL, .095f, J_KNL}, {J_KNL, J_ANL, .075f, J_ANL}, {J_HIR, J_KNR, .095f, J_KNR}, {J_KNR, J_ANR, .075f, J_ANR}};
constexpr float MAX_STEP = 0.05f;
}

const WeaponSpec& spec(Weapon w) { return SPECS[int(w)]; }

Controls controlsFrom(const Input& in) {
    Controls c;
    c.fire = in.pressed(Action::Fire); c.cover = in.pressed(Action::Cover); c.reload = in.pressed(Action::Reload);
    c.weapon = in.pressed(Action::Weapon); c.focus = in.pressed(Action::Focus);
    c.moveX = in.pressed(Action::Right) - in.pressed(Action::Left);
    c.moveY = in.pressed(Action::Up) - in.pressed(Action::Down);
    return c;
}

void World::load(Mission m, const Settings& s, unsigned seed, int number) {
    Colliders col = std::move(colliders);
    auto vs = std::move(voiceSeconds);
    *this = World();
    colliders = std::move(col);
    voiceSeconds = std::move(vs);
    mission = std::move(m);
    settings = s;
    honor = s.honorWithout(number);
    flags = s.flags;
    rng_.s = seed * 2654435761u | 1;
    for (auto& p : mission.props) {
        auto it = colliders.find(p.model);
        if (it != colliders.end()) for (auto& b : it->second) solids_.push_back({b, p.pos, p.yaw, p.scale, &p.model});
    }
    scrollSpeed = scrollWanted = mission.scroll;
    nodeId = mission.startNode;
    openNodes = {nodeId};
    resetPowder();
    checkpoint();
    covered = false; stand = 1;  // every story opens standing, with a view of the place
}

void World::resetPowder() { targets.clear(); for (auto& p : mission.powder) targets.push_back({p, "powder", false}); }

bool World::holds(const std::string& c) const {
    if (c.empty()) return true;
    if (c[0] == '!') return !holds(c.substr(1));
    if (c == "law") return honor >= 0;
    return c == outcome || flags.count(c);
}

bool World::gazeOnUsable(Quat head) const {
    if (!usable.active) return false;
    Vec3 to = usable.pos - eye();
    float along = dot(to, head.forward());
    return along > 0 && len(to - head.forward() * along) < 0.16f + along * 0.10f;
}

Vec3 World::eye() const { return mission.node(nodeId)->pos + Vec3{0, lerpf(0.92f, 1.62f, smooth(stand)), 0}; }
float World::coverHeading() const { return mission.node(nodeId)->yaw; }
int World::hostiles() const { int n = 0; for (auto& e : enemies) n += e.hostile(); return n; }
int World::shooters() const { int n = 0; for (auto& e : enemies) n += e.hostile() && (e.state == EnemyState::Rise || e.state == EnemyState::Aim); return n; }
std::vector<Event> World::takeEvents() { return std::exchange(events_, {}); }

void World::checkpoint() { save_ = {script_, nodeId, ammo, owned, openNodes, honor, outcome, music, objective, hidden, flags, scrollWanted}; }

void World::restore() {
    script_ = save_.script; nodeId = save_.node; ammo = save_.ammo; owned = save_.owned; openNodes = save_.open;
    honor = save_.honor; outcome = save_.outcome; objective = save_.objective; hidden = save_.hidden; flags = save_.flags; scrollWanted = save_.scroll;
    for (int i = 0; i < 3; i++) if (owned[i]) ammo[i] = SPECS[i].capacity;
    if (!owned[int(weapon)]) weapon = Weapon::Revolver;
    started_ = false;
    std::vector<Enemy> keep;
    for (auto& e : enemies) if (e.friendly()) keep.push_back(e);
    enemies = keep;
    resetPowder(); tracers.clear();
    usable = {}; countdown = cardLeft = 0;
    health = focusMeter = 1; stand = 0; covered = true; focus = dead = reloading = holstered = choosing = false;
    duel = DuelPhase::None; travelTo = -1; travelNode_ = -1; travelTimer_ = -1; hurtFlash = 0; subtitleLeft = 0; subtitle.clear();
    fade = 1;
    if (music != save_.music) { music = save_.music; emit(Ev::Music, {}, {}, 0, music); }
    stats.deaths++;
}

World::Hit World::raycast(Vec3 o, Vec3 d, float assist, bool hitEnemies) const {
    Hit h;
    if (d.y < -1e-4f) { h.t = (mission.floor - o.y) / d.y; h.material = 'd'; }
    for (auto& s : solids_) {
        if (!hidden.empty() && hidden.count(*s.model)) continue;
        Quat inv = Quat::yaw(-s.yaw - s.box.yaw);
        float t;
        if (rayBox(inv.rot(o - s.pos - Quat::yaw(s.yaw).rot(s.box.centre * s.scale)), inv.rot(d), {}, s.box.half * s.scale, t) && t > 0.01f && t < h.t) { h.t = t; h.material = s.box.material; }
    }
    if (!hitEnemies) return h;
    for (size_t i = 0; i < targets.size(); i++) {
        if (targets[i].broken) continue;
        float t, dist = raySegment(o, d, targets[i].pos, targets[i].pos + Vec3{0, targets[i].height(), 0}, t);
        if (dist < targets[i].radius() + assist * t && t < h.t) { h = {}; h.t = t; h.target = int(i); h.material = 'g'; }
    }
    // Exact hits win over assisted ones, so aiming at the head still gives the head.
    for (float extra : {0.f, assist}) {
        Hit best = h;
        for (size_t i = 0; i < enemies.size(); i++) {
            auto& e = enemies[i];
            if (!e.alive() || e.friendly()) continue;
            for (auto& z : ZONES) {
                float t, dist = raySegment(o, d, e.pose.p[z.a], e.pose.p[z.b], t);
                if (dist < z.r + extra * t && t - z.r < best.t) {
                    best = {}; best.t = std::fmax(0.f, t - z.r); best.enemy = int(i); best.joint = z.joint; best.material = 'b'; best.head = z.joint == J_HEAD;
                }
            }
        }
        if (best.enemy >= 0) return best;
        if (assist <= 0) break;
    }
    return h;
}

void World::step(float dt, const Controls& c, Quat head) {
    dt = clampf(std::isfinite(dt) ? dt : 0, 0, MAX_STEP);  // a stall slows the game down instead of skipping it
    if (finished) { fade = std::fmin(1.f, fade + dt); return; }
    clock += dt;
    toastLeft = std::fmax(0.f, toastLeft - dt);
    hurtFlash = std::fmax(0.f, hurtFlash - dt * 1.6f);
    flash = std::fmax(0.f, flash - dt * 14);
    if (dead) {
        deathTimer_ += dt;
        stand = damp(stand, -0.6f, 4, dt);
        fade = smooth((deathTimer_ - 0.8f) / 1.2f);
        if (deathTimer_ > 2.6f) restore();
        return;
    }
    stats.time += dt;
    if (travelTimer_ < 0) fade = std::fmax(0.f, fade - dt * 1.4f);

    // Œil de faucon: 5 seconds of real time when full
    if (c.focus && (focus || focusMeter > 0.2f) && duel == DuelPhase::None && !choosing) { focus = !focus; emit(focus ? Ev::FocusOn : Ev::FocusOff); }
    if (focus) {
        focusMeter -= dt / 5;
        if (focusMeter <= 0) { focusMeter = 0; focus = false; emit(Ev::FocusOff); }
    } else focusMeter = std::fmin(1.f, focusMeter + dt / 45);

    if (countdown > 0 && (countdown -= dt) <= 0) {
        countdown = 0;
        emit(Ev::Blast, eye() + head.forward() * 3.f, {}, 9);
        hurt(9, eye() + head.forward());
        return;
    }
    playerMove(dt, c, head);
    if (duel != DuelPhase::None || choosing) stepDuel(dt, c, head);
    else {
        Controls k = c;
        if (c.fire && travelTimer_ < 0 && gazeOnUsable(head)) { emit(Ev::Use, usable.pos); usable.active = false; k.fire = false; }
        playerWeapons(dt, k, head);
    }

    float wdt = dt * timeScale();
    scrollSpeed += clampf(scrollWanted - scrollSpeed, -4 * dt, 4 * dt);
    scrolled = std::fmod(scrolled + scrollSpeed * wdt, mission.period);
    if (subtitleLeft > 0 && (subtitleLeft -= dt) <= 0) subtitle.clear();
    for (size_t i = 0; i < enemies.size(); i++) stepEnemy(enemies[i], wdt);
    for (auto& t : tracers) t.age += wdt;
    tracers.erase(std::remove_if(tracers.begin(), tracers.end(), [](auto& t) { return t.age > 0.12f; }), tracers.end());

    regenDelay_ -= dt;
    if (regenDelay_ <= 0) health = std::fmin(1.f, health + dt * (covered ? 0.35f : 0.06f));
    if (health < 0.4f || duel == DuelPhase::Stare) {
        heart_ -= dt;
        if (heart_ <= 0) { emit(Ev::Heartbeat); heart_ = duel == DuelPhase::Stare ? 0.75f : 0.6f + health; }
    }
    runScript(dt);
}

void World::playerMove(float dt, const Controls& c, Quat head) {
    bool locked = duel != DuelPhase::None || choosing;
    if (locked) covered = false;
    else if (c.cover && travelTimer_ < 0) covered = !covered;
    stand = clampf(stand + (covered ? -dt : dt) / 0.32f, 0, 1);
    if (travelTimer_ >= 0) {  // blink between covers: no camera motion, so no motion sickness
        travelTimer_ += dt;
        if (travelNode_ >= 0) {
            fade = clampf(travelTimer_ / 0.2f, 0, 1);
            if (fade >= 1) { nodeId = travelNode_; travelNode_ = -1; travelTimer_ = 0; covered = mission.steps[script_].cmd != Cmd::Goto || hostiles(); stand = covered ? 0 : 1; }
        } else {
            fade = 1 - clampf((travelTimer_ - 0.1f) / 0.3f, 0, 1);
            if (fade <= 0) travelTimer_ = -1;
        }
        return;
    }
    if (locked || (!c.moveX && !c.moveY)) return;
    Vec3 want = Quat::yaw(head.heading()).rot(norm({float(c.moveX), 0, float(-c.moveY)}));
    const Node* here = mission.node(nodeId);
    float best = 0.45f;
    int to = -1;
    for (int l : here->links) {
        if (!openNodes.count(l)) continue;
        float d = dot(want, norm(mission.node(l)->pos - here->pos));
        if (d > best) { best = d; to = l; }
    }
    if (to >= 0) { travelNode_ = to; travelTimer_ = 0; focus = false; emit(Ev::Travel); }
}

void World::playerWeapons(float dt, const Controls& c, Quat head) {
    const WeaponSpec& s = spec(weapon);
    int& n = ammo[int(weapon)];
    fireCooldown_ -= dt;
    recoil = damp(recoil, 0, 7, dt);
    swapPose = std::fmax(0.f, swapPose - dt / 0.45f);
    reloadPose = damp(reloadPose, reloading ? 1.f : 0.f, 10, dt);
    if (travelTimer_ >= 0 || !armed()) return;
    if (c.weapon) {
        int w = int(weapon);
        do w = (w + 1) % 3; while (!owned[w]);
        if (w != int(weapon)) { weapon = Weapon(w); reloading = false; swapPose = 1; fireCooldown_ = 0.35f; emit(Ev::Swap); return; }
    }
    if (c.reload && !reloading && n < s.capacity) { reloading = true; reloadTimer_ = s.reloadStart; }
    if (reloading) {
        reloadTimer_ -= dt;
        if (reloadTimer_ <= 0) {
            n++;
            emit(Ev::ReloadRound);
            reloadTimer_ = s.reloadRound;
            if (n >= s.capacity) { reloading = false; emit(Ev::ReloadDone); fireCooldown_ = 0.2f; }
        }
    }
    if (!c.fire || fireCooldown_ > 0) return;
    if (n == 0) {  // an empty gun reloads by itself: fewer buttons to think about in a headset
        emit(Ev::Empty);
        if (!reloading) { reloading = true; reloadTimer_ = s.reloadStart; }
        return;
    }
    reloading = false;
    if (covered) { covered = false; if (stand < 0.6f) { fireCooldown_ = 0.05f; return; } }  // first press only stands up
    n--;
    shoot(head);
}

void World::shoot(Quat head) {
    const WeaponSpec& s = spec(weapon);
    fireCooldown_ = s.interval;
    recoil = s.recoil;
    flash = 1;
    stats.shots++;
    Vec3 from = eye(), fwd = head.forward();
    emit(Ev::ShotPlayer, from + fwd * 0.6f, fwd, int(weapon));
    bool any = false;
    for (int i = 0; i < s.pellets; i++) {
        float a = rng_.range(0, 2 * PI), r = std::tan(rad(s.spreadDeg)) * std::sqrt(rng_.unit()) * (focus ? 0.4f : 1.f);
        Vec3 d = norm(fwd + head.right() * (std::cos(a) * r) + head.up() * (std::sin(a) * r));
        float assist = settings.aimAssist ? (settings.difficulty == 2 ? 0.006f : 0.014f) : 0;
        Hit h = raycast(from, d, s.pellets > 1 ? 0 : assist);
        Vec3 at = from + d * std::fmin(h.t, 200.f);
        tracers.push_back({from + fwd * 0.7f + head.right() * 0.1f - head.up() * 0.1f, at});
        if (h.enemy >= 0) {
            Enemy& e = enemies[h.enemy];
            any = any || e.alive();
            if (e.alive()) hurtEnemy(e, h, d, s.damage);
            emit(Ev::ImpactBody, at, d);
        } else if (h.target >= 0) { any = true; breakTarget(size_t(h.target), d); }
        else if (h.t < 200) emit(h.material == 'w' ? Ev::ImpactWood : h.material == 'm' ? Ev::ImpactMetal : h.material == 's' ? Ev::ImpactStone : Ev::ImpactDirt, at, -d);
    }
    stats.hits += any;
}

void World::breakTarget(size_t i, Vec3 dir) {
    if (targets[i].broken) return;
    targets[i].broken = true;
    const std::string kind = targets[i].kind;
    Vec3 at = targets[i].pos;
    if (kind == "powder") explode(at + Vec3{0, 0.4f, 0}, 5.5f);
    else emit(kind == "rope" ? Ev::Rope : kind == "lock" ? Ev::ImpactMetal : Ev::Glass, at, dir);
}

void World::kill(Enemy& e, Joint hit, Vec3 impulse) {
    Vec3 vel = Quat::yaw(e.yaw).forward() * e.speed;
    e.health = 0;
    e.state = EnemyState::Dead;
    e.doll.start(e.pose, vel, hit, impulse);
    emit(Ev::EnemyDown, e.pose.p[J_HEAD], impulse, hit == J_HEAD);
}

void World::explode(Vec3 at, float radius) {
    emit(Ev::Blast, at, {}, int(radius));
    for (auto& e : enemies) {
        if (!e.alive() || e.friendly() || e.state == EnemyState::Duel || e.state == EnemyState::Wounded) continue;
        Vec3 d = e.pose.p[J_CHEST] - at;
        if (len(d) < radius) kill(e, J_PELVIS, norm(d) * 4.5f + Vec3{0, 3.5f, 0});
    }
    for (size_t i = 0; i < targets.size(); i++) if (targets[i].kind == "powder" && !targets[i].broken && len(targets[i].pos - at) < radius * 0.8f) breakTarget(i, {});
    float d = len(eye() - at);
    if (d < radius && !covered) hurt(0.6f * (1 - d / radius) + 0.1f, at);
}

void World::hurtEnemy(Enemy& e, const Hit& h, Vec3 dir, float dmg) {
    float k = h.head ? 4.f : h.joint == J_CHEST ? 1.f : 0.5f;
    if (settings.difficulty == 0) k *= 1.4f;
    e.health -= dmg * k;
    e.flinch = 1;
    if (e.health <= 0) {
        kill(e, h.joint, dir * (weapon == Weapon::Shotgun ? 3.6f : 2.4f) + Vec3{0, 0.5f, 0});
        stats.heads += h.head;
        focusMeter = std::fmin(1.f, focusMeter + (h.head ? 0.35f : 0.2f));
    } else if (e.state != EnemyState::Run) { e.state = EnemyState::Stagger; e.timer = 0.7f; }
}

void World::hurt(float dmg, Vec3 from) {
    health -= dmg;
    regenDelay_ = 3.5f;
    hurtFlash = 1;
    hurtYaw = headingTo(eye(), from);
    emit(Ev::Hurt, from);
    if (health <= 0 && !dead) { health = 0; dead = true; deathTimer_ = 0; focus = false; emit(Ev::Death); }
}

void World::enemyShoot(Enemy& e) {
    const Difficulty& D = DIFF[settings.difficulty];
    Vec3 muzzle = e.pose.p[J_HAR] + norm(e.pose.p[J_HAR] - e.pose.p[J_WRR]) * (e.longGun() || e.kind == "gatling" ? 0.7f : 0.2f), me = eye();
    float dist = len(me - muzzle);
    e.recoil = 1;
    e.shotsFired++;
    emit(Ev::ShotEnemy, muzzle, norm(me - muzzle), e.kind == "rifle" ? 1 : e.kind == "shotgun" ? 2 : 0);
    // Cover only protects from the front: an enemy who flanks the player can still hit.
    bool front = std::fabs(wrap(headingTo(me, e.pos) - coverHeading())) < rad(70);
    bool safe = covered && stand < 0.5f && front && e.pos.y - mission.node(nodeId)->pos.y < 2.5f + dist * 0.15f;
    float chance = D.hitChance * clampf(1.25f - dist / (e.kind == "rifle" ? 70.f : 40.f), 0.15f, 1.f);
    if (e.kind == "gatling") chance *= 0.45f;
    if (e.kind == "shotgun") chance *= dist < 14 ? 1.5f : 0.4f;
    if (covered) chance *= 0.6f;
    if (e.shotsFired == 1) chance = 0;  // the first shot always warns
    bool hit = !safe && rng_.unit() < chance;
    Vec3 aim = me + (hit ? Vec3{0, -0.15f, 0} : Vec3{rng_.range(0.25f, 0.7f) * (rng_.unit() < 0.5f ? -1 : 1), safe ? -0.35f : rng_.range(-0.1f, 0.5f), 0});
    Vec3 d = norm(aim - muzzle);
    Hit wall = raycast(muzzle, d, 0, false);
    float reach = hit ? dist - 0.2f : std::fmin(wall.t, dist + 25);
    tracers.push_back({muzzle, muzzle + d * reach, 0, true});
    if (hit && wall.t < dist - 1.6f) hit = false;  // something solid stands in between
    if (hit) hurt(D.damage * (e.kind == "shotgun" ? 1.7f : e.kind == "rifle" ? 1.3f : 1.f), e.pos);
    else {
        if (wall.t < dist + 25) emit(wall.material == 'w' ? Ev::ImpactWood : wall.material == 's' ? Ev::ImpactStone : wall.material == 'm' ? Ev::ImpactMetal : Ev::ImpactDirt, muzzle + d * wall.t, -d);
        emit(Ev::Whiz, me + norm(aim - me) * 0.5f, d);
    }
}

void World::allyShoot(Enemy& e) {
    Enemy* foe = nullptr;
    for (auto& o : enemies) if (o.id == e.foe && o.hostile()) foe = &o;
    if (!foe) return;
    Vec3 muzzle = e.pose.p[J_HAR] + norm(e.pose.p[J_HAR] - e.pose.p[J_WRR]) * 0.7f, to = foe->pose.p[J_CHEST] - muzzle;
    e.recoil = 1;
    emit(Ev::ShotEnemy, muzzle, norm(to), 1);
    bool hit = foe->expose > 0.4f || foe->state == EnemyState::Run;
    hit = hit && rng_.unit() < 0.4f;
    tracers.push_back({muzzle, muzzle + norm(to + Vec3{0, hit ? 0 : 0.5f, 0}) * len(to), 0, true});
    if (!hit) return;
    // Friends weaken the enemy, but the last word belongs to the player.
    emit(Ev::ImpactWood, foe->pose.p[J_CHEST], norm(to));
    foe->flinch = 1;
    if (foe->health > 0.5f) foe->health -= 0.4f;
    else kill(*foe, J_CHEST, norm(to) * 2.4f);
}

Pose World::poseOf(const Enemy& e) const {
    PoseInput p;
    p.root = e.pos; p.yaw = e.yaw; p.longGun = e.longGun(); p.recoil = e.recoil; p.flinch = e.flinch; p.breath = e.breath;
    p.walkPhase = e.walk; p.speed = e.speed; p.aimAt = eye() - Vec3{0, 0.1f, 0}; p.aim = e.aim;
    if (e.kind == "ally") for (auto& o : enemies) if (o.id == e.foe) p.aimAt = o.pose.p[J_CHEST];
    if (e.kind == "npc") { p.lying = e.stance == "lying"; p.kneel = e.stance == "kneel"; return animate(p); }
    if (e.state == EnemyState::Duel) { p.duel = true; p.draw = e.draw; return animate(p); }
    if (e.state == EnemyState::Wounded) { p.kneel = true; return animate(p); }
    const Cover* c = mission.cover(e.cover);
    if (c && e.speed < 0.1f) {
        if (c->low) p.crouch = 1 - smooth(e.expose);
        else { p.root += Quat::yaw(e.yaw).right() * (c->side * smooth(e.expose)); p.lean = (c->side > 0 ? 0.12f : -0.12f) * smooth(e.expose); }
    }
    return animate(p);
}

void World::stepEnemy(Enemy& e, float dt) {
    const Difficulty& D = DIFF[settings.difficulty];
    if (e.state == EnemyState::Dead) { e.doll.step(dt, e.ground); e.pose = e.doll.pose(); return; }
    e.breath += dt * 2.2f;
    e.recoil = damp(e.recoil, 0, 9, dt);
    e.flinch = damp(e.flinch, 0, 5, dt);
    e.timer -= dt;
    float wantYaw = headingTo(e.pos, eye()), wantExpose = 0, wantAim = 0;
    float speed = 0;
    if (e.kind == "ally") {
        const Enemy* foe = nullptr;
        for (auto& o : enemies) if (o.hostile() && (!foe || len(o.pos - e.pos) < len(foe->pos - e.pos))) foe = &o;
        e.foe = foe ? foe->id : -1;
        if (foe) wantYaw = headingTo(e.pos, foe->pos);
    }
    switch (e.state) {
        case EnemyState::Run: {
            Vec3 d = e.target - e.pos;
            d.y = 0;
            float dist = len(d), v = e.kind == "shotgun" ? 3.6f : 3.2f;
            if (dist < v * dt + 0.03f) { e.pos = {e.target.x, e.pos.y, e.target.z}; e.state = EnemyState::Hidden; e.timer = rng_.range(0.4f, 1.4f); break; }
            speed = v;
            wantYaw = std::atan2(-d.x, -d.z);
            e.pos += d * (v * dt / dist);
            e.walk += dt * 8.4f;
            break;
        }
        case EnemyState::Hidden:
            if (e.timer > 0) break;
            // Rotating between covers brings enemies onto the player's flank.
            if (e.covers.size() > 1 && e.shotsFired > 0 && rng_.unit() < 0.35f) {
                int k = e.covers[size_t(rng_.unit() * e.covers.size()) % e.covers.size()];
                bool taken = false;
                for (auto& o : enemies) taken = taken || (&o != &e && o.alive() && o.cover == k);
                if (k != e.cover && !taken) { e.cover = k; e.target = mission.cover(k)->pos; e.state = EnemyState::Run; break; }
            }
            if (e.kind == "ally") { if (e.foe >= 0) { e.state = EnemyState::Rise; e.timer = 0.45f; } else e.timer = 0.6f; }
            else if (shooters() < D.shooters) { e.state = EnemyState::Rise; e.timer = 0.45f; }
            else e.timer = rng_.range(0.3f, 0.9f);
            break;
        case EnemyState::Rise:
            wantExpose = 1; wantAim = 0.6f;
            if (e.timer <= 0) { e.state = EnemyState::Aim; e.timer = D.aimTime * rng_.range(0.7f, 1.3f); e.shotsLeft = e.kind == "pistol" || e.kind == "boss" ? 2 + int(rng_.unit() * 2) : e.kind == "gatling" ? 14 : 1; }
            break;
        case EnemyState::Aim:
            wantExpose = wantAim = 1;
            if (e.timer <= 0 && !dead) {
                if (e.shotsLeft-- > 0) {
                    if (e.kind == "ally") allyShoot(e); else enemyShoot(e);
                    e.timer = e.kind == "gatling" ? 0.13f : rng_.range(0.45f, 0.8f);
                }
                else { e.state = EnemyState::Lower; e.timer = 0.4f; }
            }
            break;
        case EnemyState::Lower:
            if (e.timer <= 0) { e.state = EnemyState::Hidden; e.timer = e.kind == "gatling" ? rng_.range(3.2f, 4.5f) : rng_.range(1.0f, 2.8f); }
            break;
        case EnemyState::Stagger:
            wantExpose = 0.7f;
            if (e.timer <= 0) { e.state = EnemyState::Lower; e.timer = 0.4f; }
            break;
        default: break;
    }
    e.speed = damp(e.speed, speed, 10, dt);
    if (speed == 0 && e.speed < 0.15f) e.speed = 0;
    if (e.kind != "npc") e.yaw = wrap(e.yaw + wrap(wantYaw - e.yaw) * (1 - std::exp(-9 * dt)));
    e.expose = clampf(e.expose + clampf(wantExpose - e.expose, -dt / 0.35f, dt / 0.35f), 0, 1);
    e.aim = damp(e.aim, wantAim, 8, dt);
    e.pose = poseOf(e);
}

void World::stepDuel(float dt, const Controls& c, Quat head) {
    recoil = damp(recoil, 0, 7, dt);
    fireCooldown_ -= dt;
    swapPose = std::fmax(0.f, swapPose - dt / 0.3f);
    Enemy* foe = nullptr;
    for (auto& e : enemies) if (e.kind == "boss" && e.alive()) foe = &e;
    if (choosing) {
        choiceTimer_ += dt;
        if (choiceTimer_ < 0.8f || !foe) return;
        bool kill = false;
        if (c.fire && fireCooldown_ <= 0) {
            Hit h = raycast(eye(), head.forward(), 0.02f);
            kill = h.enemy >= 0 && &enemies[h.enemy] == foe;
            foe->health = kill ? 0.01f : 1;
            shoot(head);  // a shot elsewhere is only a warning
            if (kill && foe->alive()) World::kill(*foe, J_CHEST, head.forward() * 2.f);
        }
        if (kill || c.cover || choiceTimer_ > 20) {
            outcome = kill ? "executed" : "spared";
            honor += kill ? -3 : 3;
            choosing = false;
            holstered = !kill;
        }
        return;
    }
    if (!foe) return;
    duelTimer_ -= dt;
    if (duel == DuelPhase::Stare) {
        if (c.fire && fireCooldown_ <= 0) {
            honor--;
            fireCooldown_ = 1;
            duelTimer_ = rng_.range(3.f, 5.5f);
            setToast("Trop tôt ! Attends la cloche. Tirer avant est un déshonneur.");
            return;
        }
        if (duelTimer_ <= 0) { duel = DuelPhase::Draw; holstered = false; swapPose = 1; fireCooldown_ = 0.18f; duelTimer_ = foe->timer; emit(Ev::Bell, foe->pos); }
        return;
    }
    if (duel == DuelPhase::Draw) {
        float total = std::fmax(foe->timer, 0.1f);
        foe->draw = clampf(1.15f - duelTimer_ / total, 0, 1);
        if (c.fire && fireCooldown_ <= 0) {
            Hit h = raycast(eye(), head.forward(), settings.aimAssist ? 0.014f : 0);
            bool hit = h.enemy >= 0 && &enemies[h.enemy] == foe;
            foe->health = 100;
            shoot(head);
            fireCooldown_ = 0.35f;
            foe->state = EnemyState::Duel;  // shoot() may have staggered him
            if (hit) { foe->state = EnemyState::Wounded; foe->health = 1; duel = DuelPhase::Won; return; }
        }
        if (duelTimer_ <= 0) { foe->recoil = 1; emit(Ev::ShotEnemy, foe->pose.p[J_HAR], {}, 0); hurt(2, foe->pos); }
    }
}

void World::runScript(float dt) {
    if (dead || travelTimer_ >= 0) return;
    scriptTimer_ += dt;
    for (int guard = 0; guard < 64 && script_ < mission.steps.size() && !finished; guard++) {
        if (holds(mission.steps[script_].cond) && !runStep(mission.steps[script_], dt)) return;
        // A checkpoint restarts from the step that follows it.
        bool save = mission.steps[script_].cmd == Cmd::Checkpoint;
        script_++;
        started_ = false;
        scriptTimer_ = 0;
        if (save) checkpoint();
    }
}

bool World::runStep(const Step& s, float dt) {
    auto num = [&](size_t i) { return i < s.args.size() ? std::strtof(s.args[i].c_str(), nullptr) : 0.f; };
    bool first = !started_;
    started_ = true;
    switch (s.cmd) {
        case Cmd::Say: {  // speaker | id | text | async or outcome condition
            std::string opt = s.args.size() > 3 ? s.args[3] : "";
            if ((opt == "spared" || opt == "executed") && opt != outcome) return true;
            if (first) {
                auto it = voiceSeconds.find(s.args[1]);
                float d = it != voiceSeconds.end() ? it->second : 1.2f + s.args[2].size() * 0.055f;
                speaker = s.args[0]; subtitle = s.args[2]; subtitleLeft = d + 0.6f;
                Vec3 from = eye();
                for (auto& e : enemies) if (e.name == speaker) from = e.pose.p[J_HEAD];
                emit(Ev::Say, from, {}, speaker == "Elias", s.args[1]);
                scriptTimer_ = -(d + 0.45f);
            }
            return opt == "async" || scriptTimer_ >= 0;
        }
        case Cmd::Wait: return scriptTimer_ >= num(0);
        case Cmd::Objective: objective = s.args[0]; return true;
        case Cmd::Toast: setToast(s.args[0], 6); return true;
        case Cmd::Music: music = s.args[0]; emit(Ev::Music, {}, {}, 0, music); return true;
        case Cmd::Give:
            holstered = false;
            for (int i = 0; i < 3; i++) if ((i == 0 && s.args[0] == "revolver") || (i == 1 && s.args[0] == "carbine") || (i == 2 && s.args[0] == "shotgun")) { owned[i] = true; ammo[i] = SPECS[i].capacity; }
            return true;
        case Cmd::Enemy: {  // name | kind | x | z | covers | y
            Enemy e;
            e.id = nextId_++;
            e.name = s.args[0]; e.kind = s.args[1];
            e.pos = {num(2), num(5), num(3)};
            std::istringstream in(s.args[4]);
            for (std::string t; std::getline(in, t, ',');) e.covers.push_back(std::atoi(t.c_str()));
            if (!e.covers.empty()) { e.cover = e.covers[0]; e.target = mission.cover(e.cover)->pos; }
            e.health = e.kind == "shotgun" ? 1.5f : 1;
            if (s.args.size() > 6 && num(6) > 0) e.health = num(6);
            e.ground = e.pos.y;
            if (auto r = mission.cast.find(e.name); r != mission.cast.end()) { e.body = r->second.model; e.stance = r->second.pose; }
            e.state = e.kind == "npc" ? EnemyState::Wait : e.kind == "wounded" ? EnemyState::Wounded : EnemyState::Run;
            if (e.kind == "wounded") e.kind = "boss";
            enemies.erase(std::remove_if(enemies.begin(), enemies.end(), [&](auto& o) { return o.name == e.name && o.friendly(); }), enemies.end());
            e.yaw = headingTo(e.pos, eye());
            e.breath = rng_.range(0, 6);
            e.pose = poseOf(e);
            // Only the latest bodies stay on the ground: each one costs as much as a living enemy.
            for (auto it = enemies.begin(); it != enemies.end() && enemies.size() > 16;) it = it->alive() ? it + 1 : enemies.erase(it);
            enemies.push_back(e);
            return true;
        }
        case Cmd::WaitClear: return hostiles() <= int(num(0));
        case Cmd::Target: targets.push_back({{num(0), num(1), num(2)}, s.args.size() > 3 ? s.args[3] : "bottle"}); return true;
        case Cmd::WaitTargets: {
            for (auto& t : targets) if (t.needed && !t.broken) return false;
            return true;
        }
        case Cmd::Travel:
            if (first) { travelTo = int(num(0)); for (size_t i = 0; i < s.args.size(); i++) openNodes.insert(int(num(i))); }
            if (nodeId != travelTo) return false;
            travelTo = -1;
            return true;
        case Cmd::Checkpoint: return true;
        case Cmd::Duel: {  // name | x | z | reaction seconds
            if (first) {
                enemies.erase(std::remove_if(enemies.begin(), enemies.end(), [&](auto& e) { return e.name == s.args[0]; }), enemies.end());
                Enemy e;
                e.id = nextId_++;
                e.name = s.args[0]; e.kind = "boss"; e.pos = {num(1), num(4), num(2)}; e.ground = e.pos.y;
                if (auto r = mission.cast.find(e.name); r != mission.cast.end()) e.body = r->second.model;
                e.state = EnemyState::Duel; e.yaw = headingTo(e.pos, eye());
                e.pose = poseOf(e);
                enemies.push_back(e);
                duel = DuelPhase::Stare; duelTimer_ = rng_.range(3.5f, 6.f); holstered = true; covered = false; reloading = false;
                weapon = Weapon::Revolver; ammo[0] = 6; fireCooldown_ = 0.6f;
            }
            for (auto& e : enemies) if (e.name == s.args[0] && duel != DuelPhase::Won) e.timer = num(3) * DIFF[settings.difficulty].duel;
            if (duel != DuelPhase::Won) return false;
            duel = DuelPhase::None;
            return true;
        }
        case Cmd::Choice:
            if (first) { choosing = true; choiceTimer_ = 0; choiceSpare = s.args[0]; choiceKill = s.args[1]; }
            return !choosing;
        case Cmd::Use:  // x | y | z | model | label
            if (first) usable = {{num(0), num(1), num(2)}, s.args[3], s.args[4], true};
            return !usable.active;
        case Cmd::Goto:  // the story moves the player, behind a fade
            if (first) { travelNode_ = int(num(0)); travelTimer_ = 0; openNodes = {travelNode_}; focus = false; return false; }
            return true;
        case Cmd::Hide: hidden.insert(s.args[0]); return true;
        case Cmd::Show: hidden.erase(s.args[0]); return true;
        case Cmd::Blast: explode({num(0), num(1), num(2)}, num(3)); return true;
        case Cmd::Fall:  // the ground gives way under every enemy left
            for (auto& e : enemies) if (e.hostile()) { e.ground = mission.floor; kill(e, J_CHEST, {0, -1, 0}); }
            return true;
        case Cmd::Countdown: countdown = num(0); return true;
        case Cmd::Disarm: owned = {}; reloading = false; return true;
        case Cmd::Card:
            if (first) { cardTitle = s.args[0]; cardText = s.args[1]; cardLeft = 3.f + s.args[1].size() * 0.06f; }
            cardLeft = std::fmax(0.f, cardLeft - dt);
            return cardLeft <= 0;
        case Cmd::Remember: if (outcome == "spared") flags.insert(s.args[0]); else flags.erase(s.args[0]); return true;
        case Cmd::Remove: enemies.erase(std::remove_if(enemies.begin(), enemies.end(), [&](auto& e) { return e.name == s.args[0]; }), enemies.end()); return true;
        case Cmd::Honor: honor += int(num(0)); return true;
        case Cmd::Speed: scrollWanted = num(0); return true;
        case Cmd::End: finished = true; return true;
    }
    return true;
}
