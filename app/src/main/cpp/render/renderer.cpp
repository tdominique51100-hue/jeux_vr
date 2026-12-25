#include <algorithm>
#include "renderer.h"
#include <cstring>
#include <sstream>
#include "shaders.h"
#include <EGL/egl.h>

namespace {
constexpr int SHADOW_SIZE = 2048;
constexpr float NEAR = 0.05f, FAR = 600;
struct FrameUbo {
    float viewProj[16], shadow[16], eye[4], sunDir[4], sunColor[4], fog[4], sh[9][4], lightPos[6][4], lightColor[6][4], misc[4];
};
typedef void (*TexMs)(GLenum, GLenum, GLenum, GLuint, GLint, GLsizei);
typedef void (*StoreMs)(GLenum, GLsizei, GLenum, GLsizei, GLsizei);
TexMs texMs = nullptr;
StoreMs storeMs = nullptr;
enum Unit { U_ALBEDO, U_NORMAL, U_ARM, U_ENV, U_SHADOW, U_ALBEDO2, U_NORMAL2, U_ARM2, U_NOISE };

struct Reader {
    const Bytes& b; size_t at = 0;
    template <class T> T get() { T v{}; if (at + sizeof(T) <= b.size()) memcpy(&v, &b[at], sizeof(T)); at += sizeof(T); return v; }
    bool ok() const { return at <= b.size(); }
};
uint32_t utf8(const std::string& s, size_t& i) {
    unsigned char c = s[i++];
    if (c < 0x80) return c;
    int n = c >= 0xF0 ? 3 : c >= 0xE0 ? 2 : 1;
    uint32_t v = c & (0x3F >> n);
    while (n-- && i < s.size()) v = v << 6 | (s[i++] & 0x3F);
    return v;
}
bool sphereVisible(const Mat4& vp, Vec3 c, float r) {
    const float* m = vp.m;
    for (int i = 0; i < 6; i++) {
        int a = i / 2; float s = i & 1 ? -1.f : 1.f;
        float x = m[3] + s * m[a], y = m[7] + s * m[4 + a], z = m[11] + s * m[8 + a], w = m[15] + s * m[12 + a];
        float l = std::sqrt(x * x + y * y + z * z);
        if (x * c.x + y * c.y + z * c.z + w < -r * l) return false;
    }
    return true;
}
}

GLint Renderer::Program::operator[](const char* n) {
    auto it = loc.find(n);
    if (it == loc.end()) it = loc.emplace(n, glGetUniformLocation(id, n)).first;
    return it->second;
}

Renderer::Program Renderer::build(const char* vs, const char* fs, const std::string& defines) {
    Program p;
    p.id = glCreateProgram();
    const char* src[2] = {vs, fs};
    for (int i = 0; i < 2; i++) {
        GLuint s = glCreateShader(i ? GL_FRAGMENT_SHADER : GL_VERTEX_SHADER);
        std::string head = "#version 300 es\n" + defines;
        const char* parts[] = {head.c_str(), SH_COMMON, src[i]};
        glShaderSource(s, 3, parts, nullptr);
        glCompileShader(s);
        GLint ok;
        glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
        if (!ok) { char log[1500]; glGetShaderInfoLog(s, sizeof log, nullptr, log); error_ = std::string("shader : ") + log; LOGE("%s", error_.c_str()); }
        glAttachShader(p.id, s);
        glDeleteShader(s);
    }
    glLinkProgram(p.id);
    GLint ok;
    glGetProgramiv(p.id, GL_LINK_STATUS, &ok);
    if (!ok) { char log[1500]; glGetProgramInfoLog(p.id, sizeof log, nullptr, log); error_ = std::string("programme : ") + log; LOGE("%s", error_.c_str()); }
    glUseProgram(p.id);
    GLuint block = glGetUniformBlockIndex(p.id, "Frame");
    if (block != GL_INVALID_INDEX) glUniformBlockBinding(p.id, block, 0);
    const char* samplers[] = {"uAlbedo", "uNormalMap", "uArm", "uEnv", "uShadowMap", "uAlbedo2", "uNormal2", "uArm2", "uNoise"};
    for (int i = 0; i < 9; i++) if (p[samplers[i]] >= 0) glUniform1i(p[samplers[i]], i);
    return p;
}

