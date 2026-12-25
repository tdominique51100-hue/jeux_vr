#include "app.h"
#include <sstream>

namespace {
constexpr int MISSIONS = 12;
const Color CREAM{0.96f, 0.88f, 0.72f, 1}, GOLD{0.95f, 0.68f, 0.25f, 1}, DIM{0.62f, 0.55f, 0.45f, 1}, RED{0.9f, 0.25f, 0.15f, 1}, PANEL{0.045f, 0.03f, 0.02f, 0.82f};
const char* TITLES[MISSIONS] = {"Retour à Red Hollow", "Le saloon du Corbeau", "La banque de Mercy", "Embuscade au canyon", "Le train de 21 h 10", "Le ranch assiégé",
                                "La mine Santa Rita", "Le pont de corde", "Le duel de midi", "L'évasion", "L'assaut de Fort Vane", "Face à Silas"};
const char* CHAPTERS[] = {"Cendres", "La piste", "Sous la terre", "Le jugement"};
const char* GUNS[] = {"revolver", "carbine", "shotgun"};
std::string pct(float v) { return std::to_string(int(std::lround(v * 100))) + " %"; }
std::string mm(float v) { char b[24]; snprintf(b, sizeof b, "%.1f mm", v); for (char& c : b) if (c == '.') c = ','; return b; }
std::vector<std::string> wrapText(const Renderer& r, const std::string& s, float size, float width) {
    std::vector<std::string> out;
    std::istringstream in(s);
    std::string line, w;
    while (in >> w) {
        std::string t = line.empty() ? w : line + " " + w;
        if (!line.empty() && r.textWidth(t, size, 0) > width) { out.push_back(line); line = w; } else line = t;
    }
    if (!line.empty()) out.push_back(line);
    return out;
}
}

void App::start(AssetReader r, const std::string& saved) {
    read_ = std::move(r);
    settings = Settings::parse(saved);
    input.bindings = settings.bindings;
    mixer.load(read_);
    mixer.setVolume(settings.volume, settings.music);
    std::istringstream v(textOf(read_("voices.txt")));
    std::string id; float sec;
    while (v >> id >> sec) world.voiceSeconds[id] = sec;
    world.colliders = parseColliders(textOf(read_("colliders.txt")) + "\n" + textOf(read_("colliders_sets.txt")));
    // Joint positions exported with the characters, so that meshes and animation share one skeleton
    std::istringstream sk(textOf(read_("skeleton.txt")));
    Pose rest = restPose();
    int n = 0;
    while (n < JOINTS && sk >> rest.p[n].x >> rest.p[n].y >> rest.p[n].z) n++;
    if (n == JOINTS) restPose() = rest;
    loadWorld(1);
    if (settings.padDone) open(Screen::Menu);
    else { open(Screen::Learn); input.beginLearn(); }
}

void App::loadWorld(int number) {
    char f[32];
    snprintf(f, sizeof f, "missions/m%02d.txt", number);
    Mission m;
    std::string err = Mission::parse(textOf(read_(f)), m);
    if (!err.empty()) { LOGE("%s : %s", f, err.c_str()); return; }
    mission_ = number;
    world.load(m, settings, unsigned(time_ * 1000) + 17, number);
    fx_.clear();
    fires_.clear(); lamps_.clear(); glows_.clear();
    const Vec3 oil{9, 5.2f, 2.2f};
    for (auto& l : world.mission.lamps) lamps_.push_back({l.pos, l.radius, l.color});
    for (auto& p : world.mission.props) {
        Quat q = Quat::yaw(p.yaw);
        if (p.model == "house_burned") { fires_.push_back({p.pos + q.rot({-1.8f, 0.1f, 0.2f}), 1.5f, p.model}); fires_.push_back({p.pos + q.rot({2.0f, 0.1f, 1.4f}), 1.1f, p.model}); }
        // Models that carry their own light: height, reach, strength
        static const struct { const char* model; Vec3 at; float radius, power; } LIT[] = {{"lamp", {0, 2.55f, -0.34f}, 9, 1}, {"lantern", {0, 0.16f, 0}, 7, 0.7f}, {"chandelier", {0, -0.25f, 0}, 22, 6.5f},
                                                                                          {"mineframe_lamp", {0.55f, 2.15f, -0.1f}, 10, 1.3f}, {"walllamp", {0, 0.1f, -0.2f}, 11, 1.4f}};
        for (auto& l : LIT) if (p.model == l.model) { Vec3 at = p.pos + q.rot(l.at); lamps_.push_back({at, l.radius, oil * l.power}); glows_.push_back(at); }
        if (p.model == "campfire") fires_.push_back({p.pos + Vec3{0, 0.1f, 0}, 0.7f, p.model});
        if (p.model == "burning") fires_.push_back({p.pos, 1.4f * p.scale, p.model});
    }
    if (glReady_) glCreated();
}

void App::glCreated() {
    if (!glReady_) renderer.init(read_);
    glReady_ = true;
    renderer.setEnvironment(world.mission.env);
    props_.clear();
    passing_.clear();
    auto item = [&](const Prop& p) {
        DrawItem d{p.model == "burning" ? nullptr : renderer.mesh(p.model), Mat4::trs(p.pos, Quat::yaw(p.yaw), {p.scale, p.scale, p.scale})};
        d.tint[0] = p.tint.x; d.tint[1] = p.tint.y; d.tint[2] = p.tint.z;
        return d;
    };
    for (auto& g : world.mission.scene) props_.push_back({renderer.mesh(g), {}});
    for (auto& p : world.mission.props) props_.push_back(item(p));
    for (auto& p : world.mission.passing) passing_.push_back(item(p));
    for (auto& s : world.mission.steps) if (s.cmd == Cmd::Use && s.args[3] != "-") renderer.mesh(s.args[3]);
    for (auto& r : world.mission.cast) renderer.mesh(r.second.model);
    for (auto* g : {"revolver", "carbine", "shotgun", "hand_revolver", "hand_carbine", "hand_shotgun", "bottle", "bandit_a", "bandit_b", "bandit_c", "bandit_d", "bandit_e", "powder", "padlock", "ropeknot"}) renderer.mesh(g);
}

