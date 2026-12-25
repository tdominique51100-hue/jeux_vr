// Runs the real game off-screen and writes what the phone would display.
// shot <out.ppm> <scenario> [seconds] [width height]
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <cstring>
#include <fstream>
#include <sstream>
#include "../app/src/main/cpp/app/app.h"

static Bytes readFile(const std::string& n) {
    std::ifstream f(std::string(ASSETS) + "/" + n, std::ios::binary);
    std::stringstream s; s << f.rdbuf();
    std::string t = s.str();
    return {t.begin(), t.end()};
}
static Quat lookAt(Vec3 from, Vec3 to) { Vec3 d = norm(to - from); return Quat::yaw(std::atan2(-d.x, -d.z)) * Quat::pitch(std::asin(d.y)); }

int main(int argc, char** argv) {
    std::string out = argc > 1 ? argv[1] : "shot.ppm", what = argc > 2 ? argv[2] : "menu";
    float secs = argc > 3 ? atof(argv[3]) : 1;
    int W = argc > 4 ? atoi(argv[4]) : 1560, H = argc > 5 ? atoi(argv[5]) : 720;
    auto gpd = (PFNEGLGETPLATFORMDISPLAYEXTPROC)eglGetProcAddress("eglGetPlatformDisplayEXT");
    EGLDisplay d = gpd(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, nullptr);
    if (!eglInitialize(d, nullptr, nullptr)) return 2;
    eglBindAPI(EGL_OPENGL_ES_API);
    EGLint ca[] = {EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_NONE}, xa[] = {EGL_CONTEXT_MAJOR_VERSION, 3, EGL_NONE}, pa[] = {EGL_WIDTH, W, EGL_HEIGHT, H, EGL_NONE};
    EGLConfig cfg; EGLint n = 0;
    eglChooseConfig(d, ca, &cfg, 1, &n);
    EGLSurface s = eglCreatePbufferSurface(d, cfg, pa);
    EGLContext c = eglCreateContext(d, cfg, EGL_NO_CONTEXT, xa);
    if (!eglMakeCurrent(d, s, s, c)) { puts("EGL"); return 2; }

    App app;
    app.start(readFile, what == "learn" ? "" : "setup=1\n");
    app.glCreated();
    ScreenInfo si; si.widthPx = W; si.heightPx = H;
    app.glResized(si);
    Quat head;
    auto grab = [&](const std::string& file) {
        std::vector<uint8_t> px(W * H * 4);
        glReadPixels(0, 0, W, H, GL_RGBA, GL_UNSIGNED_BYTE, px.data());
        std::ofstream f(file, std::ios::binary);
        f << "P6\n" << W << " " << H << "\n255\n";
        for (int y = H - 1; y >= 0; y--) for (int x = 0; x < W; x++) f.write((char*)&px[(y * W + x) * 4], 3);
    };
    if (what == "missions") app.open(Screen::Missions);
    if (what == "options") app.open(Screen::Options);
    if (what == "fit") app.open(Screen::Fit);
    if (what == "pause") { app.startMission(1); app.frame(0.01f, head); app.open(Screen::Pause); }
    const float dt = 1 / 60.f;
    if (what.rfind("at:", 0) == 0) {  // at:x,y,z,yaw,pitch – the set of mission 1 from any place
        float a[5] = {}; std::istringstream in(what.substr(3)); std::string v; for (int i = 0; i < 5 && std::getline(in, v, ','); i++) a[i] = atof(v.c_str());
        app.startMission(1); app.frame(0.01f, head);
        FrameInput f; f.items = app.scenery(); f.eye = {a[0], a[1], a[2]}; f.head = Quat::yaw(rad(a[3])) * Quat::pitch(rad(a[4])); f.shadowCentre = f.eye + f.head.forward() * 18;
        app.renderer.draw(f);
    } else if (what.rfind("model:", 0) == 0) {  // model:<name>[,yaw,pitch,distance,height] – turntable view of one asset
        std::istringstream in(what.substr(6));
        std::string name, v; std::getline(in, name, ',');
        float a[4] = {30, -12, 0, 0}; for (int i = 0; i < 4 && std::getline(in, v, ','); i++) a[i] = atof(v.c_str());
        std::string extra; if (size_t plus = name.find('+'); plus != name.npos) { extra = name.substr(plus + 1); name.resize(plus); }
        const Mesh* m = app.renderer.mesh(name);
        if (!m) return 1;
        FrameInput f;
        static std::array<Mat4, BONES> bones = skinMatrices(restPose());
        for (auto& b : bones) b = Mat4::trs({}, Quat::yaw(PI)) * b;  // facing the sun
        f.items.push_back({m, {}, m->skinned ? &bones : nullptr});
        if (!extra.empty()) f.items.push_back({app.renderer.mesh(extra), {}});
        f.head = Quat::yaw(rad(a[0])) * Quat::pitch(rad(a[1]));
        Vec3 c = m->centre + Vec3{0, a[3], 0};
        f.eye = c - f.head.forward() * (a[2] > 0 ? a[2] : m->radius * 1.7f);
        f.shadowCentre = c;
        app.renderer.draw(f);
    } else if (what.rfind("play", 0) == 0) {
        // Bot: same behaviour as the mission test; "play:<objective text>" stops when that objective shows, then waits <secs>.
        app.startMission(1);
        std::string stop = what.size() > 5 ? what.substr(5) : "";
        float left = secs;
        ScreenInfo tiny = si; tiny.widthPx = 64; tiny.heightPx = 32;
        app.glResized(tiny);
        bool reached = false;
        for (int i = 0; i < 60 * 600; i++) {
            World& w = app.world;
            if (app.screen() == Screen::Result) break;
            reached = reached || (!stop.empty() && w.objective.find(stop) != std::string::npos);
            if (reached && (left -= dt) <= 0) break;
            Vec3 eye = w.eye(), look = eye + Vec3{0, 0, -5};
            const Enemy* foe = nullptr; float best = 1e9f;
            for (auto& e : w.enemies) {
                if (!e.alive() || e.kind == "npc" || (!e.hostile() && !w.choosing)) continue;
                Vec3 t = lerp(e.pose.p[J_CHEST], e.pose.p[J_NECK], 0.7f), from = eye; from.y = 1.62f;
                float sc = len(t - from) + (w.raycast(from, norm(t - from), 0).enemy < 0 ? 1000 : 0);
                if (sc < best) { best = sc; foe = &e; }
            }
            bool vis = foe && best < 1000, fire = false, cover = false;
            if (foe) look = lerp(foe->pose.p[J_CHEST], foe->pose.p[J_NECK], 0.7f);
            else for (auto& t : w.targets) if (!t.broken) { look = t.pos + Vec3{0, .12f, 0}; vis = true; break; }
            if (!foe && !vis) for (auto& e : w.enemies) if (e.name == w.speaker && e.alive()) look = e.pose.p[J_NECK];
            if (w.travelTo >= 0 && !foe && w.travelTo != w.nodeId) {
                int go = w.travelTo; auto* h = w.mission.node(w.nodeId);
                if (std::find(h->links.begin(), h->links.end(), go) == h->links.end()) go = h->links[0];
                look = w.mission.node(go)->pos + Vec3{0, 1.2f, 0};
                if (i % 20 == 0) { app.input.rawAxis(1, -1); app.input.rawAxis(1, 0); }
            }
            head = nlerp(head, lookAt(eye, look), 0.25f);
            if (w.duel == DuelPhase::Draw) fire = i % 6 == 0;
            else if (w.duel == DuelPhase::Stare) {}
            else if (w.choosing) cover = i % 60 == 0;
            else if (vis && i % 24 == 0 && w.health > 0.6f) fire = true;
            else if (!vis && !w.covered && w.hostiles() && i % 30 == 0) cover = true;
            if (w.stand > 0 && w.health < 0.45f && !w.covered) cover = true;
            if (fire) { app.input.rawKey(SRC_KEY, 103, true); app.input.rawKey(SRC_KEY, 103, false); }
            if (cover) { app.input.rawKey(SRC_KEY, 102, true); app.input.rawKey(SRC_KEY, 102, false); }
            app.frame(dt, head);
        }
        app.glResized(si);
        app.renderer.setRenderScale(1);
        app.frame(0.001f, head);
        printf("objectif « %s », abri %d, vie %.2f\n", app.world.objective.c_str(), app.world.nodeId, app.world.health);
    } else {
        for (float t = 0; t < secs; t += dt * 6) app.frame(dt * 6, head);
        if (what == "learn") { app.input.rawKey(SRC_KEY, 24, true); app.frame(dt, head); }
        app.frame(0.001f, head);
    }
    grab(out);
    printf("%s : %d triangles, %d appels, %s\n", what.c_str(), app.renderer.triangles(), app.renderer.drawCalls(), app.renderer.lastError().c_str());
    return app.renderer.lastError().empty() ? 0 : 1;
}