bool Renderer::init(AssetReader r) {
    read_ = std::move(r);
    error_.clear();
    textures_.clear(); meshes_.clear(); materials_.clear(); envs_.clear();
    envNow_ = nullptr;
    msFbo_ = msColor_ = depth_ = 0;
    for (int e = 0; e < 2; e++) eyeTex_[e] = eyeFbo_[e] = warpVao_[e] = warpVbo_[e] = 0;

    for (int i = 0; i < 8; i++) mesh_[i] = i == 5 || i == 6 || i == 7 ? Program{} : build(VS_MESH, FS_MESH, std::string(i & 1 ? "#define SKIN\n" : "") + (i & 2 ? "#define CUTOUT\n" : "") + (i & 4 ? "#define TERRAIN\n" : ""));
    for (int i = 0; i < 2; i++) shadow_[i] = build(VS_MESH, FS_SHADOW, std::string("#define SHADOW\n") + (i ? "#define SKIN\n" : ""));
    sky_ = build(VS_SKY, FS_SKY, ""); fx_ = build(VS_FX, FS_FX, ""); ui_ = build(VS_UI, FS_UI, ""); warp_ = build(VS_WARP, FS_WARP, "");

    glGenBuffers(1, &ubo_);
    glBindBuffer(GL_UNIFORM_BUFFER, ubo_);
    glBufferData(GL_UNIFORM_BUFFER, sizeof(FrameUbo), nullptr, GL_DYNAMIC_DRAW);
    glBindBufferBase(GL_UNIFORM_BUFFER, 0, ubo_);
    glGenVertexArrays(1, &emptyVao_);
    glGenVertexArrays(1, &quadVao_);
    glGenBuffers(1, &quadVbo_);
    glBindVertexArray(quadVao_);
    glBindBuffer(GL_ARRAY_BUFFER, quadVbo_);
    glVertexAttribPointer(0, 3, GL_FLOAT, 0, sizeof(QuadVertex), (void*)0);
    glVertexAttribPointer(1, 2, GL_FLOAT, 0, sizeof(QuadVertex), (void*)12);
    glVertexAttribPointer(2, 4, GL_UNSIGNED_BYTE, 1, sizeof(QuadVertex), (void*)20);
    glVertexAttribPointer(3, 2, GL_FLOAT, 0, sizeof(QuadVertex), (void*)24);
    for (int i = 0; i < 4; i++) glEnableVertexAttribArray(i);

    glGenTextures(1, &shadowTex_);
    glBindTexture(GL_TEXTURE_2D, shadowTex_);
    glTexStorage2D(GL_TEXTURE_2D, 1, GL_DEPTH_COMPONENT24, SHADOW_SIZE, SHADOW_SIZE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_MODE, GL_COMPARE_REF_TO_TEXTURE);
    glGenFramebuffers(1, &shadowFbo_);
    glBindFramebuffer(GL_FRAMEBUFFER, shadowFbo_);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, shadowTex_, 0);
    GLenum none = GL_NONE;
    glDrawBuffers(1, &none);

    {   // tileable fractal noise shared by smoke, flames and the ground
        constexpr int N = 256;
        std::vector<uint8_t> px(N * N);
        Rng rng;
        std::vector<float> lat(64 * 64);
        for (auto& v : lat) v = rng.unit();
        for (int y = 0; y < N; y++)
            for (int x = 0; x < N; x++) {
                float s = 0, a = 0.5f;
                for (int o = 0, cells = 8; o < 4; o++, cells *= 2, a *= 0.5f) {
                    float fx = float(x) / N * cells, fy = float(y) / N * cells;
                    int ix = int(fx), iy = int(fy);
                    auto at = [&](int i, int j) { return lat[((j % cells) * 64 + (i % cells) + o * 977) % 4096]; };
                    float tx = smooth(fx - ix), ty = smooth(fy - iy);
                    s += a * lerpf(lerpf(at(ix, iy), at(ix + 1, iy), tx), lerpf(at(ix, iy + 1), at(ix + 1, iy + 1), tx), ty);
                }
                px[y * N + x] = uint8_t(clampf((s / 0.9375f - 0.5f) * 1.5f + 0.5f, 0, 1) * 255);
            }
        glGenTextures(1, &noise_);
        glBindTexture(GL_TEXTURE_2D, noise_);
        glTexImage2D(GL_TEXTURE_2D, 0, GL_R8, N, N, 0, GL_RED, GL_UNSIGNED_BYTE, px.data());
        glGenerateMipmap(GL_TEXTURE_2D);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
    }

    // name | albedo | normal | arm | r g b emissive | rough metal cutout normal | flags(2 t) | second
    std::istringstream in(textOf(read_("materials.txt")));
    for (std::string line; std::getline(in, line);) {
        if (line.empty() || line[0] == '#') continue;
        std::vector<std::string> f;
        std::istringstream ls(line);
        for (std::string s; std::getline(ls, s, '|');) f.push_back(s);
        f.resize(8);
        Material m;
        m.albedo = f[1]; m.normal = f[2]; m.arm = f[3];
        sscanf(f[4].c_str(), "%f %f %f %f", &m.tint[0], &m.tint[1], &m.tint[2], &m.tint[3]);
        sscanf(f[5].c_str(), "%f %f %f %f", &m.surface[0], &m.surface[1], &m.surface[2], &m.surface[3]);
        m.twoSided = f[6].find('2') != std::string::npos;
        m.terrain = f[6].find('t') != std::string::npos;
        m.second = f[7];
        materials_[f[0]] = m;
    }
    for (int k = 0; k < 2; k++) glyphs_[k].clear();
    std::istringstream gl(textOf(read_("font.txt")));
    int font; uint32_t code; Glyph g;
    while (gl >> font >> code >> g.u0 >> g.v0 >> g.u1 >> g.v1 >> g.x0 >> g.y0 >> g.x1 >> g.y1 >> g.advance) if (font >= 0 && font < 2) glyphs_[font][code] = g;

    const char* ext = (const char*)glGetString(GL_EXTENSIONS);
    tileMsaa_ = ext && strstr(ext, "GL_EXT_multisampled_render_to_texture");
    if (tileMsaa_) {
        texMs = (TexMs)eglGetProcAddress("glFramebufferTexture2DMultisampleEXT");
        storeMs = (StoreMs)eglGetProcAddress("glRenderbufferStorageMultisampleEXT");
        tileMsaa_ = texMs && storeMs;
    }
    return error_.empty();
}