void App::glResized(const ScreenInfo& s) { renderer.setLens(settings); renderer.resize(s); }

bool App::takeSave(std::string& out) {
    if (!save_) return false;
    save_ = false;
    settings.bindings = input.bindings;
    out = settings.serialize();
    return true;
}

void App::suspend() {
    input.releaseAll();
    mixer.stopVoices();
    if (screen_ == Screen::Game) open(Screen::Pause);
}

void App::controllerLost() {
    input.releaseAll();
    if (screen_ != Screen::Game) return;
    open(Screen::Pause);
    notice_ = "Manette déconnectée. Rallume-la, puis reprends."; noticeLeft_ = 30;
}

void App::startMission(int n) {
    loadWorld(n);
    honorBefore_ = world.honor;
    recenter_ = true;
    card_ = 5;
    world.fade = 1;
    mixer.stopAll();
    music_.clear();
    ambience();
    open(Screen::Game);
}

void App::ambience() {
    mixer.play(world.mission.ambience, {{}, world.mission.ambience == "wind" ? 0.35f : 0.6f, 1, false, true});
    if (world.mission.weather == "rain") mixer.play("rain", {{}, 0.6f, 1, false, true});
    for (auto& l : fires_) mixer.play("fire", {l.pos + Vec3{0, 0.8f, 0}, 1.1f, 1, true, true, false, false, 0});
}

void App::open(Screen s) {
    if (s == Screen::Fit && screen_ != Screen::Fit) fitReturn_ = screen_ == Screen::Learn ? Screen::Menu : screen_;
    screen_ = s;
    selected_ = 0;
    grace_ = 0.35f;
    if (s != Screen::Game) mixer.setSlow(1);
    if (s == Screen::Menu && music_ != "menu") { music_ = "menu"; mixer.stopMusic(); mixer.play("music_menu", {{}, 1, 1, false, true, true}); }
    if (s != Screen::Learn && s != Screen::Game) hudYaw_ = head_.heading();
    buildMenu();
}

void App::buildMenu() {
    items_.clear();
    auto go = [this](Screen s) { return [this, s] { open(s); }; };
    auto slider = [this](float Settings::*p, float step) { return [this, p, step](int d) { settings.*p += d * step; settings.sanitize(); mixer.setVolume(settings.volume, settings.music); if (glReady_) renderer.setLens(settings); }; };
    switch (screen_) {
        case Screen::Menu:
            title_ = "RED HOLLOW";
            items_ = {{"Jouer", "", go(Screen::Missions), {}}, {"Options", "", go(Screen::Options), {}}, {"Régler le casque", "", go(Screen::Fit), {}},
                      {"Configurer la manette", "", [this] { open(Screen::Learn); input.beginLearn(); }, {}}};
            break;
        case Screen::Missions:
            title_ = "MISSIONS";
            for (int i = 0; i < MISSIONS; i++) {
                bool ready = i < settings.unlocked;
                items_.push_back({std::to_string(i + 1) + ". " + TITLES[i], ready ? "" : "verrouillée", ready ? std::function<void()>([this, i] { askMission(i + 1); }) : nullptr, {}});
            }
            items_.push_back({"Retour", "", go(Screen::Menu), {}});
            break;
        case Screen::Options: {
            title_ = "OPTIONS";
            static const char* D[] = {"Facile", "Normale", "Difficile"};
            auto diff = [this](int d) { settings.difficulty = (settings.difficulty + d + 3) % 3; };
            auto assist = [this](int) { settings.aimAssist = !settings.aimAssist; };
            auto moving = [this](int) { settings.movingScenery = !settings.movingScenery; };
            auto fast = [this](int) { settings.fast = !settings.fast; };
            auto subs = [this](int) { settings.subtitles = !settings.subtitles; };
            items_ = {{"Difficulté", D[settings.difficulty], [diff] { diff(1); }, diff}, {"Aide à la visée", settings.aimAssist ? "Oui" : "Non", [assist] { assist(1); }, assist},
                      {"Sous-titres", settings.subtitles ? "Oui" : "Non", [subs] { subs(1); }, subs}, {"Volume", pct(settings.volume), {}, slider(&Settings::volume, 0.1f)},
                      {"Musique", pct(settings.music), {}, slider(&Settings::music, 0.1f)}, {"Paysage qui défile (train)", settings.movingScenery ? "Oui" : "Non", [moving] { moving(1); }, moving},
                      {"Images par seconde", settings.fast ? "120 (chauffe plus)" : "60", [fast] { fast(1); }, fast},
                      {"Ouvrir toutes les missions", settings.unlocked < MISSIONS ? "" : "fait", settings.unlocked < MISSIONS ? std::function<void()>([this] { settings.unlocked = MISSIONS; }) : nullptr, {}}, {"Retour", "", go(Screen::Menu), {}}};
            break;
        }
        case Screen::Fit:
            title_ = "RÉGLAGE DU CASQUE";
            items_ = {{"Écart des yeux", mm(settings.ipdMm), {}, slider(&Settings::ipdMm, 0.5f)}, {"Décalage horizontal", mm(settings.offsetXMm), {}, slider(&Settings::offsetXMm, 0.5f)},
                      {"Décalage vertical", mm(settings.offsetYMm), {}, slider(&Settings::offsetYMm, 0.5f)}, {"Taille de l'image", pct(settings.imageScale), {}, slider(&Settings::imageScale, 0.02f)},
                      {"Courbure", pct(settings.k1), {}, slider(&Settings::k1, 0.02f)},
                      {"Valider", "", [this] { settings.setupDone = true; save(); open(fitReturn_); }, {}}};
            break;
        case Screen::Pause:
            title_ = "PAUSE";
            items_ = {{"Reprendre", "", [this] { noticeLeft_ = 0; open(Screen::Game); }, {}}, {"Recentrer la vue", "", [this] { recenter_ = true; }, {}}, {"Recommencer la mission", "", [this] { askMission(mission_); }, {}},
                      {"Régler le casque", "", go(Screen::Fit), {}}, {"Quitter la mission", "", [this] { mixer.stopAll(); music_.clear(); loadWorld(1); open(Screen::Menu); }, {}}};
            break;
        case Screen::Result: {
            title_ = "MISSION ACCOMPLIE";
            auto& s = world.stats;
            int t = int(s.time);
            int d = world.honor - honorBefore_;
            char tm[16]; snprintf(tm, sizeof tm, "%d:%02d", t / 60, t % 60);
            if (mission_ < MISSIONS) items_ = {{"Mission suivante", "", [this] { askMission(mission_ + 1); }, {}}};
            else items_.clear();
            for (auto& it : std::vector<Item>{{"Menu", "", [this] { mixer.stopAll(); music_.clear(); loadWorld(1); open(Screen::Menu); }, {}}, {"Temps", tm, {}, {}},
                      {"Précision", s.shots ? pct(float(s.hits) / s.shots) : "-", {}, {}}, {"Tirs à la tête", std::to_string(s.heads), {}, {}}, {"Morts", std::to_string(s.deaths), {}, {}},
                      {"Honneur", (d > 0 ? "+" : "") + std::to_string(d), {}, {}}}) items_.push_back(it);
            break;
        }
        default: break;
    }
    selected_ = std::min(selected_, std::max(0, int(items_.size()) - 1));
}

