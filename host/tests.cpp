#include <cstdio>
#include <cstring>
#include <fstream>
#include <sstream>
#include "../app/src/main/cpp/core/lens.h"
#include "bot.h"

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
    Settings s; s.ipdMm = 61.5f; s.honorBy[3] = -3; s.flags = {"brandt"}; s.bindings[0] = {SRC_MOUSE, 1};
    Settings t = Settings::parse(s.serialize());
    CHECK(t.ipdMm == 61.5f && t.honorBy[3] == -3 && t.honorWithout(4) == 0 && t.honorWithout(1) == -3 && t.flags.count("brandt") && t.bindings[0] == s.bindings[0]);
    CHECK(Settings::parse("honor=-4").honorBy[0] == -4);  // file of version 0.1
    t = Settings::parse("ipd=900\nlens=nan\nunlocked=-4\nbind99=1,1\n\x01\xff==\ndifficulty=abc\nscale=");
    CHECK(t.ipdMm == 68 && t.lensDistMm == 42 && t.unlocked == 1 && t.difficulty == 1 && t.imageScale == 1);
}
static void input() {
    Input in;
    in.beginLearn();
    auto wait = [&] { for (int i = 0; i < 40; i++) in.tick(DT); };
    for (int i = 0; i < 60 * 60 * 5; i++) in.tick(DT);  // the headset is being put on: nothing is skipped
    CHECK(in.learning() && in.learningAction() == Action::Reload);
    in.rawKey(SRC_MOUSE, 1, true); in.rawKey(SRC_MOUSE, 1, false); wait();   // A sends a mouse button
    in.rawKey(SRC_MOUSE, 1, true);
    CHECK(in.duplicateRefused() && in.learningAction() == Action::Weapon); wait();
    in.rawKey(SRC_KEY, 24, true); wait();   // volume up (music mode)
    in.rawKey(SRC_KEY, 87, true); wait();   // media next
    in.rawKey(SRC_KEY, 4, true); wait();    // Android "back"
    CHECK(in.learningAction() == Action::Fire);
    in.rawKey(SRC_KEY, 85, true); wait();
    for (int i = 0; i < 21 * 60; i++) in.tick(DT);  // missing trigger: skipped after 20 s
    CHECK(in.learningAction() == Action::Up);
    in.rawAxis(1, -1); wait(); in.rawAxis(1, 0);
    CHECK(in.learningAction() == Action::Left);     // a stick gives both directions at once
    in.rawAxis(0, -1); wait(); in.rawAxis(0, 0);
    CHECK(!in.learning() && in.learnSucceeded());
    in.endFrame(); in.rawAxis(1, 1); CHECK(in.pressed(Action::Down)); in.rawAxis(1, 0); in.rawAxis(0, 1); CHECK(in.pressed(Action::Right)); in.rawAxis(0, 0); in.endFrame();
    in.rawKey(SRC_KEY, 24, true); CHECK(in.pressed(Action::Weapon)); in.rawKey(SRC_KEY, 24, false);
    in.endFrame(); CHECK(!in.pressed(Action::Weapon));
    in.rawAxis(1, -0.9f); CHECK(in.pressed(Action::Up)); in.endFrame();
    in.rawAxis(1, -0.5f); in.rawAxis(1, -0.9f); CHECK(!in.pressed(Action::Up)); in.rawAxis(1, 0);
    in.rawKey(SRC_KEY, 4, true); CHECK(in.pauseRequested()); in.endFrame();
    for (int i = 0; i < 120; i++) { in.tick(DT); CHECK(!in.pauseRequested()); }  // one press, one pause
    in.rawKey(SRC_KEY, 4, false);
    Settings s; s.bindings = in.bindings; s.padDone = true;           // next launch
    Settings t = Settings::parse(s.serialize());
    CHECK(t.padDone && t.bindings == in.bindings);
    CHECK(!Settings::parse("setup=1").padDone);
    Bindings before = in.bindings;
    in.beginLearn(); in.cancelLearn();
    CHECK(!in.learning() && !in.learnSucceeded() && in.bindings == before);
    Input keys; keys.beginLearn();                                    // a remote whose stick sends arrows: four directions asked
    for (int k = 0; k < ACTIONS; k++) { for (int i = 0; i < 40; i++) keys.tick(DT); CHECK(keys.learning()); keys.rawKey(SRC_KEY, 10 + k, true); }
    CHECK(keys.learnSucceeded());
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
    w.covered = true; w.stand = 0;
    int shots = 0;
    for (int i = 0; i < 60 * 60; i++) { w.step(DT, {}, {}); for (auto& e : w.takeEvents()) shots += e.type == Ev::ShotEnemy; }
    CHECK(shots > 5 && w.health == 1 && !w.stats.deaths);
    World f = arena("enemy|A|rifle|9|0|2\nwait|999", 2);  // flanked: cover does not help
    f.covered = true; f.stand = 0;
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
static void story() {
    // A powder barrel kills around it, sets off its neighbour and comes back after a death.
    World w = arena("powder|0.6|0|-12\npowder|1.5|0|-14\nenemy|A|pistol|0|-14|1\nclear|0\nuse|0|1.4|-3|-|prendre\ndisarm\ncountdown|1\nwait|99", 1);
    CHECK(w.targets.size() == 2);
    for (int i = 0; i < 240; i++) w.step(DT, {}, {});
    Controls fire; fire.fire = true;
    w.covered = false; w.stand = 1;
    w.step(DT, fire, lookAt(w.eye(), {0.6f, 0.4f, -12}));
    CHECK(w.targets[0].broken && w.targets[1].broken && !w.hostiles());
    for (int i = 0; i < 60; i++) w.step(DT, {}, {});
    CHECK(w.usable.active);
    int shots = w.stats.shots;
    w.step(DT, fire, lookAt(w.eye(), {4, 1, -1})); CHECK(w.usable.active);
    shots = w.stats.shots;
    w.step(DT, fire, lookAt(w.eye(), {0, 1.4f, -3})); CHECK(!w.usable.active && w.stats.shots == shots);
    for (int i = 0; i < 30; i++) w.step(DT, fire, {});
    CHECK(!w.armed() && w.stats.shots == shots);
    for (int i = 0; i < 60 * 5; i++) w.step(DT, {}, {});
    CHECK(w.stats.deaths == 1 && w.targets.size() == 2 && !w.targets[0].broken && w.armed());
    // Friends shoot at the enemy, and nobody can shoot them.
    World a = arena("enemy|Ami|ally|-3|0|1\nenemy|A|pistol|0|-14|1\nwait|999", 1);
    a.step(DT, {}, {});
    for (int i = 0; i < 60 * 60 && a.hostiles(); i++) a.step(DT, {}, {});
    CHECK(!a.hostiles() && a.enemies[0].alive());
}
static void parser() {
    Mission m;
    CHECK(!Mission::parse("node|0|0|0|0|\nbidule|1\nend", m).empty());
    CHECK(!Mission::parse("node|0|0|0|0|5\nend", m).empty());
    CHECK(!Mission::parse("node|0|0|0|0|\nenemy|a|pistol|0|0|3\nend", m).empty());
    CHECK(!Mission::parse("node|0|0|0|0|\nwait|1", m).empty());
    CHECK(Mission::parse("node|0|0|0|0|1\nnode|1|0|-5|0|0,2\nnode|2|0|-9|0|1|2.5\n?!brandt|wait|1\nend", m).empty());
    CHECK(m.next(0, 2) == 1 && m.next(1, 2) == 2 && m.next(2, 2) == 2 && m.nodes[2].pos.y == 2.5f && m.steps[0].cond == "!brandt");
}

static std::string file(int n) { char f[32]; snprintf(f, sizeof f, "missions/m%02d.txt", n); return f; }
static Colliders boxes() { return parseColliders(slurp("colliders.txt") + "\n" + slurp("colliders_sets.txt")); }

static World play(int number, Bot bot, int difficulty, std::set<std::string> flags = {}, int honor = 0, unsigned seed = 11, float dieAfter = 0) {
    World w;
    w.colliders = boxes();
    std::istringstream v(slurp("voices.txt"));
    std::string id; float sec;
    while (v >> id >> sec) w.voiceSeconds[id] = sec;
    Settings s; s.difficulty = difficulty; s.flags = flags; s.honorBy[number == 1 ? 1 : 0] = honor;
    w.load(parsed(slurp(file(number))), s, seed + difficulty, number);
    int i = 0;
    std::set<std::string> seen{""};
    float since = 1e9f;
    for (; i < 60 * 60 * 20 && !w.finished; i++) { Controls c = bot.think(w, DT); w.step(DT, c, bot.head); w.takeEvents();
        // Once per objective, the player falls: the mission must start again from its checkpoint.
        if (dieAfter > 0 && !w.dead && !w.finished && seen.insert(w.objective).second) since = 0;
        if (dieAfter > 0 && (since += DT) > dieAfter && since < 1e6f) { since = 1e9f; w.dead = true; w.health = 0; }
    }
    printf("  m%02d difficulté %d : %.0f s, %d tirs, %d touchés, %d têtes, %d morts, honneur %d, %s\n", number, difficulty, i * DT, w.stats.shots, w.stats.hits, w.stats.heads, w.stats.deaths, w.honor, w.outcome.c_str());
    if (!w.finished) {
        printf("  bloqué : objectif « %s », abri %d, vers %d, hostiles %d\n", w.objective.c_str(), w.nodeId, w.travelTo, w.hostiles());
        for (auto& e : w.enemies) if (e.hostile()) printf("    %s (%s) en %.1f %.1f %.1f, couvert %d, état %d\n", e.name.c_str(), e.kind.c_str(), e.pos.x, e.pos.y, e.pos.z, e.cover, int(e.state));
    }
    return w;
}
static Bot bot(bool spare = true, bool early = false, bool passive = false) { Bot b; b.spare = spare; b.earlyShot = early; b.passiveFirstDuel = passive; return b; }

static void mission() {
    World w = play(1, bot(), 1); CHECK(w.finished && w.outcome == "spared" && w.honor == 3 && w.flags.count("brandt"));
    World k = play(1, bot(false), 1, {"brandt"}, 2); CHECK(k.finished && k.outcome == "executed" && k.honor == -1 && !k.flags.count("brandt"));
    World e = play(1, bot(true, true), 1); CHECK(e.finished && e.honor < 3);
    World p = play(1, bot(true, false, true), 1); CHECK(p.finished && p.stats.deaths >= 1);
}
// Every mission can be finished at every difficulty, with either past.
static void campaign(int first, int last) {
    for (int n = first; n <= last; n++) {
        for (int d = 0; d < 3; d++) CHECK(play(n, bot(), d, {"brandt", "moss", "jonas", "drake", "kane"}, 6).finished);
        CHECK(play(n, bot(false), 1, {}, -6, 23).finished);
    }
}
static void deaths() {
    for (int n = 1; n <= 12; n++) {
        World w = play(n, bot(), 1, {"brandt"}, 0, 31, 4.5f);
        CHECK(w.finished && w.stats.deaths >= 5);
        std::set<std::string> names;
        for (auto& e : w.enemies) if (e.friendly()) CHECK(names.insert(e.name).second);  // nobody comes back twice
    }
}
static bool exists(const std::string& p) { return std::ifstream(std::string(ASSETS) + "/" + p).good(); }
// Everything a mission names must be in the package.
static void content() {
    Colliders col = boxes();
    std::string voices = slurp("voices.txt");
    for (int n = 1; n <= 12; n++) {
        Mission m;
        std::string err = Mission::parse(slurp(file(n)), m);
        if (!err.empty()) { printf("  %s : %s\n", file(n).c_str(), err.c_str()); fails++; continue; }
        auto need = [&](bool ok, const std::string& what) { if (!ok) { printf("  %s : %s\n", file(n).c_str(), what.c_str()); fails++; } };
        need(exists("env/" + m.env + ".txt"), "ambiance " + m.env);
        need(exists("audio/" + m.ambience + ".adp"), "son " + m.ambience);
        std::set<std::string> models(m.scene.begin(), m.scene.end());
        for (auto& p : m.props) models.insert(p.model);
        for (auto& p : m.passing) models.insert(p.model);
        for (auto& c : m.cast) models.insert(c.second.model);
        for (auto& s : m.steps) {
            if (s.cmd == Cmd::Use && s.args[3] != "-") models.insert(s.args[3]);
            if (s.cmd == Cmd::Say) { need(exists("audio/voice_" + s.args[1] + ".adp") && voices.find(s.args[1] + " ") != voices.npos, "voix " + s.args[1]); need(s.args[1].substr(0, 3) == file(n).substr(9, 3), "numéro de voix " + s.args[1]); }
            if (s.cmd == Cmd::Music) need(exists("audio/music_" + s.args[0] + ".adp"), "musique " + s.args[0]);
            if ((s.cmd == Cmd::Enemy && (s.args[1] == "npc" || s.args[1] == "ally" || s.args[1] == "wounded")) || s.cmd == Cmd::Duel) need(m.cast.count(s.args[0]), "personnage sans modèle : " + s.args[0]);
            if (s.cmd == Cmd::Hide || s.cmd == Cmd::Show) { bool found = false; for (auto& p : m.props) found = found || p.model == s.args[0]; need(found, "décor absent " + s.args[0]); }
        }
        models.erase("burning");
        for (auto& x : models) need(exists("models/" + x + ".msh"), "modèle " + x);
        // Nobody starts inside a wall, and crouching at a cover puts something solid in front of the player.
        World w; w.colliders = col; w.load(m, Settings(), 1, n);
        for (auto& nd : m.nodes) {
            Vec3 eye = nd.pos + Vec3{0, 1.62f, 0};
            float open = 0;
            for (int a = 0; a < 16; a++) open += w.raycast(eye, Quat::yaw(a * PI / 8).forward(), 0).t > 0.35f;
            need(open >= 12, "abri " + std::to_string(nd.id) + " : joueur dans un mur");
        }
    }
}

int main(int argc, char** argv) {
    struct { const char* n; void (*f)(); } T[] = {{"math", math}, {"lens", lens}, {"settings", settings}, {"input", input}, {"weapons", weapons}, {"cover", cover},
                                                {"timing", timing}, {"ragdoll", ragdoll}, {"story", story}, {"parser", parser}, {"mission", mission}, {"content", content},
                                                {"deaths", deaths},
                                                {"chapter1", [] { campaign(2, 3); }}, {"chapter2", [] { campaign(4, 6); }}, {"chapter3", [] { campaign(7, 9); }}, {"chapter4", [] { campaign(10, 12); }}};
    if (argc > 2) { campaign(atoi(argv[2]), atoi(argv[2])); return fails != 0; }  // tests mission <n>
    for (auto& t : T) if (argc < 2 || !strcmp(argv[1], t.n)) { int b = fails; t.f(); printf("%s %s\n", fails == b ? "ok   " : "ÉCHEC", t.n); }
    return fails != 0;
}