void Renderer::resize(const ScreenInfo& s) {
    screen_ = s;
    makeTargets();
    setLens(lens_);
}

void Renderer::makeTargets() {
    if (msFbo_) { glDeleteFramebuffers(1, &msFbo_); glDeleteRenderbuffers(1, &msColor_); msFbo_ = msColor_ = 0; }
    if (depth_) { glDeleteRenderbuffers(1, &depth_); glDeleteTextures(2, eyeTex_); glDeleteFramebuffers(2, eyeFbo_); }
    // Slightly more pixels than the panel offers per eye, because the distortion magnifies the centre.
    eyeH_ = std::min(1792, int(screen_.heightPx * 1.25f)) & ~7;
    eyeW_ = eyeH_;
    glGenTextures(2, eyeTex_);
    glGenFramebuffers(2, eyeFbo_);
    glGenRenderbuffers(1, &depth_);
    glBindRenderbuffer(GL_RENDERBUFFER, depth_);
    if (tileMsaa_) storeMs(GL_RENDERBUFFER, 4, GL_DEPTH_COMPONENT24, eyeW_, eyeH_);
    else glRenderbufferStorageMultisample(GL_RENDERBUFFER, 4, GL_DEPTH_COMPONENT24, eyeW_, eyeH_);
    for (int e = 0; e < 2; e++) {
        glBindTexture(GL_TEXTURE_2D, eyeTex_[e]);
        glTexStorage2D(GL_TEXTURE_2D, 1, GL_SRGB8_ALPHA8, eyeW_, eyeH_);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        glBindFramebuffer(GL_FRAMEBUFFER, eyeFbo_[e]);
        if (tileMsaa_) {
            texMs(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, eyeTex_[e], 0, 4);
            glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, depth_);
        } else glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, eyeTex_[e], 0);
    }
    if (!tileMsaa_) {
        glGenRenderbuffers(1, &msColor_);
        glBindRenderbuffer(GL_RENDERBUFFER, msColor_);
        glRenderbufferStorageMultisample(GL_RENDERBUFFER, 4, GL_SRGB8_ALPHA8, eyeW_, eyeH_);
        glGenFramebuffers(1, &msFbo_);
        glBindFramebuffer(GL_FRAMEBUFFER, msFbo_);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, msColor_);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, depth_);
    }
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) { error_ = "image des yeux incomplète"; LOGE("%s", error_.c_str()); }
}

void Renderer::setLens(const Settings& s) {
    lens_ = s;
    if (!warpVao_[0]) {
        glGenVertexArrays(2, warpVao_); glGenBuffers(2, warpVbo_); glGenBuffers(1, &warpIbo_);
        std::vector<uint16_t> idx;
        for (int j = 0; j < WARP_N; j++) for (int i = 0; i < WARP_N; i++) {
            uint16_t a = uint16_t(j * (WARP_N + 1) + i), b = a + 1, c = a + WARP_N + 1, d = c + 1;
            for (uint16_t k : {a, b, c, b, d, c}) idx.push_back(k);
        }
        glBindVertexArray(0);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, warpIbo_);
        glBufferData(GL_ELEMENT_ARRAY_BUFFER, idx.size() * 2, idx.data(), GL_STATIC_DRAW);
    }
    for (int e = 0; e < 2; e++) {
        fov_[e] = eyeFov(s, screen_, e);
        auto v = warpMesh(s, screen_, e, fov_[e]);
        glBindVertexArray(warpVao_[e]);
        glBindBuffer(GL_ARRAY_BUFFER, warpVbo_[e]);
        glBufferData(GL_ARRAY_BUFFER, v.size() * sizeof(WarpVertex), v.data(), GL_STATIC_DRAW);
        const int n[] = {2, 3, 3, 1}, off[] = {0, 8, 20, 32};
        for (int i = 0; i < 4; i++) { glVertexAttribPointer(i, n[i], GL_FLOAT, 0, sizeof(WarpVertex), (void*)(size_t)off[i]); glEnableVertexAttribArray(i); }
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, warpIbo_);
    }
    glBindVertexArray(0);
}