void App::panel(FrameInput& f, Vec3 c, Quat q, float w, float h, Color col) { Renderer::quad(f.ui, c, q.right() * (w / 2), q.up() * (h / 2), col, 1); }

void App::frame(float dt, Quat raw) {
    dt = clampf(dt, 0, 0.1f);
    time_ += dt;
    grace_ -= dt;
    raw = normalize(raw);
    input.tick(dt);
    if (recenter_) { yaw0_ = raw.heading(); recenter_ = false; hudYaw_ = 0; gun_ = {}; }
    head_ = Quat::yaw(-yaw0_) * raw;
    adaptQuality(dt);

    FrameInput f;
    f.head = head_;
    f.time = time_;
    f.eye = world.eye();
    if (screen_ != Screen::Game) f.eye.y = world.mission.node(world.nodeId)->pos.y + 1.6f;
    f.shadowCentre = f.eye + Quat::yaw(head_.heading()).forward() * 18.f;
    bool lost = input.pauseRequested();
    switch (screen_) {
        case Screen::Learn:
            f.plainScreen = true;
            learnFrame(f);
            break;
        case Screen::Loading: {
            f.plainScreen = true;
            Quat q = Quat::yaw(hudYaw_);
            renderer.text(f.ui, "Chargement...", f.eye + q.forward() * 2.5f, q, 0.09f, GOLD, 1);
            if (++loadFrames_ > 3) startMission(wanted_);
            break;
        }
        case Screen::Fit:
            f.plainScreen = true;
            fitFrame(f);
            menuFrame(f, dt);
            break;
        case Screen::Game:
            if (lost) { open(Screen::Pause); scene(f, 0); break; }
            gameFrame(f, dt);
            break;
        default:
            scene(f, screen_ == Screen::Pause ? 0 : dt);
            if (lost && screen_ == Screen::Pause) open(Screen::Game);
            else menuFrame(f, dt);
            break;
    }
    mixer.listener(f.eye, head_);
    if (glReady_) renderer.draw(f);
    input.endFrame();
}

void App::learnFrame(FrameInput& f) {
    if (input.pauseRequested()) input.cancelLearn();  // the phone's own back key
    if (!input.learning()) {
        if (input.learnSucceeded()) { settings.bindings = input.bindings; settings.padDone = true; save(); }  // kept from now on
        open(settings.setupDone ? Screen::Menu : Screen::Fit);
        return;
    }
    Quat q = Quat::yaw(hudYaw_ = damp(hudYaw_, hudYaw_ + std::remainder(head_.heading() - hudYaw_, 2 * PI), 3, 1 / 60.f));
    Vec3 c = f.eye + q.forward() * 2.4f;
    auto line = [&](const std::string& s, float y, float size, Color col, int font = 0) { renderer.text(f.ui, s, c + Vec3{0, y, 0}, q, size, col, font); };
    line("CONFIGURATION DE LA MANETTE", 0.52f, 0.055f, GOLD, 1);
    line(int(input.learningAction()) < 6 ? "Appuie sur :" : "Pousse le :", 0.27f, 0.05f, CREAM);
    line(buttonLabel(input.learningAction()), 0.09f, 0.10f, GOLD);
    line(int(input.learningAction()) < 6 ? "Il servira à : " + std::string(actionLabel(input.learningAction())) : "Il servira à courir d'abri en abri", -0.03f, 0.045f, CREAM);
    line(input.duplicateRefused() ? "Ce bouton est déjà utilisé, choisis-en un autre" : !input.learnStarted() ? "Prends ton temps : la configuration est gardée ensuite" : "Il manque un bouton ? Attends " + std::to_string(int(std::ceil(input.learnTimeLeft()))) + " s pour passer", -0.17f, 0.042f, input.duplicateRefused() ? RED : DIM);
    int step = input.learnStep();
    line(step < 6 ? "Bouton " + std::to_string(step + 1) + " sur 6" : std::string("Joystick"), -0.32f, 0.045f, CREAM);
    if (!input.lastSignal().empty()) line("Dernier signal reçu : " + input.lastSignal(), -0.44f, 0.036f, DIM);
}

