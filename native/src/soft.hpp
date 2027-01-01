// Carrosserie souple : treillis de nœuds et de poutres élastoplastiques, suspension, pneus, contacts.
// Repère Godot : y vers le haut, avant de la voiture vers -x, côté gauche vers +z. Unités SI.
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <vector>
#include <unordered_map>

namespace soft {
typedef double R;
struct V {
	R x = 0, y = 0, z = 0;
	V() {}
	V(R a, R b, R c) : x(a), y(b), z(c) {}
	V operator+(const V &o) const { return V(x + o.x, y + o.y, z + o.z); }
	V operator-(const V &o) const { return V(x - o.x, y - o.y, z - o.z); }
	V operator*(R k) const { return V(x * k, y * k, z * k); }
	V operator-() const { return V(-x, -y, -z); }
	void operator+=(const V &o) { x += o.x; y += o.y; z += o.z; }
	void operator-=(const V &o) { x -= o.x; y -= o.y; z -= o.z; }
	R dot(const V &o) const { return x * o.x + y * o.y + z * o.z; }
	V cross(const V &o) const { return V(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x); }
	R len2() const { return dot(*this); }
	R len() const { return std::sqrt(len2()); }
	V unit() const { R l = len(); return l > 1e-12 ? *this * (1.0 / l) : V(0, 1, 0); }
	R &operator[](int i) { return i == 0 ? x : (i == 1 ? y : z); }
	R operator[](int i) const { return i == 0 ? x : (i == 1 ? y : z); }
};
// Matrice par colonnes.
struct M {
	V c[3];
	M() { c[0] = V(1, 0, 0); c[1] = V(0, 1, 0); c[2] = V(0, 0, 1); }
	V operator*(const V &v) const { return c[0] * v.x + c[1] * v.y + c[2] * v.z; }
	V t(const V &v) const { return V(c[0].dot(v), c[1].dot(v), c[2].dot(v)); }
	M operator*(const M &o) const { M r; for (int i = 0; i < 3; i++) r.c[i] = *this * o.c[i]; return r; }
};
inline R clamp(R v, R a, R b) { return v < a ? a : (v > b ? b : v); }
inline M rot(const V &w) {
	R a = w.len();
	M m;
	if (a < 1e-12) return m;
	V u = w * (1.0 / a);
	R s = std::sin(a), c = std::cos(a);
	for (int i = 0; i < 3; i++) { V e; e[i] = 1; m.c[i] = e * c + u.cross(e) * s + u * (u.dot(e) * (1 - c)); }
	return m;
}
inline bool inverse(const M &a, M &o) {
	V r0 = a.c[1].cross(a.c[2]), r1 = a.c[2].cross(a.c[0]), r2 = a.c[0].cross(a.c[1]);
	R d = a.c[0].dot(r0);
	if (std::fabs(d) < 1e-12) return false;
	d = 1 / d;
	o.c[0] = V(r0.x, r1.x, r2.x) * d; o.c[1] = V(r0.y, r1.y, r2.y) * d; o.c[2] = V(r0.z, r1.z, r2.z) * d;
	return true;
}

struct Node { V p, v, f, q; R m = 0, im = 0, w = 0, strain = 0; };   // q : place au repos ; w : poids dans le repère de l'habitacle
struct Beam { int a, b; R len0, len, k, d, fy; };
struct Bind { int n[8]; R w[8]; };                                    // point lié aux huit nœuds de sa maille
struct Point { Bind b; V p, v, f; };
struct Box { M r; V c, h, v; R mu; bool on; };
// Relief : grille de hauteurs lissée par une B-spline quadratique, donc de pente continue.
// Par-dessus, les tabliers de pont : bandes en pente entre deux points, rangées par carrés de 40 m.
struct Deck { R ax, az, ay, bx, bz, by, hw, cw; int kind; };
struct Land {
	std::vector<Deck> deck;
	std::unordered_map<long long, std::vector<int>> cell;
	static long long key(R x, R z) { return ((long long)std::floor(x / 40) << 32) ^ ((long long)std::floor(z / 40) & 0xffffffffLL); }
	void bridge(const float *d, size_t n);
	int nx = 0, nz = 0; R x0 = 0, z0 = 0, step = 1;
	std::vector<float> h;
	bool on() const { return nx > 3; }
	R at(R x, R z, V *n = nullptr, R ref = -1e9) const;              // ref : altitude de celui qui demande ; un tablier plus haut que lui ne le porte pas
};
R bumps(R x, R z);                                                     // aspérités d'une chaussée ordinaire, en mètres
struct Hit { V p, n; R j = 0; int kind = 0; };

struct Wheel {
	Bind mount, inner;
	V rest, p, v, axle, up, inner_dir;
	R radius, width, m, k, c, travel, kt, mu, bar;
	R w = 0, torque = 0, brake = 0, steer = 0, inertia = 1.3, spin = 0;
	bool lock = false, front = false, off = false, contact = false;
	V bend;                                                            // déformation durable du train, repère voiture
	R fz = 0, slip = 0, alpha = 0, comp = 0, slope = 0, grip = 1, lat = 1;
	// pneu : charge nominale, dérive retardée par la longueur de relaxation, températures, couple d'auto-alignement
	R fz0 = 3500, lag = 0, temp = 55, t_opt = 75, mz = 0, heat = 0, vs = 0;
	bool abs = true, abs_on = false;
	R bleed = 1;                                                       // part de pression laissée par l'antiblocage
	R smu = 1, rough = 1, drag = 0, kerb = 0;                          // sol sous cette roue
};
struct Skin { std::vector<V> q, n; std::vector<Bind> b; std::vector<R> amp; };

// Ouvrant (porte, capot, hayon) : solidaire de la caisse, puis battant sur ses charnières, puis libre.
struct Panel {
	std::vector<V> q;                                                  // points de contact, depuis le centre de masse
	V cm, I, H[2], L, out;                                             // repère voiture : centre, inertie, charnières, serrure, normale extérieure
	Bind bh[2], bl;
	V ha[2], la;                                                       // attaches au moment de l'ouverture, depuis le centre
	R mass = 15, area = 1, open = 1.2, f_latch = 9000, f_hinge = 9000, gap = 0.06, rest = 0;
	int state = 0;
	M rot; V p, v, om;
	R t = 0, still = 0;
	bool sleep = false;
	std::vector<int> near_box;
};

struct Body {
	std::vector<Panel> pan;
	std::vector<std::vector<int>> pan_near;                            // points d'autres voitures proches d'un ouvrant libre
	std::vector<Node> n;
	std::vector<Beam> e;
	std::vector<Point> pts;
	std::vector<Wheel> w;
	std::vector<Skin> skins;
	std::vector<int> cell;                                             // maille -> premier indice dans cn, ou -1
	std::vector<Bind> cn;
	V lo, cs;
	int nx = 0, ny = 0, nz = 0;
	M rot;                                                             // repère de l'habitacle
	V c, vel, om, acc, com0;
	M iinv;
	R mass = 0, drag = 0, down_f = 0, down_r = 0, extra_yaw = 0, brake_sum = 0;
	bool sleep = false, prop = false;
	R still = 0, dirty = 0, plastic = 0;
	V push;                                                            // impulsion de choc du pas en cours
	V push_p; R push_w = 0;
	std::vector<Hit> hits;
	std::vector<int> near_box;
	V alo, ahi;
	V local(const V &p) const { return rot.t(p - c); }
};

V moved(const Body &o, const Bind &b);

struct World {
	std::vector<Body> b;
	std::vector<Box> box;
	R g = 9.81;
	R sub = 1.0 / 2880.0;
	R ground_mu = 1.0;
	Land land;
	R uneven = 0;                                                      // 0 : sol parfaitement lisse
	struct Pair { int a, b, i, j; };
	std::vector<Pair> pairs;
	int tick = 0;

	int add(const std::vector<V> &verts, R mass, R front, R h, R x0, R x1, R cell, R strength);
	Bind bind(const Body &o, V q) const;
	void frame(Body &o, int iter) const;
	void place(Body &o, const M &r, const V &p, const V &v);
	void step(R dt);
	void body(Body &o, R dt);                                          // un sous-pas d'une voiture, indépendant des autres
	void touch_pairs(R dt);                                            // contacts entre voitures
	int cores = 0;                                                     // 0 : selon la machine
	void beams(Body &o, R dt);
	void wheels(Body &o, R dt, V &torque);
	void contacts(Body &o, R dt);
	void broad();
	void latches(Body &o);                                             // serrures et charnières : cèdent-elles ?
	void loosen(Body &o, Panel &p, int state);
	void panels(Body &o, R dt);
	void touch_panels(R dt);
	struct PNear { int a, k, b, i; };
	std::vector<PNear> pnear;
	bool hit_box(const Box &x, const V &p, R rad, V &n, R &pen) const;
};
} // namespace soft
