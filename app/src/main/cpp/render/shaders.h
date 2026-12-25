#pragma once
// Common prologue: #version line and defines are added by the renderer.
static const char* SH_COMMON = R"(
precision highp float;
precision highp sampler2DShadow;
layout(std140) uniform Frame {
    mat4 uViewProj; mat4 uShadow; vec4 uEye; vec4 uSunDir; vec4 uSunColor; vec4 uFog; vec4 uSh[9];
    vec4 uLightPos[6]; vec4 uLightColor[6]; vec4 uMisc; // misc: time, exposure, sky yaw, light count
};
)";
static const char* VS_MESH = R"(
layout(location=0) in vec3 aPos; layout(location=1) in vec4 aNormal; layout(location=2) in vec4 aTangent;
layout(location=3) in vec2 aUv; layout(location=4) in vec4 aColor;
#ifdef SKIN
layout(location=5) in uvec4 aJoints; layout(location=6) in vec4 aWeights;
uniform mat4 uBones[16];
#endif
uniform mat4 uModel;
out vec3 vPos; out vec3 vN; out vec4 vT; out vec2 vUv; out vec4 vColor; out vec4 vShadow;
void main() {
    mat4 m = uModel;
#ifdef SKIN
    m = uBones[aJoints.x]*aWeights.x + uBones[aJoints.y]*aWeights.y + uBones[aJoints.z]*aWeights.z + uBones[aJoints.w]*aWeights.w;
    m /= max(m[3][3], 0.001);
#endif
    vec4 p = m * vec4(aPos, 1.0);
#ifdef SHADOW
    gl_Position = uShadow * p;
    vUv = aUv;
#else
    vPos = p.xyz; vN = mat3(m) * aNormal.xyz; vT = vec4(mat3(m) * aTangent.xyz, aTangent.w);
    vUv = aUv; vColor = aColor;
    vShadow = uShadow * vec4(p.xyz + normalize(vN) * 0.03, 1.0);
    vShadow.xyz = vShadow.xyz * 0.5 + 0.5;
    gl_Position = uViewProj * p;
#endif
}
)";
static const char* FS_SHADOW = R"(
in vec2 vUv; uniform sampler2D uAlbedo; uniform float uCutout;
void main() { if (uCutout > 0.0 && texture(uAlbedo, vUv).a < uCutout) discard; }
)";
static const char* FS_MESH = R"(
in vec3 vPos; in vec3 vN; in vec4 vT; in vec2 vUv; in vec4 vColor; in vec4 vShadow;
uniform sampler2D uAlbedo, uNormalMap, uArm, uEnv, uAlbedo2, uNormal2, uArm2, uNoise;
uniform sampler2DShadow uShadowMap;
uniform vec4 uTint;      // rgb, emissive
uniform vec4 uSurface;   // roughness scale, metal scale, cutout, normal strength
out vec4 oColor;
vec2 equirect(vec3 d) { return vec2(atan(d.x, -d.z) / 6.2831853 + 0.5 + uMisc.z, acos(clamp(d.y, -1.0, 1.0)) / 3.1415927); }
vec3 aces(vec3 x) { x *= 0.8; return clamp((x*(2.51*x+0.03))/(x*(2.43*x+0.59)+0.14), 0.0, 1.0); }
vec3 irradiance(vec3 n) {
    vec3 r = uSh[0].rgb + uSh[1].rgb*n.y + uSh[2].rgb*n.z + uSh[3].rgb*n.x + uSh[4].rgb*n.x*n.y + uSh[5].rgb*n.y*n.z
        + uSh[6].rgb*(3.0*n.z*n.z-1.0) + uSh[7].rgb*n.x*n.z + uSh[8].rgb*(n.x*n.x-n.y*n.y);
    return max(r, vec3(0.0));
}
float ggx(float nh, float a) { float d = nh*nh*(a*a-1.0)+1.0; return a*a/(3.14159*d*d); }
vec3 brdf(vec3 n, vec3 v, vec3 l, vec3 diff, vec3 f0, float a) {
    vec3 h = normalize(v + l);
    float nl = clamp(dot(n,l),0.0,1.0), nv = abs(dot(n,v))+1e-3, nh = clamp(dot(n,h),0.0,1.0), vh = clamp(dot(v,h),0.0,1.0);
    float k = a*0.5, g = 0.25 / ((nl*(1.0-k)+k)*(nv*(1.0-k)+k));
    vec3 f = f0 + (1.0-f0)*pow(1.0-vh, 5.0);
    return (diff/3.14159 + f*min(ggx(nh,a)*g, 40.0)) * nl;
}
float shadow() {
    vec3 s = vShadow.xyz;
    if (any(lessThan(s, vec3(0.0))) || any(greaterThan(s, vec3(1.0)))) return 1.0;
    float r = 1.1 / 2048.0, sum = 0.0;
    float a = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) * 6.2831853;
    vec2 u = vec2(cos(a), sin(a)) * r, w = vec2(-u.y, u.x);
    sum += texture(uShadowMap, vec3(s.xy + u*0.5, s.z)); sum += texture(uShadowMap, vec3(s.xy - u, s.z));
    sum += texture(uShadowMap, vec3(s.xy + w*1.5, s.z)); sum += texture(uShadowMap, vec3(s.xy - w*2.0, s.z));
    vec2 e = abs(s.xy - 0.5) * 2.0;
    return mix(sum * 0.25, 1.0, smoothstep(0.9, 1.0, max(e.x, e.y)));
}
void main() {
    vec4 al = texture(uAlbedo, vUv);
#ifdef CUTOUT
    if (al.a < uSurface.z) discard;
#endif
    vec3 nm = texture(uNormalMap, vUv).xyz; vec3 arm = texture(uArm, vUv).rgb;
#ifdef TERRAIN
    // Two grounds mixed by painted weight and noise; a second, rotated sampling hides the tiling.
    vec2 uv2 = mat2(0.80, 0.60, -0.60, 0.80) * vUv * 0.37;
    float big = texture(uNoise, vPos.xz * 0.021).r, mid = texture(uNoise, vPos.xz * 0.13).r;
    al = mix(al, texture(uAlbedo, uv2), smoothstep(0.35, 0.65, mid));
    float w = clamp((vColor.a + (mid - 0.5) * 0.9 - 0.5) * 2.5 + 0.5, 0.0, 1.0);
    al = mix(al, texture(uAlbedo2, vUv * 0.7), w);
    nm = mix(nm, texture(uNormal2, vUv * 0.7).xyz, w); arm = mix(arm, texture(uArm2, vUv * 0.7).rgb, w);
    al.rgb *= 0.75 + 0.5 * big;
#endif
    vec3 albedo = al.rgb * uTint.rgb * vColor.rgb;
    vec3 n = normalize(vN);
    if (!gl_FrontFacing) n = -n;
    vec3 t = normalize(vT.xyz - n * dot(n, vT.xyz) + vec3(1e-5)), b = cross(n, t) * vT.w;
    vec3 tn = nm * 2.0 - 1.0; tn.xy *= uSurface.w;
    n = normalize(t * tn.x + b * tn.y + n * tn.z);
    vec3 toEye = uEye.xyz - vPos; float dist = length(toEye); vec3 v = toEye / dist;
    float rough = clamp(arm.g * uSurface.x, 0.06, 1.0), metal = arm.b * uSurface.y;
#ifndef TERRAIN
    float ao = arm.r * vColor.a;
#else
    float ao = arm.r;
#endif
    vec3 dn = fwidth(n); rough = min(1.0, sqrt(rough*rough + min(dot(dn,dn)*0.35, 0.18)));  // no specular sparkle in motion
    vec3 f0 = mix(vec3(0.04), albedo, metal), diff = albedo * (1.0 - metal);
    float a = rough * rough;
    float sh = shadow();
    vec3 c = brdf(n, v, uSunDir.xyz, diff, f0, a) * uSunColor.rgb * sh;
    c += diff * irradiance(n) * ao;
    vec3 r = reflect(-v, n); float nv = clamp(dot(n, v), 0.0, 1.0);
    vec4 k = rough * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
    float a4 = min(k.x*k.x, exp2(-9.28*nv))*k.x + k.y;
    vec2 ab = vec2(-1.04, 1.04)*a4 + k.zw;
    c += textureLod(uEnv, equirect(r), rough * 5.0).rgb * (f0*ab.x + ab.y) * ao * mix(0.35 + 0.65*sh, 1.0, smoothstep(-0.1, 0.4, r.y));
    for (int i = 0; i < int(uMisc.w); i++) {
        vec3 l = uLightPos[i].xyz - vPos; float d2 = dot(l, l), rad = uLightPos[i].w;
        float att = clamp(1.0 - d2*d2/(rad*rad*rad*rad), 0.0, 1.0); if (att <= 0.0) continue;
        c += brdf(n, v, l / sqrt(d2), diff, f0, a) * uLightColor[i].rgb * att*att / (d2 + 0.05);
    }
    c += albedo * uTint.a;
    float fog = 1.0 - exp(-uFog.w * dist * mix(1.0, 0.35, clamp(vPos.y * 0.06, 0.0, 1.0)));
    vec3 fc = textureLod(uEnv, equirect(normalize(vec3(-v.x, max(-v.y, 0.04), -v.z))), 4.0).rgb;
    c = mix(c, fc * uFog.rgb, fog);
    oColor = vec4(aces(c * uMisc.y), 1.0);
}
)";
static const char* VS_SKY = R"(
out vec3 vDir; uniform mat4 uInvRot;
void main() { vec2 p = vec2(float((gl_VertexID<<1)&2), float(gl_VertexID&2))*2.0-1.0; gl_Position = vec4(p, 0.99999, 1.0); vDir = (uInvRot*vec4(p, 1.0, 0.0)).xyz; }
)";
static const char* FS_SKY = R"(
in vec3 vDir; uniform sampler2D uAlbedo; out vec4 oColor;
void main() {
    vec3 d = normalize(vDir);
    // Already exposed and tone-mapped; the image stops just below the horizon.
    vec2 uv = vec2(atan(d.x, -d.z)/6.2831853 + 0.5 + uMisc.z, acos(clamp(d.y,-1.0,1.0))/3.1415927/0.54);
    oColor = vec4(textureLod(uAlbedo, uv, 0.0).rgb, 1.0);
}
)";
static const char* VS_FX = R"(
layout(location=0) in vec3 aPos; layout(location=1) in vec2 aUv; layout(location=2) in vec4 aColor; layout(location=3) in vec2 aKind;
out vec2 vUv; out vec4 vColor; flat out vec2 vKind; out float vDist;
void main() { gl_Position = uViewProj*vec4(aPos,1.0); vUv = aUv; vColor = aColor; vKind = aKind; vDist = length(aPos-uEye.xyz); }
)";
static const char* FS_FX = R"(
in vec2 vUv; in vec4 vColor; flat in vec2 vKind; in float vDist; uniform sampler2D uNoise; uniform vec4 uAmbient; out vec4 oColor;
void main() { // kinds: 0 smoke, 1 spark/tracer, 2 flame, 3 chip, 4 glow
    int k = int(vKind.x + 0.5); float r = length(vUv), a; vec3 c = vColor.rgb;
    if (k == 0) {
        float n = texture(uNoise, vUv*0.28 + vKind.y).r*0.65 + texture(uNoise, vUv*0.7 + vKind.y*1.7).r*0.35;
        a = smoothstep(1.0, 0.1, r + (n-0.5)*1.1) * vColor.a; c *= uAmbient.rgb * (0.7 + 0.6*n);
        oColor = vec4(c*a, a);
    } else if (k == 2) {
        vec2 p = vUv; float y = p.y*0.5+0.5, t = uMisc.x*1.1 + vKind.y*7.0;
        float n = texture(uNoise, vec2(p.x*0.22 + vKind.y, p.y*0.2 - t*0.55)).r*0.6 + texture(uNoise, vec2(p.x*0.5 - vKind.y, p.y*0.45 - t*0.95)).r*0.4;
        float w = 0.85*(1.0-y*0.75); float f = smoothstep(0.0, 0.55, (1.0-abs(p.x)/max(w,0.05))*0.7 + n*1.15 - 0.45 - y*0.75) * smoothstep(0.0,0.12,y);
        vec3 hot = mix(vec3(0.9,0.13,0.015), vec3(1.0,0.72,0.25), f*f);
        oColor = vec4(hot*f*1.25*vColor.a, f*0.25*vColor.a);
    } else if (k == 3) {
        a = step(max(abs(vUv.x), abs(vUv.y)), 0.8)*vColor.a; oColor = vec4(c*uAmbient.rgb*a, a);
    } else {
        a = (k == 1) ? smoothstep(1.0, 0.0, abs(vUv.y))*smoothstep(1.0,0.6,abs(vUv.x)) : pow(max(1.0-r,0.0), 2.5);
        oColor = vec4(c*a*vColor.a, 0.0);
    }
}
)";
static const char* VS_UI = R"(
layout(location=0) in vec3 aPos; layout(location=1) in vec2 aUv; layout(location=2) in vec4 aColor; layout(location=3) in vec2 aKind;
out vec2 vUv; out vec4 vColor; flat out vec2 vKind;
void main() { gl_Position = uViewProj*vec4(aPos,1.0); vUv = aUv; vColor = aColor; vKind = aKind; }
)";
static const char* FS_UI = R"(
in vec2 vUv; in vec4 vColor; flat in vec2 vKind; uniform sampler2D uAlbedo; out vec4 oColor;
void main() { // kinds: 0 text, 1 rounded panel, 2 ring (y = progress), 3 disc
    int k = int(vKind.x + 0.5); float a = vColor.a; vec3 c = vColor.rgb;
    if (k == 0) {
        float d = texture(uAlbedo, vUv).r, w = fwidth(d)*0.75 + 0.01;
        float body = smoothstep(0.5-w, 0.5+w, d), edge = smoothstep(0.30, 0.46, d);
        oColor = vec4(c*body*a, max(body, edge*0.85)*a); return;
    }
    float r = length(vUv), w = fwidth(r);
    if (k == 1) { vec2 q = abs(vUv); float e = max(q.x, q.y); a *= smoothstep(1.0, 1.0-fwidth(e)*1.5, e); }
    else if (k == 2) {
        float ang = atan(vUv.x, vUv.y)/6.2831853; if (ang < 0.0) ang += 1.0;
        a *= smoothstep(1.0, 1.0-w*1.5, r)*smoothstep(0.78-w*1.5, 0.78, r)*(ang <= vKind.y ? 1.0 : 0.18);
    } else a *= smoothstep(1.0, 1.0-w*2.0, r);
    oColor = vec4(c*a, a);
}
)";
static const char* VS_WARP = R"(
layout(location=0) in vec2 aPos; layout(location=1) in vec3 aU; layout(location=2) in vec3 aV; layout(location=3) in float aFade;
out vec3 vU; out vec3 vV; out float vFade;
void main() { gl_Position = vec4(aPos, 0.0, 1.0); vU = aU; vV = aV; vFade = aFade; }
)";
static const char* FS_WARP = R"(
in vec3 vU; in vec3 vV; in float vFade; uniform sampler2D uAlbedo; out vec4 oColor;
uniform vec4 uScale;   // xy: used part of the eye texture, z: fade to black, w: focus
uniform vec4 uHurt;    // x: red amount, y: angle, z: low health
void main() {
    vec2 s = uScale.xy, m = s - vec2(0.002);
    vec3 c = vec3(texture(uAlbedo, min(vec2(vU.x,vV.x)*s, m)).r, texture(uAlbedo, min(vec2(vU.y,vV.y)*s, m)).g, texture(uAlbedo, min(vec2(vU.z,vV.z)*s, m)).b);
    // Light sharpening: makes up for the resampling of the lens correction
    vec2 t = 1.0/vec2(textureSize(uAlbedo, 0)), q = vec2(vU.y,vV.y)*s; const vec3 L = vec3(0.3,0.59,0.11);
    float a = sqrt(dot(c, L)), b = 0.25*(sqrt(dot(texture(uAlbedo, min(q+vec2(t.x,0.0), m)).rgb, L)) + sqrt(dot(texture(uAlbedo, min(q-vec2(t.x,0.0), m)).rgb, L))
                                       + sqrt(dot(texture(uAlbedo, min(q+vec2(0.0,t.y), m)).rgb, L)) + sqrt(dot(texture(uAlbedo, min(q-vec2(0.0,t.y), m)).rgb, L)));
    float k = clamp((a + 0.55*(a-b))/max(a, 0.03), 0.8, 1.2); c *= k*k;
    vec2 p = vec2(vU.y, vV.y)*2.0-1.0; float r = length(p);
    float g = dot(c, vec3(0.3,0.59,0.11));
    c = mix(c, mix(vec3(g), c, 0.35)*vec3(1.12,1.0,0.8)*(1.15-0.55*r*r), uScale.w);
    c = mix(c, vec3(g), uHurt.z*0.6);
    float side = 0.55 + 0.45*cos(atan(p.x, p.y) - uHurt.y);
    c = mix(c, vec3(0.32,0.01,0.0), clamp(smoothstep(0.35,1.05,r)*(uHurt.x*side + uHurt.z*0.5), 0.0, 0.9));
    c *= (1.0-uScale.z)*clamp(vFade, 0.0, 1.0);
    oColor = vec4(pow(max(c, vec3(0.0)), vec3(1.0/2.2)), 1.0);
}
)";
