#pragma once
#ifdef __ANDROID__
#include <GLES3/gl31.h>
#else
#include <GLES3/gl32.h>
#endif
#include <map>
#include <string>
#include <vector>
#include "../core/assets.h"
#include "../core/lens.h"
#include "../game/pose.h"

struct Submesh { std::string material; GLuint first, count; };
struct Mesh { GLuint vao = 0, vbo = 0, ibo = 0; bool skinned = false; Vec3 centre; float radius = 0; std::vector<Submesh> subs, lods[2]; };
struct Material {
    std::string albedo, normal, arm;
    float tint[4] = {1, 1, 1, 0}, surface[4] = {1, 1, 0, 1};
    bool twoSided = false, terrain = false;
    std::string second;  // terrain: other material
};
struct DrawItem {
    const Mesh* mesh; Mat4 model; const std::array<Mat4, BONES>* bones = nullptr;
    float emissive = 0; bool viewModel = false;  // viewModel: held by the player, casts no shadow
    float tint[3] = {1, 1, 1};
};
struct QuadVertex { Vec3 p; float u, v; uint8_t c[4]; float kind, param; };
struct Light { Vec3 pos; float radius; Vec3 color; };
struct Color { float r = 1, g = 1, b = 1, a = 1; };

struct Environment {
    GLuint sky = 0, env = 0;
    Vec3 sunDir{0, 1, 0}, sunColor, fogTint{1, 1, 1};
    float sh[9][3] = {}, exposure = 1, fog = 0.01f, yaw = 0;
};

struct FrameInput {
    Quat head; Vec3 eye; float time = 0;
    std::vector<DrawItem> items;
    std::vector<QuadVertex> fx, ui;     // triangles
    std::vector<Light> lights;
    float fade = 0, focus = 0, hurt = 0, hurtAngle = 0, lowHealth = 0;
    Vec3 shadowCentre;
    bool plainScreen = false;           // calibration image: no 3D world
};

struct Glyph { float u0, v0, u1, v1, x0, y0, x1, y1, advance; };

class Renderer {
public:
    bool init(AssetReader r);           // call again after the GL context is lost
    void resize(const ScreenInfo&);
    void setLens(const Settings&);
    void setEnvironment(const std::string& name);
    const Mesh* mesh(const std::string& name);  // loads on first use; nullptr when missing
    void draw(const FrameInput&);
    bool idle = false;                  // test tool: run the game without drawing
    const ScreenInfo& screen() const { return screen_; }
    void setRenderScale(float s) { scale_ = clampf(s, 0.55f, 1); }
    int triangles() const { return triangles_; }
    int drawCalls() const { return calls_; }
    std::string lastError() const { return error_; }

    // Text: returns the width; size is the capital-letter height in metres.
    float textWidth(const std::string& s, float size, int font) const;
    void text(std::vector<QuadVertex>& out, const std::string& s, Vec3 pos, Quat q, float size, Color c, int font = 0, float align = 0.5f) const;
    static void quad(std::vector<QuadVertex>& out, Vec3 centre, Vec3 right, Vec3 up, Color c, float kind, float param = 0);

private:
    struct Program { GLuint id = 0; std::map<std::string, GLint> loc; GLint operator[](const char* n); };
    Program build(const char* vs, const char* fs, const std::string& defines);
    GLuint texture(const std::string& name);
    Material& material(const std::string& name);
    void drawItems(const FrameInput&, const std::vector<int>& order, bool shadow, const Mat4& cull);
    void bind(Program&, const Material&, bool shadow);
    void streamQuads(const std::vector<QuadVertex>& v);
    void makeTargets();

    AssetReader read_;
    ScreenInfo screen_;
    Settings lens_;
    EyeFov fov_[2]{};
    Program mesh_[8], shadow_[4], sky_, fx_, ui_, warp_;
    GLuint ubo_ = 0, quadVao_ = 0, quadVbo_ = 0, emptyVao_ = 0, warpVao_[2]{}, warpVbo_[2]{}, warpIbo_ = 0;
    GLuint eyeTex_[2]{}, eyeFbo_[2]{}, depth_ = 0, msFbo_ = 0, msColor_ = 0, shadowTex_ = 0, shadowFbo_ = 0, noise_ = 0;
    int eyeW_ = 0, eyeH_ = 0;
    bool tileMsaa_ = false;
    float scale_ = 1;
    int triangles_ = 0, calls_ = 0;
    std::map<std::string, GLuint> textures_;
    std::map<std::string, Mesh> meshes_;
    std::map<std::string, Material> materials_;
    std::map<std::string, Environment> envs_;
    Environment* envNow_ = nullptr;
    std::map<uint32_t, Glyph> glyphs_[2];
    std::string error_;
};