// Texture container: "TEX1", u32 GL internal format, u32 GL format (0 = compressed), u32 GL type, u32 w, h, mips, then per mip u32 size + data.
GLuint Renderer::texture(const std::string& name) {
    auto it = textures_.find(name);
    if (it != textures_.end()) return it->second;
    GLuint t;
    glGenTextures(1, &t);
    glActiveTexture(GL_TEXTURE0 + 15);
    glBindTexture(GL_TEXTURE_2D, t);
    Bytes b;
    if (name[0] != '*') b = read_("textures/" + name + ".tex");
    if (b.size() > 28 && !memcmp(b.data(), "TEX1", 4)) {
        Reader r{b, 4};
        GLenum internal = r.get<uint32_t>(), fmt = r.get<uint32_t>(), type = r.get<uint32_t>();
        int w = r.get<uint32_t>(), h = r.get<uint32_t>(), mips = r.get<uint32_t>();
        glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
        for (int m = 0; m < mips; m++) {
            uint32_t n = r.get<uint32_t>();
            if (r.at + n > b.size()) { error_ = "texture tronquée : " + name; LOGE("%s", error_.c_str()); break; }
            int mw = std::max(1, w >> m), mh = std::max(1, h >> m);
            if (fmt) glTexImage2D(GL_TEXTURE_2D, m, internal, mw, mh, 0, fmt, type, &b[r.at]);
            else glCompressedTexImage2D(GL_TEXTURE_2D, m, internal, mw, mh, 0, n, &b[r.at]);
            r.at += n;
        }
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAX_LEVEL, mips - 1);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, mips > 1 ? GL_LINEAR_MIPMAP_LINEAR : GL_LINEAR);
        glTexParameterf(GL_TEXTURE_2D, 0x84FE /* max anisotropy */, 4);
    } else {
        if (name[0] != '*') LOGE("texture absente : %s", name.c_str());
        uint8_t px[4] = {255, 255, 255, 255};
        if (name.find("nor") != std::string::npos) px[0] = px[1] = 128;
        if (name.find("arm") != std::string::npos) { px[1] = 200; px[2] = 0; }
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, 1, 1, 0, GL_RGBA, GL_UNSIGNED_BYTE, px);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    }
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    GLenum e = glGetError();
    if (e) LOGE("texture %s : erreur GL 0x%x", name.c_str(), e);
    return textures_[name] = t;
}

Material& Renderer::material(const std::string& n) {
    auto it = materials_.find(n);
    if (it == materials_.end()) {
        LOGE("matériau absent : %s", n.c_str());
        Material m; m.albedo = "*white"; m.normal = "*nor"; m.arm = "*arm"; m.tint[0] = 1; m.tint[1] = 0; m.tint[2] = 1;
        it = materials_.emplace(n, m).first;
    }
    return it->second;
}

