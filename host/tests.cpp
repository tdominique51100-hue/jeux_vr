#include <cstdio>
#include <cstring>
#include <fstream>
#include <sstream>
#include "../app/src/main/cpp/core/lens.h"
#include "../app/src/main/cpp/game/world.h"

static int fails = 0;
#define CHECK(c) do { if (!(c)) { fails++; printf("  ÉCHEC %s:%d %s\n", __FILE__, __LINE__, #c); } } while (0)
static std::string slurp(const std::string& p) { std::ifstream f(std::string(ASSETS) + "/" + p); std::stringstream s; s << f.rdbuf(); return s.str(); }
static const float DT = 1 / 60.f;

static Mission parsed(const std::string& t) { Mission m; auto e = Mission::parse(t, m); if (!e.empty()) { printf("  %s\n", e.c_str()); fails++; } return m; }
static World arena(const std::string& script, int difficulty = 1) {
    World w;
    w.colliders = parseColliders(slurp("colliders.txt"));
    Settings s; s.difficulty = difficulty;
    w.load(parsed("title|t\nprop|crates_cover|0|-0.9|0\nnode|0|0|0|0|1\nnode|1|0|-8|0|0\ncover|1|0|0|-12|low\ncover|2|9|0|-1|low\n" + script + "\nend"), s, 7);
    return w;
}
static Quat lookAt(Vec3 from, Vec3 to) {
    Vec3 d = norm(to - from);
    return Quat::yaw(std::atan2(-d.x, -d.z)) * Quat::pitch(std::asin(d.y));
}

