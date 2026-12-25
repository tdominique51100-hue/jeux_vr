#pragma once
#include <functional>
#include <set>
#include "../core/input.h"
#include "../core/settings.h"
#include "mission.h"
#include "pose.h"

enum class Weapon { Revolver, Carbine, Shotgun, Count };
struct WeaponSpec {
    const char* name;
    int capacity, pellets;
    float interval, reloadStart, reloadRound, spreadDeg, damage, recoil;
};
const WeaponSpec& spec(Weapon);

enum class Ev { ShotPlayer, ShotEnemy, Empty, ReloadRound, ReloadDone, Swap, ImpactWood, ImpactStone, ImpactMetal, ImpactDirt, ImpactBody, Glass,
                Whiz, Hurt, Death, Say, Bell, FocusOn, FocusOff, Travel, Music, Heartbeat, Tick, EnemyDown, Blast, Use, Rope };
struct Event { Ev type; Vec3 pos, dir; int value = 0; std::string text; };

enum class EnemyState { Run, Hidden, Rise, Aim, Lower, Stagger, Dead, Duel, Wounded, Wait };
struct Enemy {
    int id = 0;
    std::string name, kind, body, stance;     // kind: pistol, rifle, shotgun, gatling, boss, npc, ally
    Vec3 pos, target;
    float yaw = 0, health = 1, timer = 0, expose = 0, aim = 0, recoil = 0, flinch = 0, walk = 0, speed = 0, draw = 0, breath = 0;
    int shotsLeft = 0, shotsFired = 0, cover = -1;
    std::vector<int> covers;
    EnemyState state = EnemyState::Hidden;
    Ragdoll doll;
    Pose pose;
    bool alive() const { return state != EnemyState::Dead; }
    bool hostile() const { return alive() && !friendly() && state != EnemyState::Wounded; }
    bool friendly() const { return kind == "npc" || kind == "ally"; }
    bool longGun() const { return kind == "rifle" || kind == "shotgun" || kind == "ally"; }
    int foe = -1;               // ally: id of the enemy it aims at
    float ground = 0;           // where the body lands
};
struct Target {
    Vec3 pos; std::string kind = "bottle"; bool needed = true, broken = false;
    float radius() const { return kind == "powder" ? 0.31f : kind == "bottle" ? 0.05f : 0.13f; }
    float height() const { return kind == "powder" ? 0.9f : kind == "rope" ? 0.7f : 0.24f; }
};
struct Usable { Vec3 pos; std::string model, label; bool active = false; };  // looked at, then "fire"
struct Tracer { Vec3 a, b; float age = 0; bool enemy = false; };

struct Controls {  // one frame of player intent
    bool fire = false, cover = false, reload = false, weapon = false, focus = false;
    int moveX = 0, moveY = 0;
};
Controls controlsFrom(const Input&);

struct Stats { int shots = 0, hits = 0, heads = 0, deaths = 0; float time = 0; };
enum class DuelPhase { None, Stare, Draw, Won };

class World {
public:
    Mission mission;
    Settings settings;
    Colliders colliders;
    std::map<std::string, float> voiceSeconds;

    void load(Mission m, const Settings& s, unsigned seed = 1, int number = 1);
    void step(float dt, const Controls& c, Quat head);
    std::vector<Event> takeEvents();

    // Player
    int nodeId = 0;
    float stand = 0, health = 1, fade = 1, focusMeter = 1, recoil = 0, flash = 0, reloadPose = 0, swapPose = 0, hurtFlash = 0;
    bool covered = true, focus = false, dead = false, finished = false, holstered = false;
    float hurtYaw = 0;  // direction of the last hit, world heading
    Weapon weapon = Weapon::Revolver;
    std::array<int, 3> ammo{6, 12, 5};
    std::array<bool, 3> owned{true, false, false};
    bool reloading = false;
    Vec3 eye() const;
    float coverHeading() const;
    float timeScale() const { return focus ? 0.3f : 1.f; }  // Œil de faucon

    // World
    std::vector<Enemy> enemies;
    std::vector<Target> targets;
    std::vector<Tracer> tracers;
    std::string objective, subtitle, speaker, toast, music;
    float toastLeft = 0, subtitleLeft = 0;
    std::set<int> openNodes;
    int travelTo = -1;
    DuelPhase duel = DuelPhase::None;
    bool choosing = false;
    std::string choiceSpare, choiceKill, outcome;  // outcome: "", "spared", "executed"
    int honor = 0;
    std::set<std::string> flags;   // choices remembered from one mission to the next
    std::set<std::string> hidden;  // models taken out of the scenery by the story
    Usable usable;
    float countdown = 0, cardLeft = 0;
    float scrollSpeed = 0, scrollWanted = 0, scrolled = 0;  // the country running past the train
    std::string cardTitle, cardText;
    bool armed() const { return owned[0] || owned[1] || owned[2]; }
    bool gazeOnUsable(Quat head) const;
    bool holds(const std::string& cond) const;
    Stats stats;
    float clock = 0;

    struct Hit { float t = 1e9f; int enemy = -1, target = -1; Joint joint = J_CHEST; char material = 0; bool head = false; };
    Hit raycast(Vec3 from, Vec3 dir, float assist, bool hitEnemies = true) const;
    int hostiles() const;

private:
    struct Solid { Box box; Vec3 pos; float yaw, scale; const std::string* model; };
    std::vector<Solid> solids_;
    std::vector<Event> events_;
    Rng rng_;
    size_t script_ = 0;
    bool started_ = false;
    float scriptTimer_ = 0, fireCooldown_ = 0, reloadTimer_ = 0, regenDelay_ = 0, deathTimer_ = 0, duelTimer_ = 0, heart_ = 0, choiceTimer_ = 0, travelTimer_ = -1, focusLock_ = 0;
    int travelNode_ = -1, nextId_ = 1;
    bool duelFoul_ = false;
    struct Save { size_t script; int node; std::array<int, 3> ammo; std::array<bool, 3> owned; std::set<int> open; int honor; std::string outcome, music, objective; std::set<std::string> hidden, flags; float scroll; } save_;

    void emit(Ev t, Vec3 p = {}, Vec3 d = {}, int v = 0, std::string s = {}) { events_.push_back({t, p, d, v, std::move(s)}); }
    void runScript(float dt);
    bool runStep(const Step&, float dt);
    void checkpoint();
    void restore();
    void playerWeapons(float dt, const Controls&, Quat head);
    void shoot(Quat head);
    void playerMove(float dt, const Controls&, Quat head);
    void stepEnemy(Enemy&, float dt);
    void enemyShoot(Enemy&);
    void allyShoot(Enemy&);
    void explode(Vec3 at, float radius);
    void breakTarget(size_t i, Vec3 dir);
    void resetPowder();
    void kill(Enemy&, Joint hit, Vec3 impulse);
    void hurtEnemy(Enemy&, const Hit&, Vec3 dir, float dmg);
    void stepDuel(float dt, const Controls&, Quat head);
    void hurt(float dmg, Vec3 from);
    void setToast(const std::string& s, float t = 4) { toast = s; toastLeft = t; }
    Pose poseOf(const Enemy&) const;
    int shooters() const;
};