void App::fitFrame(FrameInput& f) {
    // Head-locked target: both eyes must fuse it, and the circle must look round and complete.
    Vec3 c = f.eye + head_.forward() * 3.f, r = head_.right(), u = head_.up();
    for (float s : {0.5f, 1.0f, 1.6f, 2.2f}) Renderer::quad(f.ui, c, r * s, u * s, {0.35f, 0.3f, 0.22f, s < 0.6f ? 0.5f : 0.35f}, 2, 1);
    Renderer::quad(f.ui, c, r * 2.6f, u * 0.004f, {0.6f, 0.45f, 0.2f, 0.5f}, 1);
    Renderer::quad(f.ui, c, r * 0.004f, u * 2.6f, {0.6f, 0.45f, 0.2f, 0.5f}, 1);
}

void App::menuFrame(FrameInput& f, float dt) {
    float err = std::remainder(head_.heading() - hudYaw_, 2 * PI);
    if (std::fabs(err) > rad(55)) hudYaw_ += err * (1 - std::exp(-3 * dt));  // follows only when the player turns away
    Quat q = Quat::yaw(hudYaw_);
    bool longList = items_.size() > 8;
    float row = longList ? 0.118f : 0.165f, size = longList ? 0.045f : 0.058f, w = 2.0f, h = items_.size() * row + 0.62f;
    Vec3 c = f.eye + q.forward() * 2.5f + Vec3{0, -0.02f, 0};
    panel(f, c, q, w, h, PANEL);
    float top = h / 2;
    renderer.text(f.ui, title_, c + Vec3{0, top - 0.24f, 0}, q, screen_ == Screen::Menu ? 0.15f : 0.10f, GOLD, 1);
    if (screen_ == Screen::Fit) renderer.text(f.ui, "Croix nette et unique, cercles ronds : c'est bon", c + Vec3{0, top - 0.36f, 0}, q, 0.050f, CREAM);
    // Gaze selection on the panel plane
    Vec3 d = head_.forward(), n = q.forward();
    float t = dot(d, n) > 0.1f ? dot(c - f.eye, n) / dot(d, n) : 0;
    Vec3 hit = f.eye + d * t - c;
    float hx = dot(hit, q.right()), hy = hit.y;
    float first = top - 0.46f;
    static Vec3 lastGaze;
    bool gazeMoved = len(d - lastGaze) > 0.012f;
    if (gazeMoved) lastGaze = d;
    for (size_t i = 0; i < items_.size(); i++) {
        float y = first - i * row;
        if (gazeMoved && t > 0 && std::fabs(hx) < w / 2 && std::fabs(hy - y) < row / 2) selected_ = int(i);
        bool on = int(i) == selected_, active = items_[i].act || items_[i].change;
        if (on && active) Renderer::quad(f.ui, c + Vec3{0, y, 0}, q.right() * (w / 2 - 0.06f), {0, row * 0.44f, 0}, {0.45f, 0.24f, 0.06f, 0.75f}, 1);
        Color col = !active ? DIM : on ? Color{1, 0.95f, 0.85f, 1} : CREAM;
        Vec3 base = c + Vec3{0, y - size * 0.45f, 0};
        renderer.text(f.ui, items_[i].label, base - q.right() * (w / 2 - 0.14f), q, size, col, 0, 0);
        std::string v = items_[i].value;
        if (on && items_[i].change) v = "‹ " + v + " ›";
        renderer.text(f.ui, v, base + q.right() * (w / 2 - 0.14f), q, size, active ? GOLD : col, 0, 1);
    }
    if (t > 0) Renderer::quad(f.ui, f.eye + d * std::fmin(t, 6.f), head_.right() * 0.014f, head_.up() * 0.014f, {1, 0.85f, 0.5f, 0.9f}, 3);
    noticeLeft_ -= dt;
    if (noticeLeft_ > 0) renderer.text(f.ui, notice_, c - Vec3{0, h / 2 + 0.1f, 0}, q, 0.045f, RED);
    if (screen_ == Screen::Menu) {
        renderer.text(f.ui, "Regarde un choix et tire pour valider", c - Vec3{0, h / 2 + 0.11f, 0}, q, 0.055f, CREAM);
        if (!renderer.lastError().empty()) renderer.text(f.ui, renderer.lastError().substr(0, 70), c - Vec3{0, h / 2 + 0.2f, 0}, q, 0.034f, RED);
        else if (renderer.screen().heightPx < 1400) renderer.text(f.ui, "Image floue ? Paramètres du téléphone > Affichage > Résolution : choisis QHD+", c - Vec3{0, h / 2 + 0.2f, 0}, q, 0.042f, RED);
        else if (!diagnostics.empty()) renderer.text(f.ui, diagnostics, c - Vec3{0, h / 2 + 0.2f, 0}, q, 0.030f, DIM);
    }
    if (items_.empty() || grace_ > 0) return;
    int dy = input.pressed(Action::Down) - input.pressed(Action::Up), dx = input.pressed(Action::Right) - input.pressed(Action::Left);
    if (dy) { int k = selected_; do k = (k + dy + int(items_.size())) % int(items_.size()); while (!items_[k].act && !items_[k].change); selected_ = k; mixer.play("ui_move", {{}, 0.5f, 1, false}); }
    auto& it = items_[selected_];
    if (dx && it.change) { it.change(dx); save(); mixer.play("ui_move", {{}, 0.5f, 1, false}); buildMenu(); return; }
    if (input.pressed(Action::Fire)) {
        if (it.act) { mixer.play("ui_ok", {{}, 0.8f, 1, false}); auto act = it.act; act(); save(); if (screen_ == Screen::Options) buildMenu(); }
        else if (it.change) { it.change(1); save(); buildMenu(); }
    }
}