static void math() {
    Quat q = normalize(Quat::yaw(0.7f) * Quat::pitch(-0.4f));
    Vec3 v = q.conj().rot(q.rot({1, 2, 3}));
    CHECK(len(v - Vec3{1, 2, 3}) < 1e-4f);
    CHECK(std::fabs(Quat::yaw(1.2f).heading() - 1.2f) < 1e-4f);
    CHECK(std::fabs((Quat::yaw(1.2f) * Quat::pitch(-1.5f)).heading() - 1.2f) < 1e-3f);
    Mat4 m = Mat4::trs({1, 2, 3}, q);
    CHECK(len(m.rigidInverse().point(m.point({4, 5, 6})) - Vec3{4, 5, 6}) < 1e-4f);
}
static void lens() {
    for (float r = 0; r < 1.3f; r += 0.05f) CHECK(std::fabs(undistort(distort(r, .24f, .16f), .24f, .16f) - r) < 1e-3f);
    Settings s; ScreenInfo scr;
    EyeFov l = eyeFov(s, scr, 0), r = eyeFov(s, scr, 1);
    CHECK(std::fabs(l.l + r.r) < 1e-4f && std::fabs(l.r + r.l) < 1e-4f);
    // The lens axis must land on the optical centre whatever the settings.
    for (float ipd : {58.f, 63.f, 68.f}) {
        s.ipdMm = ipd; s.offsetXMm = 4;
        for (int e = 0; e < 2; e++) {
            EyeFov f = eyeFov(s, scr, e);
            auto m = warpMesh(s, scr, e, f);
            float cx = ((e ? 1 : -1) * ipd * .0005f + .004f) / (scr.widthM / 2), best = 9, u = 0, v = 0;
            for (auto& p : m) { float d = std::fabs(p.x - cx) + std::fabs(p.y); if (d < best) { best = d; u = p.u[1]; v = p.v[1]; } }
            CHECK(std::fabs(f.l + u * (f.r - f.l)) < 0.05f && std::fabs(f.b + v * (f.t - f.b)) < 0.05f);
        }
    }
}
static void settings() {
    Settings s; s.ipdMm = 61.5f; s.honor = -3; s.bindings[0] = {SRC_MOUSE, 1};
    Settings t = Settings::parse(s.serialize());
    CHECK(t.ipdMm == 61.5f && t.honor == -3 && t.bindings[0] == s.bindings[0]);
    t = Settings::parse("ipd=900\nlens=nan\nunlocked=-4\nbind99=1,1\n\x01\xff==\ndifficulty=abc\nscale=");
    CHECK(t.ipdMm == 68 && t.lensDistMm == 42 && t.unlocked == 1 && t.difficulty == 1 && t.imageScale == 1);
}
static void input() {
    Input in;
    in.beginLearn();
    auto wait = [&] { for (int i = 0; i < 40; i++) in.tick(DT); };
    wait();
    in.rawKey(SRC_MOUSE, 1, true); in.rawKey(SRC_MOUSE, 1, false); wait();   // mouse button
    in.rawKey(SRC_MOUSE, 1, true);
    CHECK(in.duplicateRefused() && in.learningAction() == Action::Cover); wait();
    in.rawKey(SRC_KEY, 24, true); wait();   // volume up (music mode)
    in.rawKey(SRC_KEY, 87, true); wait();   // media next
    in.rawKey(SRC_KEY, 4, true); wait();    // Android "back"
    for (int i = 0; i < 21 * 60; i++) in.tick(DT);  // missing button: skipped after 20 s
    CHECK(in.learningAction() == Action::Recenter);
    in.rawKey(SRC_KEY, 85, true); wait();
    in.rawAxis(1, -1); wait(); in.rawAxis(1, 0); in.rawAxis(1, 1); wait(); in.rawAxis(1, 0);
    in.rawAxis(0, -1); wait(); in.rawAxis(0, 0); in.rawAxis(0, 1); wait(); in.rawAxis(0, 0);
    CHECK(!in.learning());
    in.rawKey(SRC_KEY, 24, true); CHECK(in.pressed(Action::Cover)); in.rawKey(SRC_KEY, 24, false);
    in.endFrame(); CHECK(!in.pressed(Action::Cover));
    in.rawAxis(1, -0.9f); CHECK(in.pressed(Action::Up)); in.endFrame();
    in.rawAxis(1, -0.5f); in.rawAxis(1, -0.9f); CHECK(!in.pressed(Action::Up)); in.rawAxis(1, 0);
    in.rawKey(SRC_KEY, 85, true); for (int i = 0; i < 60; i++) in.tick(DT); CHECK(in.pauseRequested()); in.rawKey(SRC_KEY, 85, false); CHECK(!in.shortRecenter()); in.endFrame();
    in.rawKey(SRC_KEY, 85, true); in.tick(DT); in.rawKey(SRC_KEY, 85, false); CHECK(in.shortRecenter() && !in.pauseRequested());
    Bindings before = in.bindings;
    in.beginLearn(); for (int i = 0; i < 60 * 20 * 11; i++) in.tick(DT);  // remote switched off
    CHECK(!in.learning() && in.bindings == before);
}
static void weapons() {
    const int cap[] = {6, 12, 5};
    for (int g = 0; g < 3; g++) {
        World w = arena("give|carbine\ngive|shotgun\nwait|999");
        w.weapon = Weapon(g); w.covered = false; w.stand = 1;
        Controls idle, fire; fire.fire = true;
        w.step(DT, idle, {});
        int shots = 0;
        for (int i = 0; i < 60 * 30 && !w.reloading; i++) { w.step(DT, fire, {}); for (auto& e : w.takeEvents()) shots += e.type == Ev::ShotPlayer; }
        CHECK(shots == cap[g] && w.ammo[g] == 0);
        while (w.ammo[g] < 2) w.step(DT, idle, {});
        w.step(DT, fire, {});                      // firing interrupts the reload
        CHECK(!w.reloading && w.ammo[g] == 1);
        Controls rel; rel.reload = true; w.step(DT, rel, {});
        for (int i = 0; i < 60 * 12; i++) w.step(DT, idle, {});
        CHECK(w.ammo[g] == cap[g] && !w.reloading);
    }
}
static void cover() {
    World w = arena("enemy|A|rifle|0|-14|1\nwait|999", 2);
    int shots = 0;
    for (int i = 0; i < 60 * 60; i++) { w.step(DT, {}, {}); for (auto& e : w.takeEvents()) shots += e.type == Ev::ShotEnemy; }
    CHECK(shots > 5 && w.health == 1 && !w.stats.deaths);
    World f = arena("enemy|A|rifle|9|0|2\nwait|999", 2);  // flanked: cover does not help
    bool hit = false;
    for (int i = 0; i < 60 * 90 && !hit; i++) { f.step(DT, {}, {}); hit = f.health < 1; }
    CHECK(hit);
}
static void timing() {
    World w = arena("enemy|A|pistol|0|-60|1\nwait|999");
    w.step(DT, {}, {});
    float z = w.enemies[0].pos.z; w.step(0.05f, {}, {}); float normal = w.enemies[0].pos.z - z;
    Controls c; c.focus = true; w.step(0.0001f, c, {});
    z = w.enemies[0].pos.z; w.step(0.05f, {}, {}); CHECK(std::fabs((w.enemies[0].pos.z - z) / normal - 0.3f) < 0.02f);
    z = w.enemies[0].pos.z; w.step(2, {}, {}); CHECK(w.enemies[0].pos.z - z < 0.2f);
    w.step(NAN, {}, {}); CHECK(std::isfinite(w.enemies[0].pos.z));
}
static void ragdoll() {
    PoseInput in; in.aim = 1; in.aimAt = {0, 1.5f, -10};
    Ragdoll d; d.start(animate(in), {}, J_HEAD, {0, 0.5f, 2.4f});
    float slow = 0;
    for (int i = 0; i < 60 * 5; i++) { d.step(DT, 0); if (i == 20) slow = d.p[J_HEAD].y; }
    CHECK(slow > 0.3f);
    for (auto& p : d.p) { CHECK(std::isfinite(p.x) && p.y > -0.01f && len(p) < 3); }
    CHECK(d.p[J_HEAD].y < 0.45f && d.p[J_PELVIS].y < 0.4f);
    float stretch = len(d.p[J_KNL] - d.p[J_HIL]) / len(restPose().p[J_KNL] - restPose().p[J_HIL]);
    CHECK(stretch > 0.9f && stretch < 1.1f);
    auto m = skinMatrices(restPose());
    for (auto& b : m) CHECK(len(b.point({0.3f, 1, 0.1f}) - Vec3{0.3f, 1, 0.1f}) < 1e-3f);  // rest pose = identity
}
static void parser() {
    Mission m;
    CHECK(!Mission::parse("node|0|0|0|0|\nbidule|1\nend", m).empty());
    CHECK(!Mission::parse("node|0|0|0|0|5\nend", m).empty());
    CHECK(!Mission::parse("node|0|0|0|0|\nenemy|a|pistol|0|0|3\nend", m).empty());
    CHECK(!Mission::parse("node|0|0|0|0|\nwait|1", m).empty());
}

