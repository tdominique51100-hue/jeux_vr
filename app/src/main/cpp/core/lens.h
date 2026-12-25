#pragma once
#include <vector>
#include "settings.h"

struct ScreenInfo { float widthM = 0.1568f, heightM = 0.0724f; int widthPx = 3120, heightPx = 1440; };

// Tangents of the field of view of one eye (l and b are negative).
struct EyeFov { float l, r, b, t; };
struct WarpVertex { float x, y, u[3], v[3], fade; };  // clip position, texture coords per colour channel

// Barrel pre-distortion for Cardboard-class lenses: r' = r (1 + k1 r^2 + k2 r^4), r = tan(angle) on the screen.
float distort(float r, float k1, float k2);
float undistort(float r, float k1, float k2);

EyeFov eyeFov(const Settings&, const ScreenInfo&, int eye);
constexpr int WARP_N = 40;
std::vector<WarpVertex> warpMesh(const Settings&, const ScreenInfo&, int eye, const EyeFov&);  // (N+1)^2 grid