void App::gameFrame(FrameInput& f, float dt) {
    if (card_ <= 1.2f) world.step(dt, controlsFrom(input), head_);  // the title card holds the mission
    f.eye = world.eye();
    events();
    mixer.setSlow(world.focus ? 0.55f : 1);
    scene(f, dt * world.timeScale());
    if (world.armed() && world.cardLeft <= 0 && (world.duel == DuelPhase::None || !world.holstered)) weaponModel(f, dt);
    hud(f, dt);
    f.fade = world.fade;
    f.focus = world.focus;
    f.hurt = world.hurtFlash;
    f.hurtAngle = std::remainder(head_.heading() - world.hurtYaw, 2 * PI);
    f.lowHealth = clampf((0.45f - world.health) / 0.45f, 0, 1) * (0.75f + 0.25f * std::sin(time_ * 6));
    if (world.finished && world.fade >= 1) {
        settings.honorBy[mission_ - 1] = world.honor - honorBefore_;
        settings.flags = world.flags;
        settings.unlocked = std::max(settings.unlocked, std::min(MISSIONS, mission_ + 1));
        settings.sanitize();
        save();
        mixer.stopMusic();
        music_ = "victory";
        mixer.play("music_victory", {{}, 1, 1, false, false, true});
        open(Screen::Result);
    }
}

void App::events() {
    auto pitch = [&] { return 0.94f + 0.12f * (float(rand() % 1000) / 1000); };
    auto at = [&](const std::string& s, const Event& e, float gain, float echo = 0.25f) { mixer.play(s, {e.pos, gain, pitch(), true, false, false, false, echo}); };
    auto self = [&](const std::string& s, float gain) { mixer.play(s, {{}, gain, pitch(), false}); };
    for (auto& e : world.takeEvents()) {
        fx_.event(e);
        switch (e.type) {
            case Ev::ShotPlayer: {
                mixer.play(std::string("shot_") + GUNS[e.value], {{}, 1.0f, pitch(), false, false, false, false, 0.55f});
                haptics_.push_back({e.value == 2 ? 70 : 40, 255});
                fx_.muzzle(e.pos + head_.rot({0.13f, -0.12f, -0.35f}), e.dir, e.value == 2 ? 1.5f : 1);
                break;
            }
            case Ev::ShotEnemy: at(e.value == 2 ? "shot_shotgun" : e.value == 1 ? "shot_carbine" : "shot_revolver", e, 1.5f, 0.6f); break;
            case Ev::Empty: self("empty", 0.8f); break;
            case Ev::ReloadRound: self("reload_round", 0.7f); haptics_.push_back({12, 90}); break;
            case Ev::ReloadDone: self("reload_done", 0.8f); haptics_.push_back({20, 140}); break;
            case Ev::Swap: self("swap", 0.7f); break;
            case Ev::ImpactWood: at("impact_wood", e, 0.9f); break;
            case Ev::ImpactStone: at("impact_stone", e, 0.9f); break;
            case Ev::ImpactMetal: at("impact_metal", e, 0.8f); break;
            case Ev::ImpactDirt: at("impact_dirt", e, 0.7f); break;
            case Ev::ImpactBody: at("impact_body", e, 1.0f); hitMark_ = 1; break;
            case Ev::Glass: at("glass", e, 1.0f); hitMark_ = 1; break;
            case Ev::Rope: at("impact_wood", e, 1.2f); at("creak", e, 1.2f); hitMark_ = 1; break;
            case Ev::Use: self("pickup", 1); haptics_.push_back({30, 160}); break;
            case Ev::Blast: at("explosion", e, 3.0f, 0.6f); haptics_.push_back({350, 255}); break;
            case Ev::Whiz: at("whiz", e, 0.9f, 0); break;
            case Ev::Hurt: self("hurt", 1); haptics_.push_back({160, 255}); break;
            case Ev::Death: self("death", 1); haptics_.push_back({500, 200}); break;
            case Ev::EnemyDown: at("groan" + std::to_string(1 + rand() % 3), e, 1.1f); killMark_ = 1; break;
            case Ev::Say:
                mixer.stopVoices();
                if (mixer.has("voice_" + e.text)) mixer.play("voice_" + e.text, {e.pos, 1.7f, 1, e.value == 0, false, false, true, 0.12f});
                break;
            case Ev::Bell: at("bell", e, 2.5f, 0.6f); haptics_.push_back({60, 255}); break;
            case Ev::FocusOn: self("focus_on", 0.9f); break;
            case Ev::FocusOff: self("focus_off", 0.9f); break;
            case Ev::Travel: self("steps", 0.8f); break;
            case Ev::Heartbeat: self("heart", 0.9f); haptics_.push_back({25, 80}); break;
            case Ev::Music:
                if (music_ == e.text) break;
                music_ = e.text;
                mixer.stopMusic();
                mixer.play("music_" + music_, {{}, 1, 1, false, true, true});
                break;
            default: break;
        }
    }
}