// Mesh container: "MSH2", u32 skinned, vertices, indices, submeshes, lighter indices; 6 floats bounds; submeshes {char[32], first, count};
// 2 lighter lists {first, count} per submesh; vertex columns (position / 16384, texture / 4096, then bytes); indices. Columns hold differences.
const Mesh* Renderer::mesh(const std::string& name) {
    auto it = meshes_.find(name);
    if (it != meshes_.end()) return it->second.vao ? &it->second : nullptr;
    Mesh& m = meshes_[name];
    Bytes b = read_("models/" + name + ".msh");
    if (b.size() < 48 || memcmp(b.data(), "MSH2", 4)) { LOGE("modèle absent : %s", name.c_str()); return nullptr; }
    Reader r{b, 4};
    m.skinned = r.get<uint32_t>();
    size_t nv = r.get<uint32_t>(), ni = r.get<uint32_t>(), ns = r.get<uint32_t>(), nx = r.get<uint32_t>();
    Vec3 lo = r.get<Vec3>(), hi = r.get<Vec3>();
    m.centre = (lo + hi) * 0.5f; m.radius = len(hi - lo) * 0.5f;
    size_t stride = m.skinned ? 40 : 32;
    if (b.size() != 48 + ns * 56 + nv * stride + (ni + nx) * 4) { LOGE("modèle tronqué : %s", name.c_str()); return nullptr; }
    for (size_t i = 0; i < ns; i++) {
        char n[33] = {};
        for (int k = 0; k < 32; k++) n[k] = r.get<char>();
        Submesh s; s.material = n; s.first = r.get<uint32_t>(); s.count = r.get<uint32_t>();
        m.subs.push_back(s);
    }
    for (auto& lod : m.lods) for (size_t i = 0; i < ns; i++) { Submesh s = m.subs[i]; s.first = r.get<uint32_t>(); s.count = r.get<uint32_t>(); lod.push_back(s); }
    const uint8_t* in = b.data() + r.at;
    auto whole = [&](size_t n, auto put) {
        int32_t v = 0;
        for (size_t i = 0; i < n; i++) { uint32_t z = in[i] | in[n + i] << 8 | in[2 * n + i] << 16 | uint32_t(in[3 * n + i]) << 24; v += int32_t(z >> 1) ^ -int32_t(z & 1); put(i, v); }
        in += n * 4;
    };
    std::vector<uint8_t> vertices(nv * stride);
    for (int c = 0; c < 5; c++) whole(nv, [&](size_t i, int32_t v) { float f = v / (c < 3 ? 16384.f : 4096.f); memcpy(&vertices[i * stride + (c < 3 ? c * 4 : 8 + c * 4)], &f, 4); });
    for (size_t c = 12; c < stride; c++) {
        if (c == 20) c = 28;
        uint8_t v = 0;
        for (size_t i = 0; i < nv; i++) vertices[i * stride + c] = v += *in++;
    }
    std::vector<uint32_t> indices(ni + nx);
    whole(ni, [&](size_t i, int32_t v) { indices[i] = v; });
    whole(nx, [&](size_t i, int32_t v) { indices[ni + i] = v; });
    for (uint32_t i : indices) if (i >= nv) { LOGE("modèle abîmé : %s", name.c_str()); m.subs.clear(); return nullptr; }
    glGenVertexArrays(1, &m.vao); glGenBuffers(1, &m.vbo); glGenBuffers(1, &m.ibo);
    glBindVertexArray(m.vao);
    glBindBuffer(GL_ARRAY_BUFFER, m.vbo);
    glBufferData(GL_ARRAY_BUFFER, vertices.size(), vertices.data(), GL_STATIC_DRAW);
    glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, m.ibo);
    glBufferData(GL_ELEMENT_ARRAY_BUFFER, indices.size() * 4, indices.data(), GL_STATIC_DRAW);
    glVertexAttribPointer(0, 3, GL_FLOAT, 0, stride, (void*)0);
    glVertexAttribPointer(1, 4, GL_BYTE, 1, stride, (void*)12);
    glVertexAttribPointer(2, 4, GL_BYTE, 1, stride, (void*)16);
    glVertexAttribPointer(3, 2, GL_FLOAT, 0, stride, (void*)20);
    glVertexAttribPointer(4, 4, GL_UNSIGNED_BYTE, 1, stride, (void*)28);
    for (int i = 0; i < 5; i++) glEnableVertexAttribArray(i);
    if (m.skinned) {
        glVertexAttribIPointer(5, 4, GL_UNSIGNED_BYTE, stride, (void*)32);
        glVertexAttribPointer(6, 4, GL_UNSIGNED_BYTE, 1, stride, (void*)36);
        glEnableVertexAttribArray(5); glEnableVertexAttribArray(6);
    }
    glBindVertexArray(0);
    // Upload its textures now rather than during a fight.
    for (auto& s : m.subs) { auto& mt = material(s.material); texture(mt.albedo); texture(mt.normal); texture(mt.arm); }
    return &m;
}

void Renderer::setEnvironment(const std::string& name) {
    auto it = envs_.find(name);
    if (it == envs_.end()) {
        Environment e;
        std::istringstream in(textOf(read_("env/" + name + ".txt")));
        for (std::string k; in >> k;) {
            if (k == "sun") in >> e.sunDir.x >> e.sunDir.y >> e.sunDir.z;
            else if (k == "suncolor") in >> e.sunColor.x >> e.sunColor.y >> e.sunColor.z;
            else if (k == "fog") in >> e.fogTint.x >> e.fogTint.y >> e.fogTint.z >> e.fog;
            else if (k == "exposure") in >> e.exposure;
            else if (k == "yaw") in >> e.yaw;
            else if (k == "sh") for (auto& c : e.sh) in >> c[0] >> c[1] >> c[2];
        }
        e.sunDir = norm(e.sunDir, {0, 1, 0});
        e.sky = texture("sky_" + name);
        e.env = texture("env_" + name);
        for (GLuint t : {e.sky, e.env}) { glBindTexture(GL_TEXTURE_2D, t); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE); }
        it = envs_.emplace(name, e).first;
    }
    envNow_ = &it->second;
}