// Plays a mission the way a careful human would: look, aim, shoot, reload, move.
static World play(bool spare, int difficulty, bool earlyShot = false, bool passiveInDuel = false) {
    World w;
    w.colliders = parseColliders(slurp("colliders.txt"));
    Settings s; s.difficulty = difficulty;
    w.load(parsed(slurp("missions/m01.txt")), s, 11 + difficulty);
    Quat head;
    int i = 0, foul = 0, stuck = 0, deathsSeen = 0;
    for (; i < 60 * 60 * 15 && !w.finished; i++) {
        Controls c;
        Vec3 eye = w.eye();
        const Enemy* foe = nullptr;
        float best = 1e9f;
        for (auto& e : w.enemies) {
            if (!e.alive() || e.kind == "npc" || (!e.hostile() && !w.choosing)) continue;
            Vec3 t = lerp(e.pose.p[J_CHEST], e.pose.p[J_NECK], 0.7f);
            Vec3 from = eye; from.y = 1.62f;
            auto h = w.raycast(from, norm(t - from), 0);
            float score = len(t - from) + (h.enemy < 0 ? 1000 : 0);
            if (score < best) { best = score; foe = &e; }
        }
        Vec3 look = eye + Vec3{0, 0, -5};
        bool visible = foe && best < 1000;
        if (foe) look = lerp(foe->pose.p[J_CHEST], foe->pose.p[J_NECK], 0.7f);
        else for (auto& t : w.targets) if (!t.broken) { look = t.pos + Vec3{0, 0.12f, 0}; visible = true; break; }
        if (w.travelTo >= 0 && !foe && w.travelTo != w.nodeId) {
            int go = w.travelTo;
            for (auto& n : w.mission.nodes) if (n.id == w.nodeId) { bool direct = false; for (int l : n.links) direct |= l == go; if (!direct) go = n.links[0]; }
            look = w.mission.node(go)->pos + Vec3{0, 1.2f, 0};
            if (i % 20 == 0) c.moveY = 1;
        }
        head = nlerp(head, lookAt(eye, look), 0.25f);
        if (w.duel == DuelPhase::Stare) { if (earlyShot && !foul) { c.fire = i % 30 == 0; if (c.fire && w.honor < 0) foul = 1; } }
        else if (w.duel == DuelPhase::Draw) c.fire = !(passiveInDuel && !deathsSeen) && i % 6 == 0;
        else if (w.choosing) { if (spare) c.cover = i % 60 == 0; else c.fire = i % 60 == 0; }
        else if (visible && i % 24 == 0) c.fire = true;
        else if (!visible && !w.covered && i % 30 == 0 && w.hostiles()) c.cover = true;
        if (w.health < 0.45f && !w.covered) { c.fire = false; c.cover = true; }
        if (w.health < 0.8f && w.covered) c.fire = false;
        deathsSeen = w.stats.deaths;
        w.step(DT, c, head);
        w.takeEvents();
        (void)stuck;
    }
    printf("  difficulté %d : %.0f s, %d tirs, %d touchés, %d têtes, %d morts, honneur %d, %s\n", difficulty, i * DT, w.stats.shots, w.stats.hits, w.stats.heads, w.stats.deaths, w.honor, w.outcome.c_str());
    if (!w.finished) printf("  bloqué : objectif « %s », abri %d, hostiles %d\n", w.objective.c_str(), w.nodeId, w.hostiles());
    return w;
}
static void mission() {
    for (int d = 0; d < 3; d++) { World w = play(true, d); CHECK(w.finished && w.outcome == "spared" && w.honor == 3); }
    World k = play(false, 1); CHECK(k.finished && k.outcome == "executed" && k.honor == -3);
    World e = play(true, 1, true); CHECK(e.finished && e.honor < 3);
    World p = play(true, 1, false, true); CHECK(p.finished && p.stats.deaths >= 1);
}

int main(int argc, char** argv) {
    struct { const char* n; void (*f)(); } T[] = {{"math", math}, {"lens", lens}, {"settings", settings}, {"input", input}, {"weapons", weapons}, {"cover", cover},
                                                {"timing", timing}, {"ragdoll", ragdoll}, {"parser", parser}, {"mission", mission}};
    for (auto& t : T) if (argc < 2 || !strcmp(argv[1], t.n)) { int b = fails; t.f(); printf("%s %s\n", fails == b ? "ok   " : "ÉCHEC", t.n); }
    return fails != 0;
}