void App::scene(FrameInput& f, float dt) {
    fx_.step(dt);
    f.items.clear();
    size_t fixed = world.mission.scene.size();
    for (size_t i = 0; i < props_.size(); i++) if (i < fixed || !world.hidden.count(world.mission.props[i - fixed].model)) f.items.push_back(props_[i]);
    if (!passing_.empty()) {  // the train stands still and the country runs past it
        float L = world.mission.period, at = settings.movingScenery ? world.scrolled : 0;
        for (auto& p : passing_) for (int k = -2; k <= 1; k++) {
            DrawItem d = p;
            d.model.m[14] += at + k * L;
            if (d.mesh && d.model.m[14] > -260 && d.model.m[14] < 160) f.items.push_back(d);
        }
    }
    float flick = 0.8f + 0.2f * std::sin(time_ * 11) * std::sin(time_ * 7.3f) + 0.1f * std::sin(time_ * 23);
    std::vector<Light> lights;
    for (auto& l : lamps_) lights.push_back(l);
    for (auto& l : fires_) if (!world.hidden.count(l.model)) { lights.push_back({l.pos + Vec3{0, l.size * 0.9f, 0}, 17, Vec3{34, 14, 4} * (flick * l.size)}); if (dt > 0) fx_.burn(l.pos, l.size, dt); }
    std::sort(lights.begin(), lights.end(), [&](auto& a, auto& b) { return len(a.pos - f.eye) / a.radius < len(b.pos - f.eye) / b.radius; });
    if (lights.size() > 5) lights.resize(5);
    if (fx_.blast() > 0.02f) lights.insert(lights.begin(), {fx_.blastAt() + Vec3{0, 1, 0}, 40, Vec3{260, 150, 60} * fx_.blast()});
    bool roofed = world.raycast(f.eye, {0, 1, 0}, 0, false).t < 12;
    if (world.mission.weather == "rain" && !roofed) {
        fx_.rain(f.fx, f.eye, time_, head_);
        if ((thunder_ -= dt) < 0) { thunder_ = 9 + float(rand() % 1000) / 90; mixer.play("thunder", {{}, 0.9f, 0.85f + float(rand() % 100) / 330, false}); }
        if (thunder_ > 0 && thunder_ < 0.35f && int(thunder_ * 22) % 3 != 1) lights.insert(lights.begin(), {f.eye + Vec3{14, 26, -20}, 130, Vec3{2600, 3000, 3900}});
    }
    if (world.mission.weather == "dust" && !roofed) fx_.dust(f.eye, dt);
    if (world.mission.weather == "train") fx_.locomotive({0, 5.0f, -68}, dt);
    if (world.flash > 0.05f && screen_ == Screen::Game) lights.insert(lights.begin(), {f.eye + head_.forward() * 0.9f, 14, Vec3{30, 19, 9} * world.flash});
    f.lights = lights;

    if (lights.size() > 6) lights.resize(6);
    f.lights = lights;
    static std::array<Mat4, BONES> bones[32];
    size_t nb = 0;
    for (auto& e : world.enemies) {
        if (nb >= 32) break;
        static const char* KIND[] = {"bandit_a", "bandit_b", "bandit_c", "bandit_d", "bandit_e"};
        const std::string body = e.body.empty() ? KIND[e.id % 5] : e.body;
        bones[nb] = skinMatrices(e.pose);
        f.items.push_back({renderer.mesh(body), Mat4::trs(e.pos, {}), &bones[nb++]});
        bool gun = e.kind != "npc" && e.kind != "gatling" && (e.alive() ? e.state != EnemyState::Wounded && !(e.state == EnemyState::Duel && e.draw < 0.2f) : e.doll.age < 0.25f);
        if (gun) {
            Vec3 w = e.pose.p[J_WRR], h = e.pose.p[J_HAR], d = norm(h - w), r = norm(cross(d, std::fabs(d.y) > 0.9f ? Quat::yaw(e.yaw).forward() * (d.y < 0 ? 1.f : -1.f) : Vec3{0, 1, 0})), u = cross(r, d);
            const char* g = e.kind == "rifle" || e.kind == "ally" ? "carbine" : e.kind == "shotgun" ? "shotgun" : "revolver";
            f.items.push_back({renderer.mesh(g), Mat4::basis(r, u, -d, lerp(w, h, 0.55f) - u * 0.02f)});
        }
    }
    for (auto& t : world.targets) {
        if (t.broken || t.kind == "none") continue;
        f.items.push_back({renderer.mesh(t.kind == "powder" ? "powder" : t.kind == "rope" ? "ropeknot" : t.kind == "lock" ? "padlock" : "bottle"), Mat4::trs(t.pos, {})});
    }
    if (world.usable.active && world.usable.model != "-") f.items.push_back({renderer.mesh(world.usable.model), Mat4::trs(world.usable.pos, {})});

    fx_.build(f.fx, head_, f.eye, world);
    for (auto& l : fires_) if (!world.hidden.count(l.model)) {
        for (int i = 0; i < 5; i++) {
            float a = i * 2.4f, s = l.size * (0.55f + 0.18f * ((i * 7) % 4));
            Vec3 p = l.pos + Vec3{std::cos(a) * l.size * 0.5f, s * 0.95f, std::sin(a) * l.size * 0.5f}, d = p - f.eye;
            Vec3 r = norm(Vec3{-d.z, 0, d.x});
            Renderer::quad(f.fx, p, r * (s * 0.75f), {0, s, 0}, {1, 1, 1, 0.95f}, 2, i * 0.137f + l.pos.x * 0.01f);
        }
        Renderer::quad(f.fx, l.pos + Vec3{0, l.size, 0}, head_.right() * (l.size * 2.6f), head_.up() * (l.size * 2.6f), {0.55f, 0.2f, 0.05f, 0.30f * flick}, 4);
    }
    for (auto& l : glows_) Renderer::quad(f.fx, l, head_.right() * 0.55f, head_.up() * 0.55f, {1, 0.6f, 0.25f, 0.5f}, 4);
}

void App::weaponModel(FrameInput& f, float dt) {
    // The gun follows the gaze with a slight lag, like a real arm.
    gun_ = nlerp(head_, gun_, std::exp(-22 * dt));
    int w = int(world.weapon);
    float down = std::fmax(smooth(world.swapPose), (world.covered ? 0.45f : 0.f) * (1 - smooth(world.stand)));
    float rl = world.reloadPose, rc = world.recoil, sway = std::sin(time_ * 1.6f) * 0.0025f;
    Vec3 off = w == 0 ? Vec3{0.13f, -0.165f, -0.46f} : Vec3{0.125f, -0.155f, -0.36f};
    off += Vec3{-0.05f * rl, 0.03f * rl - 0.30f * down + sway, 0.05f * rc + 0.05f * rl};
    Quat q = gun_ * Quat::yaw(0.035f + 0.5f * rl) * Quat::pitch((w == 0 ? 0.26f : 0.10f) * rc - 0.7f * down + 0.35f * rl) * Quat::axis({0, 0, 1}, w == 0 ? 0.5f * rl : -0.4f * rl);
    Mat4 m = Mat4::trs(f.eye + gun_.rot(off), q);
    for (std::string n : {std::string(GUNS[w]), std::string("hand_") + GUNS[w]}) {
        DrawItem it{renderer.mesh(n), m};
        it.viewModel = true;
        f.items.push_back(it);
    }
}