void Renderer::bind(Program& p, const Material& m, bool shadow) {
    auto tex = [&](int unit, const std::string& n) { GLuint t = texture(n); glActiveTexture(GL_TEXTURE0 + unit); glBindTexture(GL_TEXTURE_2D, t); };
    tex(U_ALBEDO, m.albedo);
    if (shadow) { glUniform1f(p["uCutout"], m.surface[2]); return; }
    tex(U_NORMAL, m.normal); tex(U_ARM, m.arm);
    if (m.terrain) { auto& s = material(m.second); tex(U_ALBEDO2, s.albedo); tex(U_NORMAL2, s.normal); tex(U_ARM2, s.arm); }
    glUniform4fv(p["uSurface"], 1, m.surface);
}

void Renderer::drawItems(const FrameInput& in, const std::vector<int>& order, bool shadow, const Mat4& cull) {
    GLuint current = 0;
    for (int index : order) {
        const DrawItem& it = in.items[index];
        if (!it.mesh || (shadow && it.viewModel)) continue;
        if (!it.viewModel) {
            Vec3 c = it.bones ? it.model.point({0, 1, 0}) : it.model.point(it.mesh->centre);
            float s = len({it.model.m[0], it.model.m[1], it.model.m[2]});
            if (!sphereVisible(cull, c, it.bones ? 1.6f : it.mesh->radius * s)) continue;
        }
        // Level of detail: by distance to the surface; shadows are content with the lighter one.
        const std::vector<Submesh>* subs = &it.mesh->subs;
        if (!it.viewModel && !it.mesh->lods[1].empty()) {
            float d = len(it.model.point(it.bones ? Vec3{0, 1, 0} : it.mesh->centre) - in.eye) - (it.bones ? 0 : it.mesh->radius);
            float near = it.bones ? 7 : it.mesh->radius > 3 ? 14 : 9, far = it.bones ? 26 : it.mesh->radius > 3 ? 45 : 28;
            if (d > far) subs = &it.mesh->lods[1]; else if (d > near || shadow) subs = &it.mesh->lods[0];
        }
        glBindVertexArray(it.mesh->vao);
        for (auto& sub : *subs) {
            if (!sub.count) continue;
            Material& m = material(sub.material);
            if (shadow && m.terrain) continue;
            Program& p = shadow ? shadow_[it.mesh->skinned] : mesh_[m.terrain ? 4 : (it.mesh->skinned ? 1 : 0) | (m.surface[2] > 0 ? 2 : 0)];
            if (current != p.id) { glUseProgram(p.id); current = p.id; }
            bind(p, m, shadow);
            if (it.mesh->skinned) glUniformMatrix4fv(p["uBones"], BONES, 0, (*it.bones)[0].m);
            else glUniformMatrix4fv(p["uModel"], 1, 0, it.model.m);
            if (!shadow) glUniform4f(p["uTint"], m.tint[0] * it.tint[0], m.tint[1] * it.tint[1], m.tint[2] * it.tint[2], m.tint[3] + it.emissive);
            if (m.twoSided) glDisable(GL_CULL_FACE); else glEnable(GL_CULL_FACE);
            glDrawElements(GL_TRIANGLES, sub.count, GL_UNSIGNED_INT, (void*)(size_t(sub.first) * 4));
            triangles_ += sub.count / 3;
            calls_++;
        }
    }
}

void Renderer::streamQuads(const std::vector<QuadVertex>& v) {
    glBindVertexArray(quadVao_);
    glBindBuffer(GL_ARRAY_BUFFER, quadVbo_);
    glBufferData(GL_ARRAY_BUFFER, v.size() * sizeof(QuadVertex), v.data(), GL_STREAM_DRAW);
}