void App::hud(FrameInput& f, float dt) {
    hitMark_ = std::fmax(0.f, hitMark_ - dt * 5);
    killMark_ = std::fmax(0.f, killMark_ - dt * 3);
    Vec3 d = head_.forward(), r = head_.right(), u = head_.up();
    auto& w = world;

    if (card_ > 0) {  // title card on black
        card_ -= dt;
        f.fade = 0;
        Quat q;
        Vec3 c = f.eye + q.forward() * 3.f;
        float a = smooth(std::fmin(card_, 5 - card_) * 1.5f);
        if (card_ > 1.2f) { f.plainScreen = true; f.fx.clear(); w.fade = 0; }
        renderer.text(f.ui, "Chapitre " + std::to_string((mission_ - 1) / 3 + 1) + " : " + CHAPTERS[(mission_ - 1) / 3], c + Vec3{0, 0.46f, 0}, q, 0.07f, {DIM.r, DIM.g, DIM.b, a}, 0);
        renderer.text(f.ui, "MISSION " + std::to_string(mission_), c + Vec3{0, 0.25f, 0}, q, 0.08f, {CREAM.r, CREAM.g, CREAM.b, a}, 0);
        renderer.text(f.ui, w.mission.title, c, q, 0.16f, {GOLD.r, GOLD.g, GOLD.b, a}, 1);
    }
    if (w.cardLeft > 0) { storyCard(f); return; }
    if (card_ <= 1.2f && !w.dead && !w.armed()) Renderer::quad(f.ui, f.eye + d * 2.f, r * 0.008f, u * 0.008f, {1, 0.95f, 0.8f, 0.8f}, 3);
    if (card_ <= 1.2f && !w.dead && w.armed()) {
        // Reticle drawn at the depth of what is aimed at, so that both eyes agree
        auto h = w.raycast(f.eye, d, 0.004f);
        float t = clampf(h.t, 1.2f, 60);
        Color col = h.enemy >= 0 ? Color{1, 0.3f, 0.15f, 1} : Color{1, 0.95f, 0.8f, 0.85f};
        if (w.covered) col.a *= 0.35f;
        if (!w.holstered) {
            Vec3 p = f.eye + d * (t * 0.98f);
            float s = t * 0.0035f, ring = t * (0.016f + 0.012f * w.recoil);
            Renderer::quad(f.ui, p, r * s, u * s, col, 3);
            col.a *= 0.55f;
            int cap = spec(w.weapon).capacity;
            Renderer::quad(f.ui, p, r * ring, u * ring, col, 2, w.reloading ? float(w.ammo[int(w.weapon)]) / cap : 1);
            float mark = std::fmax(hitMark_, killMark_);
            if (mark > 0) for (int i = 0; i < 4; i++) {
                float a = PI / 4 + i * PI / 2;
                Vec3 x = r * std::cos(a) + u * std::sin(a), y = u * std::cos(a) - r * std::sin(a);
                Renderer::quad(f.ui, p + x * (t * 0.028f), x * (t * 0.008f), y * (t * 0.0016f), killMark_ > 0 ? Color{1, 0.2f, 0.1f, mark} : Color{1, 1, 1, mark}, 1);
            }
            // Cartridges left, under the gaze
            Vec3 base = f.eye + d * 1.6f + u * -0.40f;
            for (int i = 0; i < cap; i++) {
                bool full = i < w.ammo[int(w.weapon)];
                Renderer::quad(f.ui, base + r * ((i - (cap - 1) / 2.f) * 0.032f), r * 0.009f, u * 0.020f, full ? Color{0.95f, 0.70f, 0.28f, 0.95f} : Color{0.25f, 0.2f, 0.15f, 0.6f}, 1);
            }
            if (!w.ammo[int(w.weapon)] && !w.reloading) renderer.text(f.ui, "RECHARGE", base + u * 0.05f, head_, 0.042f, RED);
        }
        // Œil de faucon gauge
        Vec3 g = f.eye + d * 1.6f - u * 0.46f;
        Renderer::quad(f.ui, g, r * 0.16f, u * 0.006f, {0.12f, 0.09f, 0.06f, 0.6f}, 1);
        Renderer::quad(f.ui, g - r * (0.16f * (1 - w.focusMeter)), r * (0.16f * w.focusMeter), u * 0.006f, w.focus ? Color{1, 0.9f, 0.5f, 1} : Color{0.85f, 0.5f, 0.15f, 0.9f}, 1);
    }
    // Text panels follow the head lazily: readable, but never glued to the eyes
    float err = std::remainder(head_.heading() - hudYaw_, 2 * PI);
    if (std::fabs(err) > rad(14)) hudYaw_ += (err - (err > 0 ? 1 : -1) * rad(14)) * (1 - std::exp(-6 * dt));
    Quat q = Quat::yaw(hudYaw_);
    Vec3 c = f.eye + q.forward() * 2.6f;
    if (settings.subtitles && w.subtitleLeft > 0) {
        auto lines = wrapText(renderer, w.subtitle, 0.058f, 1.9f);
        Vec3 p = c + Vec3{0, -0.95f, 0};
        panel(f, p + Vec3{0, 0.02f, 0}, q, 2.15f, 0.20f + lines.size() * 0.10f, {0.02f, 0.015f, 0.01f, 0.6f});
        float y = lines.size() * 0.05f;
        renderer.text(f.ui, w.speaker, p + Vec3{0, y + 0.015f, 0}, q, 0.046f, GOLD);
        for (auto& l : lines) { y -= 0.10f; renderer.text(f.ui, l, p + Vec3{0, y + 0.02f, 0}, q, 0.058f, CREAM); }
    }
    if (w.toastLeft > 0 && card_ <= 0) {
        float a = smooth(std::fmin(w.toastLeft, 1.f));
        auto lines = wrapText(renderer, w.toast, 0.055f, 1.8f);
        Vec3 p = c + Vec3{0, 0.86f, 0};
        panel(f, p, q, 2.05f, 0.10f + lines.size() * 0.10f, {0.35f, 0.18f, 0.04f, 0.65f * a});
        float y = (lines.size() - 1) * 0.05f - 0.022f;
        for (auto& l : lines) { renderer.text(f.ui, l, p + Vec3{0, y, 0}, q, 0.055f, {1, 0.95f, 0.85f, a}); y -= 0.10f; }
    } else if (!w.objective.empty() && card_ <= 0 && w.duel == DuelPhase::None) renderer.text(f.ui, w.objective, c + Vec3{0, 0.80f, 0}, q, 0.068f, {CREAM.r, CREAM.g, CREAM.b, 0.85f});
    if (w.choosing) {
        Vec3 p = c + Vec3{0, 0.62f, 0};
        panel(f, p, q, 1.9f, 0.34f, PANEL);
        renderer.text(f.ui, w.choiceSpare, p + Vec3{0, 0.05f, 0}, q, 0.056f, {0.7f, 0.85f, 1, 1});
        renderer.text(f.ui, w.choiceKill, p + Vec3{0, -0.10f, 0}, q, 0.056f, RED);
    }
    if (w.countdown > 0) {
        char b[16]; snprintf(b, sizeof b, "%d:%02d", int(w.countdown) / 60, int(w.countdown) % 60);
        renderer.text(f.ui, b, c + Vec3{0, 0.62f, 0}, q, 0.11f, w.countdown < 15 ? RED : GOLD, 1);
    }
    if (w.usable.active && card_ <= 0 && !w.dead) {
        Vec3 p = w.usable.pos, to = p - f.eye;
        float dist = len(to), s = std::fmax(0.05f, dist * 0.035f);
        bool on = w.gazeOnUsable(head_);
        Quat fq = Quat::yaw(std::atan2(-to.x, -to.z));
        Renderer::quad(f.ui, p, fq.right() * s, {0, s, 0}, on ? Color{1, 1, 0.8f, 1} : GOLD, 2, 1);
        renderer.text(f.ui, w.usable.label, p + Vec3{0, s * 1.5f, 0}, fq, dist * 0.028f, on ? Color{1, 1, 0.9f, 1} : CREAM);
        if (on) renderer.text(f.ui, "Gâchette du haut", p - Vec3{0, s * 1.5f + dist * 0.024f, 0}, fq, dist * 0.022f, GOLD);
        float side = std::remainder(std::atan2(-to.x, -to.z) - head_.heading(), 2 * PI);
        if (std::fabs(side) > rad(38)) renderer.text(f.ui, side > 0 ? "‹" : "›", f.eye + d * 2.f + r * (side > 0 ? -0.85f : 0.85f), head_, 0.16f, GOLD);
    }
    if (w.travelTo >= 0 && w.travelTo != w.nodeId && !w.hostiles() && card_ <= 0) {
        // Points at the next step of the way, not at the final cover
        int next = w.mission.next(w.nodeId, w.travelTo);
        Vec3 p = w.mission.node(next)->pos + Vec3{0, 1.15f + 0.06f * std::sin(time_ * 3), 0}, to = p - f.eye;
        float dist = len(to), s = std::fmax(0.12f, dist * 0.022f);
        Quat fq = Quat::yaw(std::atan2(-to.x, -to.z));
        Renderer::quad(f.ui, p, fq.right() * s, {0, s, 0}, GOLD, 2, 1);
        Renderer::quad(f.ui, p, fq.right() * (s * 0.4f), {0, s * 0.4f, 0}, GOLD, 3);
        renderer.text(f.ui, std::to_string(int(dist + 0.5f)) + " m", p - Vec3{0, s * 2.1f, 0}, fq, s * 0.7f, CREAM);
        float side = std::remainder(std::atan2(-to.x, -to.z) - head_.heading(), 2 * PI);
        if (std::fabs(side) > rad(38)) renderer.text(f.ui, side > 0 ? "‹" : "›", f.eye + d * 2.f + r * (side > 0 ? -0.85f : 0.85f), head_, 0.16f, GOLD);
    }
    if (w.dead) renderer.text(f.ui, "TU ES TOMBÉ", f.eye + d * 2.5f, head_, 0.12f, RED, 1);
}

void App::storyCard(FrameInput& f) {
    Quat q = Quat::yaw(hudYaw_);
    Vec3 c = f.eye + q.forward() * 3.f;
    f.plainScreen = true; f.fx.clear(); f.ui.clear();
    world.fade = 0;
    float a = smooth(std::fmin(world.cardLeft, 1.f));
    renderer.text(f.ui, world.cardTitle, c + Vec3{0, 0.42f, 0}, q, 0.13f, {GOLD.r, GOLD.g, GOLD.b, a}, 1);
    float y = 0.14f;
    for (auto& l : wrapText(renderer, world.cardText, 0.075f, 2.5f)) { renderer.text(f.ui, l, c + Vec3{0, y, 0}, q, 0.075f, {CREAM.r, CREAM.g, CREAM.b, a}); y -= 0.13f; }
}

void App::adaptQuality(float dt) {
    if (screen_ == Screen::Loading) return;
    // Lowers the resolution when frames are late or the phone is hot, and raises it back slowly.
    if (dt <= 0) return;
    float cap = thermal_ >= 4 ? 0.65f : thermal_ == 3 ? 0.8f : thermal_ == 2 ? 0.9f : 1.f;
    if (dt > 1 / 52.f) { slowFrames_++; goodFrames_ = 0; } else { goodFrames_++; slowFrames_ = std::fmax(0.f, slowFrames_ - 0.2f); }
    if (slowFrames_ > 12) { scale_ -= 0.07f; slowFrames_ = 0; }
    if (goodFrames_ > 600) { scale_ += 0.05f; goodFrames_ = 0; }
    scale_ = clampf(scale_, 0.6f, cap);
    renderer.setRenderScale(scale_);
}