void Renderer::draw(const FrameInput& in) {
    triangles_ = calls_ = 0;
    if (idle) return;
    static Environment blank;
    const Environment& env = envNow_ ? *envNow_ : blank;
    FrameUbo u{};
    // Shadow box: follows the player in whole texels so that edges do not shimmer.
    constexpr float R = 34;
    Vec3 z = env.sunDir, x = norm(cross({0, 1, 0}, z), {1, 0, 0}), y = cross(z, x);
    float texel = 2 * R / SHADOW_SIZE;
    auto snap = [&](float v) { return std::floor(v / texel) * texel; };
    Vec3 c = x * snap(dot(in.shadowCentre, x)) + y * snap(dot(in.shadowCentre, y)) + z * dot(in.shadowCentre, z);
    Mat4 shadow = Mat4::ortho(-R, R, -R, R, -80, 80) * Mat4::basis(x, y, z, c).rigidInverse();
    memcpy(u.shadow, shadow.m, 64);
    float time[4] = {std::fmod(in.time, 1000.f), env.exposure, env.yaw, float(std::min<size_t>(6, in.lights.size()))};
    memcpy(u.misc, time, 16);
    Vec3 v3[4] = {env.sunDir, env.sunColor, env.fogTint, {}};
    memcpy(u.sunDir, &v3[0], 12); memcpy(u.sunColor, &v3[1], 12); memcpy(u.fog, &v3[2], 12);
    u.fog[3] = env.fog;
    for (int i = 0; i < 9; i++) memcpy(u.sh[i], env.sh[i], 12);
    for (size_t i = 0; i < in.lights.size() && i < 6; i++) {
        memcpy(u.lightPos[i], &in.lights[i].pos, 12); u.lightPos[i][3] = in.lights[i].radius;
        memcpy(u.lightColor[i], &in.lights[i].color, 12);
    }
    glBindBuffer(GL_UNIFORM_BUFFER, ubo_);
    glBufferData(GL_UNIFORM_BUFFER, sizeof u, &u, GL_DYNAMIC_DRAW);
    glEnable(GL_DEPTH_TEST);
    glDepthMask(GL_TRUE); glDepthFunc(GL_LEQUAL); glDisable(GL_BLEND); glFrontFace(GL_CCW); glCullFace(GL_BACK);

    // Nearest first: hidden surfaces are then rejected before shading.
    std::vector<int> order(in.items.size());
    std::vector<float> dist(order.size());
    for (size_t i = 0; i < order.size(); i++) {
        auto& it = in.items[i]; order[i] = int(i);
        dist[i] = !it.mesh ? 1e9f : it.viewModel ? -100 : len(it.model.point(it.bones ? Vec3{0, 1, 0} : it.mesh->centre) - in.eye) - it.mesh->radius * (it.mesh->radius > 40 ? -1 : 1);
    }
    std::sort(order.begin(), order.end(), [&](int a, int b) { return dist[a] < dist[b]; });

    if (!in.plainScreen) {
        glBindFramebuffer(GL_FRAMEBUFFER, shadowFbo_);
        glViewport(0, 0, SHADOW_SIZE, SHADOW_SIZE);
        glClear(GL_DEPTH_BUFFER_BIT);
        glEnable(GL_POLYGON_OFFSET_FILL);
        glPolygonOffset(2.0f, 3.0f);
        drawItems(in, order, true, shadow);
        glDisable(GL_POLYGON_OFFSET_FILL);
    }
    int w = int(eyeW_ * scale_), h = int(eyeH_ * scale_);
    size_t nfx = in.fx.size(), nui = in.ui.size();
    if (nfx + nui) { std::vector<QuadVertex> all(in.fx); all.insert(all.end(), in.ui.begin(), in.ui.end()); streamQuads(all); }

    for (int e = 0; e < 2; e++) {
        Vec3 pos = in.eye + in.head.right() * ((e ? 0.5f : -0.5f) * lens_.ipdMm * 0.001f);
        const EyeFov& f = fov_[e];
        Mat4 proj = Mat4::frustum(f.l, f.r, f.b, f.t, NEAR, FAR), view = Mat4::trs(pos, in.head).rigidInverse(), vp = proj * view;
        memcpy(u.viewProj, vp.m, 64);
        memcpy(u.eye, &pos, 12);
        glBindBuffer(GL_UNIFORM_BUFFER, ubo_);
        glBufferData(GL_UNIFORM_BUFFER, sizeof u, &u, GL_DYNAMIC_DRAW);
        glBindFramebuffer(GL_FRAMEBUFFER, tileMsaa_ ? eyeFbo_[e] : msFbo_);
        glViewport(0, 0, w, h);
        glDepthMask(GL_TRUE);
        glClearColor(0.004f, 0.004f, 0.005f, 1);
        glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
        if (!in.plainScreen) {
            glActiveTexture(GL_TEXTURE0 + U_ENV); glBindTexture(GL_TEXTURE_2D, env.env);
            glActiveTexture(GL_TEXTURE0 + U_SHADOW); glBindTexture(GL_TEXTURE_2D, shadowTex_);
            glActiveTexture(GL_TEXTURE0 + U_NOISE); glBindTexture(GL_TEXTURE_2D, noise_);
            drawItems(in, order, false, vp);
            // Sky last: only where nothing was drawn
            glUseProgram(sky_.id);
            glDepthMask(GL_FALSE); glDisable(GL_CULL_FACE);
            Vec3 rx = in.head.right(), ry = in.head.up(), rz = in.head.forward();
            float cx = (f.l + f.r) / 2, sx = (f.r - f.l) / 2, cy = (f.b + f.t) / 2, sy = (f.t - f.b) / 2;
            Mat4 dir = Mat4::basis(rx * sx, ry * sy, rz + rx * cx + ry * cy, {});
            glUniformMatrix4fv(sky_["uInvRot"], 1, 0, dir.m);
            glActiveTexture(GL_TEXTURE0 + U_ALBEDO); glBindTexture(GL_TEXTURE_2D, env.sky);
            glBindVertexArray(emptyVao_);
            glDrawArrays(GL_TRIANGLES, 0, 3);
        }
        glDisable(GL_CULL_FACE); glDepthMask(GL_FALSE); glEnable(GL_BLEND); glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
        if (nfx) {
            glUseProgram(fx_.id);
            float k = env.exposure * 0.8f;
            glUniform4f(fx_["uAmbient"], (env.sh[0][0] + env.sunColor.x * .08f) * k, (env.sh[0][1] + env.sunColor.y * .08f) * k, (env.sh[0][2] + env.sunColor.z * .08f) * k, 1);
            glActiveTexture(GL_TEXTURE0 + U_NOISE); glBindTexture(GL_TEXTURE_2D, noise_);
            glBindVertexArray(quadVao_);
            glDrawArrays(GL_TRIANGLES, 0, GLsizei(nfx));
        }
        if (nui) {
            glDisable(GL_DEPTH_TEST);
            glUseProgram(ui_.id);
            GLuint font = texture("font");
            glActiveTexture(GL_TEXTURE0 + U_ALBEDO); glBindTexture(GL_TEXTURE_2D, font);
            glBindVertexArray(quadVao_);
            glDrawArrays(GL_TRIANGLES, GLint(nfx), GLsizei(nui));
            glEnable(GL_DEPTH_TEST);
        }
        glDisable(GL_BLEND);
        GLenum drop[] = {GL_DEPTH_ATTACHMENT};
        glInvalidateFramebuffer(GL_FRAMEBUFFER, 1, drop);
        if (!tileMsaa_) {
            glBindFramebuffer(GL_READ_FRAMEBUFFER, msFbo_);
            glBindFramebuffer(GL_DRAW_FRAMEBUFFER, eyeFbo_[e]);
            glBlitFramebuffer(0, 0, w, h, 0, 0, w, h, GL_COLOR_BUFFER_BIT, GL_NEAREST);
        }
    }
    // Lens correction to the screen
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glViewport(0, 0, screen_.widthPx, screen_.heightPx);
    glDisable(GL_DEPTH_TEST);
    glClearColor(0, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    glUseProgram(warp_.id);
    glUniform4f(warp_["uScale"], float(w) / eyeW_, float(h) / eyeH_, in.fade, in.focus);
    glUniform4f(warp_["uHurt"], in.hurt, in.hurtAngle, in.lowHealth, 0);
    for (int e = 0; e < 2; e++) {
        glActiveTexture(GL_TEXTURE0 + U_ALBEDO); glBindTexture(GL_TEXTURE_2D, eyeTex_[e]);
        glBindVertexArray(warpVao_[e]);
        glDrawElements(GL_TRIANGLES, WARP_N * WARP_N * 6, GL_UNSIGNED_SHORT, nullptr);
    }
    glBindVertexArray(0);
    if (GLenum err = glGetError()) { error_ = "erreur GL " + std::to_string(err); LOGE("%s", error_.c_str()); }
}

float Renderer::textWidth(const std::string& s, float size, int font) const {
    float w = 0;
    for (size_t i = 0; i < s.size();) { auto it = glyphs_[font].find(utf8(s, i)); if (it != glyphs_[font].end()) w += it->second.advance * size; }
    return w;
}
void Renderer::text(std::vector<QuadVertex>& out, const std::string& s, Vec3 pos, Quat q, float size, Color c, int font, float align) const {
    float x = -textWidth(s, size, font) * align;
    Vec3 r = q.right(), up = q.up();
    auto byte = [](float v) { return uint8_t(clampf(v, 0, 1) * 255 + 0.5f); };
    for (size_t i = 0; i < s.size();) {
        auto it = glyphs_[font].find(utf8(s, i));
        if (it == glyphs_[font].end()) continue;
        const Glyph& g = it->second;
        QuadVertex v[4];
        for (int k = 0; k < 4; k++) {
            bool rt = k & 1, top = k & 2;
            v[k] = {pos + r * (x + (rt ? g.x1 : g.x0) * size) + up * ((top ? g.y1 : g.y0) * size), rt ? g.u1 : g.u0, top ? g.v0 : g.v1, {byte(c.r), byte(c.g), byte(c.b), byte(c.a)}, 0, 0};
        }
        for (int k : {0, 1, 2, 1, 3, 2}) out.push_back(v[k]);
        x += g.advance * size;
    }
}
void Renderer::quad(std::vector<QuadVertex>& out, Vec3 o, Vec3 r, Vec3 up, Color c, float kind, float param) {
    auto byte = [](float v) { return uint8_t(clampf(v, 0, 1) * 255 + 0.5f); };
    for (int k : {0, 1, 2, 1, 3, 2}) {
        float x = k & 1 ? 1.f : -1.f, y = k & 2 ? 1.f : -1.f;
        out.push_back({o + r * x + up * y, x, y, {byte(c.r), byte(c.g), byte(c.b), byte(c.a)}, kind, param});
    }
}
