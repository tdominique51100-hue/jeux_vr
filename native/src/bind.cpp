// Pont entre le solveur et Godot.
#include "soft.hpp"
#include "son.hpp"
#include <gdextension_interface.h>
#include <godot_cpp/classes/audio_frame.hpp>
#include <godot_cpp/classes/audio_server.hpp>
#include <godot_cpp/classes/audio_stream.hpp>
#include <godot_cpp/classes/audio_stream_playback.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <unordered_map>
#include <thread>
using namespace godot;
using soft::V;

class MondeSouple : public RefCounted {
	GDCLASS(MondeSouple, RefCounted)
	soft::World w;
	static V v(const Vector3 &a) { return V(a.x, a.y, a.z); }
	static Vector3 g(const V &a) { return Vector3(a.x, a.y, a.z); }
	static soft::M m(const Basis &b) { soft::M r; for (int i = 0; i < 3; i++) r.c[i] = v(b.get_column(i)); return r; }
	static Basis gm(const soft::M &a) { Basis b; for (int i = 0; i < 3; i++) b.set_column(i, g(a.c[i])); return b; }
	bool ok(int i) const { return i >= 0 && i < (int)w.b.size(); }
	bool okw(int i, int k) const { return ok(i) && k >= 0 && k < (int)w.b[i].w.size(); }

protected:
	static void _bind_methods() {
#define D(n, ...) ClassDB::bind_method(D_METHOD(#n, ##__VA_ARGS__), &MondeSouple::n)
		D(corps, "sommets", "reglages"); D(roue, "corps", "reglages"); D(boite, "place", "demi", "mu"); D(bouge_boite, "id", "place", "vitesse"); D(boite_forme, "id", "place", "demi");
		D(place, "corps", "place", "vitesse"); D(commande, "corps", "roue", "couple", "frein", "braquage", "bloquee"); D(avance, "dt");
		D(repere, "corps"); D(roue_place, "corps", "roue"); D(roue_etat, "corps", "roue"); D(etat, "corps"); D(chocs, "corps"); D(ecrasement, "corps");
		D(peau, "corps", "sommets", "normales"); D(peau_octets, "corps", "peau"); D(sale, "corps"); D(sol, "mu"); D(lacet, "corps", "couple"); D(asperites, "k"); D(relief, "hauteurs", "colonnes", "x", "z", "pas"); D(hauteur, "x", "z"); D(ponts, "segments"); D(hauteur_sous, "x", "z", "y"); D(pente, "x", "z"); D(sol_roue, "corps", "roue", "adherence", "rugosite", "trainee", "vibreur"); D(antiblocage, "corps", "oui"); D(gomme, "corps", "temperature", "ideale");
		D(aero, "corps", "trainee", "avant", "arriere");
		D(adherence, "corps", "roue", "k"); D(travers, "corps", "k"); D(pousse, "corps", "vitesse", "rotation"); D(dort, "corps", "oui"); D(infos, "corps"); D(energie, "corps"); D(repare, "corps"); D(coeurs, "n"); D(decoupe, "tableaux", "maximum"); D(tranche, "tableaux", "plans"); D(rebord, "tableaux", "plans", "sens", "fond"); D(deplacement, "corps", "point"); D(ouvrant, "corps", "reglages"); D(ouvrant_etat, "corps", "ouvrant"); D(ouvre, "corps", "ouvrant", "arrache");
#undef D
	}

public:
	int corps(const PackedVector3Array &s, const Dictionary &d) {
		std::vector<V> q; q.reserve(s.size());
		for (int i = 0; i < s.size(); i++) q.push_back(v(s[i]));
		if (q.empty()) return -1;
		int id = w.add(q, d.get("masse", 1200.0), d.get("avant", 0.55), d.get("h", 0.5), d.get("x_avant", -1.2), d.get("x_arriere", 1.2), d.get("maille", 0.34), d.get("force", 1.0));
		w.b[id].prop = d.get("figurant", false);
		return id;
	}
	int roue(int c, const Dictionary &d) {
		if (!ok(c)) return -1;
		soft::Body &o = w.b[c];
		soft::Wheel r;
		r.rest = v(d["pos"]); r.radius = d["rayon"]; r.width = d["largeur"]; r.m = d["masse"]; r.k = d["ressort"]; r.c = d["amorti"]; r.travel = d["course"];
		r.kt = d["pneu"]; r.mu = d["mu"]; r.bar = d["barre"]; r.front = d["avant"];
		r.fz0 = std::max(300.0, (double)d["charge"] + r.m * 9.81);
		// la suspension est montée précontrainte : au repos, le modèle garde sa hauteur
		R0(o, r, d);
		o.w.push_back(r);
		return (int)o.w.size() - 1;
	}
	void R0(soft::Body &o, soft::Wheel &r, const Dictionary &d) {
		V at = r.rest; at.y -= (double)d["charge"] / r.k;
		r.mount = w.bind(o, at);
		V in = at; in.z -= (r.rest.z > 0 ? 1 : -1) * 0.42;
		r.inner = w.bind(o, in);
		r.inner_dir = (at - in).unit();
		r.p = r.rest;
	}
	int boite(const Transform3D &t, const Vector3 &h, double mu) {
		soft::Box b; b.r = m(t.basis.orthonormalized()); b.c = v(t.origin); b.h = v(h); b.mu = mu; b.on = true;
		w.box.push_back(b);
		return (int)w.box.size() - 1;
	}
	void boite_forme(int i, const Transform3D &t, const Vector3 &h) {
		if (i < 0 || i >= (int)w.box.size()) return;
		w.box[i].h = v(h); w.box[i].r = m(t.basis.orthonormalized()); w.box[i].c = v(t.origin); w.box[i].v = V();
	}
	void bouge_boite(int i, const Transform3D &t, const Vector3 &s) {
		if (i < 0 || i >= (int)w.box.size()) return;
		w.box[i].r = m(t.basis.orthonormalized()); w.box[i].c = v(t.origin); w.box[i].v = v(s);
	}
	void place(int c, const Transform3D &t, const Vector3 &s) { if (ok(c)) w.place(w.b[c], m(t.basis.orthonormalized()), v(t.origin), v(s)); }
	void commande(int c, int k, double t, double f, double st, bool l) { if (okw(c, k)) { soft::Wheel &r = w.b[c].w[k]; r.torque = t; r.brake = f; r.steer = st; r.lock = l; } }
	void travers(int c, double k) { if (ok(c)) for (soft::Wheel &r : w.b[c].w) r.lat = k; }
	void adherence(int c, int k, double q) { if (okw(c, k)) w.b[c].w[k].grip = q; }
	void coeurs(int n) { w.cores = n; }
	void sol(double mu) { w.ground_mu = mu; }
	void asperites(double k) { w.uneven = k; }
	// Grille de hauteurs : nx colonnes selon x, le reste selon z.
	void relief(const PackedFloat32Array &h, int nx, double x0, double z0, double pas) {
		soft::Land &l = w.land;
		l.nx = nx; l.nz = nx > 0 ? h.size() / nx : 0; l.x0 = x0; l.z0 = z0; l.step = pas;
		l.h.assign(h.ptr(), h.ptr() + h.size());
	}
	void ponts(const PackedFloat32Array &d) { w.land.bridge(d.ptr(), d.size()); }
	double hauteur_sous(double x, double z, double y) const { return w.land.at(x, z, nullptr, y); }
	double hauteur(double x, double z) const { return w.land.at(x, z); }
	Vector3 pente(double x, double z) const { V n; w.land.at(x, z, &n); return g(n); }
	void sol_roue(int c, int k, double mu, double rough, double drag, double kerb) { if (okw(c, k)) { soft::Wheel &r = w.b[c].w[k]; r.smu = mu; r.rough = rough; r.drag = drag; r.kerb = kerb; } }
	void antiblocage(int c, bool on) { if (ok(c)) for (soft::Wheel &r : w.b[c].w) r.abs = on; }
	void gomme(int c, double t, double ideal) { if (ok(c)) for (soft::Wheel &r : w.b[c].w) { r.temp = t; r.t_opt = ideal; } }
	void lacet(int c, double t) { if (ok(c)) w.b[c].extra_yaw = t; }
	void aero(int c, double t, double a, double r) { if (ok(c)) { w.b[c].drag = t; w.b[c].down_f = a; w.b[c].down_r = r; } }
	void pousse(int c, const Vector3 &s, const Vector3 &r) {
		if (!ok(c)) return;
		soft::Body &o = w.b[c];
		V cg = o.c + o.rot * o.com0;
		for (soft::Node &n : o.n) n.v += v(s) + v(r).cross(n.p - cg);
		for (soft::Wheel &k : o.w) k.v += v(s) + v(r).cross(k.p - cg);
		o.sleep = false; o.still = 0;
	}
	void dort(int c, bool y) { if (ok(c)) w.b[c].sleep = y; }
	void avance(double dt) {
		w.step(dt);
		for (soft::Body &o : w.b) if (o.still > 1.5) { o.sleep = true; for (soft::Node &n : o.n) n.v = V(); for (soft::Wheel &k : o.w) { k.v = V(); k.w = 0; } }
	}
	Transform3D repere(int c) const { return ok(c) ? Transform3D(gm(w.b[c].rot), g(w.b[c].c)) : Transform3D(); }
	Transform3D roue_place(int c, int k) const {
		if (!okw(c, k)) return Transform3D();
		const soft::Wheel &r = w.b[c].w[k];
		V z = r.axle.len2() > 0.5 ? r.axle : w.b[c].rot.c[2];
		V u = (r.off ? (std::fabs(z.y) > 0.95 ? V(1, 0, 0) : V(0, 1, 0)) : r.up);
		u = (u - z * u.dot(z)).unit();
		soft::M b; b.c[2] = z; b.c[1] = u; b.c[0] = u.cross(z);
		b = soft::rot(z * r.spin) * b;
		return Transform3D(gm(b), g(r.p));
	}
	Dictionary roue_etat(int c, int k) const {
		Dictionary d;
		if (!okw(c, k)) return d;
		const soft::Wheel &r = w.b[c].w[k];
		d["w"] = r.w; d["fz"] = r.fz; d["glisse"] = r.slip; d["derive"] = r.alpha; d["comp"] = r.comp; d["arrachee"] = r.off; d["contact"] = r.contact; d["pente"] = r.slope; d["plie"] = r.bend.len();
		d["temp"] = r.temp; d["auto"] = r.mz; d["glissade"] = r.vs; d["abs"] = r.bleed < 0.98;
		return d;
	}
	Dictionary etat(int c) const {
		Dictionary d;
		if (!ok(c)) return d;
		const soft::Body &o = w.b[c];
		d["v"] = g(o.vel); d["om"] = g(o.om); d["a"] = g(o.acc); d["cg"] = g(o.c + o.rot * o.com0); d["dort"] = o.sleep; d["plastique"] = o.plastic;
		return d;
	}
	Array chocs(int c) {
		Array a;
		if (!ok(c)) return a;
		for (const soft::Hit &h : w.b[c].hits) { Dictionary d; d["p"] = g(h.p); d["n"] = g(h.n); d["dv"] = h.j; a.push_back(d); }
		w.b[c].hits.clear();
		return a;
	}
	// Recul moyen de chaque face, en mètres : avant, arrière, gauche, droite, toit.
	PackedFloat32Array ecrasement(int c) const {
		PackedFloat32Array r; r.resize(5);
		for (int i = 0; i < 5; i++) r.set(i, 0);
		if (!ok(c)) return r;
		const soft::Body &o = w.b[c];
		V e(o.nx * o.cs.x, o.ny * o.cs.y, o.nz * o.cs.z);
		double s[5] = {0, 0, 0, 0, 0}, n[5] = {1e-9, 1e-9, 1e-9, 1e-9, 1e-9};
		for (const soft::Node &q : o.n) {
			V d = o.local(q.p) - q.q, u = q.q - o.lo;
			double k[5] = {d.x, -d.x, -d.z, d.z, -d.y};
			bool in[5] = {u.x < o.cs.x * 0.5, u.x > e.x - o.cs.x * 0.5, u.z > e.z - o.cs.z * 0.5, u.z < o.cs.z * 0.5, u.y > e.y - o.cs.y * 0.5};
			for (int i = 0; i < 5; i++) if (in[i]) { s[i] += std::max(0.0, k[i]); n[i] += 1; }
		}
		for (int i = 0; i < 5; i++) r.set(i, s[i] / n[i]);
		return r;
	}
	double energie(int c) const { double e = 0; if (ok(c)) { for (const soft::Node &n : w.b[c].n) e += 0.5 * n.m * n.v.len2() + n.m * 9.81 * n.p.y; } return e; }
	Dictionary infos(int c) const { Dictionary d; if (ok(c)) { const soft::Body &o = w.b[c]; d["noeuds"] = (int)o.n.size(); d["poutres"] = (int)o.e.size(); d["points"] = (int)o.pts.size(); d["cg"] = g(o.com0); d["masse"] = o.mass; } return d; }

	// Remet la tôle et les trains à neuf ; à faire suivre de place().
	void repare(int c) {
		if (!ok(c)) return;
		soft::Body &o = w.b[c];
		for (soft::Beam &e : o.e) e.len = e.len0;
		for (soft::Node &n : o.n) n.strain = 0;
		for (soft::Wheel &r : o.w) { r.bend = V(); r.off = false; r.w = 0; r.lag = 0; r.bleed = 1; r.axle = V(); }
		for (soft::Panel &p : o.pan) { p.state = 0; p.sleep = false; }
		o.plastic = 0; o.dirty = 1; o.hits.clear();
	}
	// Coupe en deux toute arête plus longue que « maximum » : la tôle peut alors plier entre les sommets d'origine.
	// tableaux : sommets, normales, UV, indices. Rend les mêmes, sans fissure entre triangles voisins.
	Array decoupe(const Array &t, double mx) const {
		PackedVector3Array p = t[0], n = t[1];
		PackedVector2Array u = t[2];
		PackedInt32Array ix = t[3];
		const bool uv = u.size() == p.size();
		for (int pass = 0; pass < 4 && ix.size() < 900000; pass++) {
			std::unordered_map<uint64_t, int> mid;
			PackedInt32Array o;
			auto half = [&](int a, int b) -> int {
				if ((p[a] - p[b]).length() <= mx) return -1;
				uint64_t k = ((uint64_t)std::min(a, b) << 32) | (uint32_t)std::max(a, b);
				auto f = mid.find(k);
				if (f != mid.end()) return f->second;
				int i = p.size();
				p.push_back((p[a] + p[b]) * 0.5); n.push_back((n[a] + n[b]).normalized());
				if (uv) u.push_back((u[a] + u[b]) * 0.5);
				mid[k] = i;
				return i;
			};
			auto tri = [&](int a, int b, int c) { o.push_back(a); o.push_back(b); o.push_back(c); };
			for (int i = 0; i + 2 < ix.size(); i += 3) {
				int a = ix[i], b = ix[i + 1], c = ix[i + 2];
				int ab = half(a, b), bc = half(b, c), ca = half(c, a);
				int m = (ab >= 0) + (bc >= 0) + (ca >= 0);
				if (m == 0) tri(a, b, c);
				else if (m == 3) { tri(a, ab, ca); tri(ab, b, bc); tri(ca, bc, c); tri(ab, bc, ca); }
				else {
					// on tourne le triangle pour ramener au même cas
					while (!(m == 1 ? ab >= 0 : (ab >= 0 && bc >= 0))) { int x = a; a = b; b = c; c = x; x = ab; ab = bc; bc = ca; ca = x; }
					if (m == 1) { tri(a, ab, c); tri(ab, b, c); }
					else { tri(ab, b, bc); tri(a, ab, bc); tri(a, bc, c); }
				}
			}
			ix = o;
			if (mid.empty()) break;
		}
		Array r; r.push_back(p); r.push_back(n); r.push_back(u); r.push_back(ix);
		return r;
	}

	// Partage un maillage selon une région convexe (demi-espaces nx ny nz d, dedans : n·p <= d) : [dedans, dehors].
	Array tranche(const Array &t, const PackedFloat32Array &pl) const {
		const PackedVector3Array p = t[0], n = t[1];
		const PackedVector2Array u = t[2];
		const PackedInt32Array ix = t[3];
		const bool uv = u.size() == p.size();
		struct X { V p, n; double u, w; };
		struct Side { PackedVector3Array p, n; PackedVector2Array u; PackedInt32Array i; std::unordered_map<int, int> old; } S[2];
		auto put = [&](Side &s, const std::vector<X> &q, const int *src) {
			int id[24]; const int m = std::min(24, (int)q.size());
			for (int k = 0; k < m; k++) {
				if (src) { auto f = s.old.find(src[k]); if (f != s.old.end()) { id[k] = f->second; continue; } s.old[src[k]] = s.p.size(); }
				id[k] = s.p.size(); s.p.push_back(g(q[k].p)); s.n.push_back(g(q[k].n)); if (uv) s.u.push_back(Vector2(q[k].u, q[k].w));
			}
			for (int k = 2; k < m; k++) { s.i.push_back(id[0]); s.i.push_back(id[k - 1]); s.i.push_back(id[k]); }
		};
		const int np = pl.size() / 4;
		for (int i = 0; i + 2 < ix.size(); i += 3) {
			std::vector<X> q(3);
			int src[3] = {ix[i], ix[i + 1], ix[i + 2]};
			for (int k = 0; k < 3; k++) q[k] = {v(p[src[k]]), v(n[src[k]]), uv ? (double)u[src[k]].x : 0, uv ? (double)u[src[k]].y : 0};
			bool all = true, none = false;
			for (int a = 0; a < np; a++) {
				int c = 0;
				for (int k = 0; k < 3; k++) c += q[k].p.dot(V(pl[a * 4], pl[a * 4 + 1], pl[a * 4 + 2])) <= pl[a * 4 + 3];
				if (c < 3) all = false;
				if (c == 0) none = true;
			}
			if (all) { put(S[0], q, src); continue; }
			if (none) { put(S[1], q, src); continue; }
			std::vector<std::vector<X>> cut;
			for (int a = 0; a < np && q.size() > 2; a++) {
				V m(pl[a * 4], pl[a * 4 + 1], pl[a * 4 + 2]); double d = pl[a * 4 + 3];
				std::vector<X> in, ou;
				for (size_t k = 0; k < q.size(); k++) {
					const X &A = q[k], &B = q[(k + 1) % q.size()];
					double da = A.p.dot(m) - d, db = B.p.dot(m) - d;
					(da <= 0 ? in : ou).push_back(A);
					if ((da <= 0) != (db <= 0)) { double h = da / (da - db); X c = {A.p + (B.p - A.p) * h, (A.n + (B.n - A.n) * h).unit(), A.u + (B.u - A.u) * h, A.w + (B.w - A.w) * h}; in.push_back(c); ou.push_back(c); }
				}
				if (ou.size() > 2) cut.push_back(ou);
				q = in;
			}
			if (q.size() > 2) { put(S[0], q, nullptr); for (auto &c : cut) put(S[1], c, nullptr); }
			else { q = {{v(p[src[0]]), v(n[src[0]]), 0, 0}, {v(p[src[1]]), v(n[src[1]]), 0, 0}, {v(p[src[2]]), v(n[src[2]]), 0, 0}}; for (int k = 0; k < 3; k++) if (uv) { q[k].u = u[src[k]].x; q[k].w = u[src[k]].y; } put(S[1], q, src); }
		}
		Array r;
		for (Side &s : S) { Array a; a.push_back(s.p); a.push_back(s.n); a.push_back(s.u); a.push_back(s.i); r.push_back(a); }
		return r;
	}

	// Épaisseur de tôle : bande le long des arêtes de coupe (sur l'un des plans), et doublure intérieure si « fond ».
	Array rebord(const Array &t, const PackedFloat32Array &pl, const Vector3 &sens, bool fond) const {
		const PackedVector3Array p = t[0], n = t[1];
		const PackedInt32Array ix = t[3];
		PackedVector3Array op, on; PackedInt32Array oi;
		const V d = v(sens), u = d.unit();
		const int np = pl.size() / 4;
		auto side = [&](const V &q) { unsigned m = 0; for (int a = 0; a < np; a++) if (std::fabs(q.dot(V(pl[a * 4], pl[a * 4 + 1], pl[a * 4 + 2])) - pl[a * 4 + 3]) < 6e-4) m |= 1u << a; return m; };
		auto quad = [&](const V &a, const V &b, const V &c, const V &e, const V &nn) {
			int k = op.size();
			for (const V &q : {a, b, c, e}) { op.push_back(g(q)); on.push_back(g(nn)); }
			for (int j : {0, 1, 2, 0, 2, 3}) oi.push_back(k + j);
		};
		for (int i = 0; i + 2 < ix.size(); i += 3) {
			V q[3]; unsigned m[3];
			for (int k = 0; k < 3; k++) { q[k] = v(p[ix[i + k]]); m[k] = side(q[k]); }
			for (int k = 0; k < 3; k++) if (m[k] & m[(k + 1) % 3]) {
				const V &a = q[k], &b = q[(k + 1) % 3];
				quad(a, b, b + d, a + d, (b - a).cross(d).unit());
			}
			if (!fond) continue;
			V nn = v(n[ix[i]]) + v(n[ix[i + 1]]) + v(n[ix[i + 2]]);
			if (nn.unit().dot(u) > -0.35) continue;                       // seulement la peau extérieure
			int k = op.size();
			for (int j : {0, 2, 1}) { op.push_back(g(q[j] + d)); on.push_back(g(u)); }
			for (int j = 0; j < 3; j++) oi.push_back(k + j);
		}
		Array r; r.push_back(op); r.push_back(on); r.push_back(PackedVector2Array()); r.push_back(oi);
		return r;
	}
	Vector3 deplacement(int c, const Vector3 &q) const { return ok(c) ? g(soft::moved(w.b[c], w.bind(w.b[c], v(q)))) : Vector3(); }

	// Déclare un ouvrant : points (repère voiture), charnières, serrure, normale extérieure, masse, efforts de rupture.
	int ouvrant(int c, const Dictionary &d) {
		if (!ok(c)) return -1;
		soft::Body &o = w.b[c];
		soft::Panel p;
		const PackedVector3Array pts = d["points"];
		if (pts.size() < 3) return -1;
		V lo(1e9, 1e9, 1e9), hi(-1e9, -1e9, -1e9);
		for (int i = 0; i < pts.size(); i++) { V q = v(pts[i]); p.cm += q; for (int k = 0; k < 3; k++) { lo[k] = std::min(lo[k], q[k]); hi[k] = std::max(hi[k], q[k]); } }
		p.cm = p.cm * (1.0 / pts.size());
		for (int i = 0; i < pts.size(); i++) p.q.push_back(v(pts[i]) - p.cm);
		V e = hi - lo;
		p.mass = d["masse"];
		p.I = V(e.y * e.y + e.z * e.z, e.x * e.x + e.z * e.z, e.x * e.x + e.y * e.y) * (p.mass / 12) + V(0.15, 0.15, 0.15);
		p.H[0] = v(d["charniere_a"]); p.H[1] = v(d["charniere_b"]); p.L = v(d["serrure"]); p.out = v(d["normale"]).unit();
		p.bh[0] = w.bind(o, p.H[0]); p.bh[1] = w.bind(o, p.H[1]); p.bl = w.bind(o, p.L);
		p.area = d["surface"]; p.open = d["ouverture"]; p.f_latch = d["tenue_serrure"]; p.f_hinge = d["tenue_charniere"]; p.gap = d["jeu"];
		o.pan.push_back(p);
		return (int)o.pan.size() - 1;
	}
	// [état (0 fermé, 1 battant, 2 arraché), transformation à appliquer aux sommets figés en repère voiture, vitesse]
	Array ouvrant_etat(int c, int k) const {
		Array a;
		if (!ok(c) || k < 0 || k >= (int)w.b[c].pan.size()) return a;
		const soft::Body &o = w.b[c];
		const soft::Panel &p = o.pan[k];
		a.push_back(p.state);
		a.push_back(p.state ? Transform3D(gm(p.rot), g(p.p - p.rot * p.cm)) : Transform3D(gm(o.rot), g(o.c)));
		a.push_back(p.v.len());
		return a;
	}
	void ouvre(int c, int k, bool arrache) { if (ok(c) && k >= 0 && k < (int)w.b[c].pan.size() && w.b[c].pan[k].state < 2) { w.loosen(w.b[c], w.b[c].pan[k], arrache ? 2 : 1); w.b[c].sleep = false; w.b[c].still = 0; } }

	int peau(int c, const PackedVector3Array &s, const PackedVector3Array &nn) {
		if (!ok(c)) return -1;
		soft::Body &o = w.b[c];
		soft::Skin k;
		for (int i = 0; i < s.size(); i++) { k.q.push_back(v(s[i])); k.n.push_back(i < nn.size() ? v(nn[i]) : V(0, 1, 0)); k.b.push_back(w.bind(o, k.q.back())); }
		o.skins.push_back(k);
		return (int)o.skins.size() - 1;
	}
	// Vrai si la tôle a bougé depuis le dernier appel.
	bool sale(int c) { if (!ok(c)) return false; bool d = w.b[c].dirty > 0.002; if (d) w.b[c].dirty = 0; return d; }
	// Tampon de sommets prêt pour ArrayMesh.surface_update_vertex_region : positions, puis normales et tangentes en octaèdre.
	PackedByteArray peau_octets(int c, int k) const {
		PackedByteArray out;
		if (!ok(c) || k < 0 || k >= (int)w.b[c].skins.size()) return out;
		const soft::Body &o = w.b[c];
		const soft::Skin &s = o.skins[k];
		const int n = (int)s.q.size();
		out.resize(n * 20);
		uint8_t *raw = out.ptrw();
		float *pp = (float *)raw;
		uint16_t *no = (uint16_t *)(raw + n * 12);
		std::vector<V> dq(o.n.size());
		for (size_t i = 0; i < o.n.size(); i++) dq[i] = o.local(o.n[i].p) - o.n[i].q;
		auto oct = [](V a, uint16_t *d) {
			double l = std::fabs(a.x) + std::fabs(a.y) + std::fabs(a.z) + 1e-12;
			double x = a.x / l, y = a.y / l;
			if (a.z < 0) { double q = (1 - std::fabs(y)) * (x >= 0 ? 1 : -1), r = (1 - std::fabs(x)) * (y >= 0 ? 1 : -1); x = q; y = r; }
			d[0] = (uint16_t)soft::clamp((x * 0.5 + 0.5) * 65535, 0, 65535); d[1] = (uint16_t)soft::clamp((y * 0.5 + 0.5) * 65535, 0, 65535);
		};
		auto run = [&](int from, int to) { for (int i = from; i < to; i++) {
			const soft::Bind &b = s.b[i];
			V d; double st = 0;
			for (int j = 0; j < 8; j++) { d += dq[b.n[j]] * b.w[j]; st += o.n[b.n[j]].strain * b.w[j]; }
			if (d.len2() < 4e-8 && st < 0.01) {
				pp[i * 3] = (float)(s.q[i].x + d.x); pp[i * 3 + 1] = (float)(s.q[i].y + d.y); pp[i * 3 + 2] = (float)(s.q[i].z + d.z);
				V nn = s.n[i];
				oct(nn, no + i * 4); oct(std::fabs(nn.y) < 0.9 ? V(0, 1, 0).cross(nn).unit() : V(1, 0, 0), no + i * 4 + 2);
				no[i * 4 + 3] = (uint16_t)(32768 + no[i * 4 + 3] / 2);
				continue;
			}
			// gradient de déformation de la maille, pour réorienter les normales
			soft::M F;
			V gx, gy, gz;
			double u = b.w[1] + b.w[3] + b.w[5] + b.w[7], vv = b.w[2] + b.w[3] + b.w[6] + b.w[7], ww = b.w[4] + b.w[5] + b.w[6] + b.w[7];
			for (int j = 0; j < 8; j++) {
				double a = (j & 1) ? u : 1 - u, e = (j & 2) ? vv : 1 - vv, f = (j & 4) ? ww : 1 - ww;
				gx += dq[b.n[j]] * (((j & 1) ? 1 : -1) * e * f); gy += dq[b.n[j]] * (((j & 2) ? 1 : -1) * a * f); gz += dq[b.n[j]] * (((j & 4) ? 1 : -1) * a * e);
			}
			F.c[0] += gx * (1 / o.cs.x); F.c[1] += gy * (1 / o.cs.y); F.c[2] += gz * (1 / o.cs.z);
			V nn = s.n[i];
			soft::M I;
			if (inverse(F, I)) { V r(I.c[0].dot(nn), I.c[1].dot(nn), I.c[2].dot(nn)); double l = r.len(); if (l > 1e-6) nn = r * (1 / l); }
			// plis de tôle, d'autant plus marqués que la zone a travaillé
			V q = s.q[i];
			double amp = std::min(0.034, st * 0.022);
			if (amp > 0.0008) {
				double a = q.y * 24 + q.z * 8 + q.x * 13, e = q.z * 19 - q.y * 12 + q.x * 21 + 1.7;
				double h = (std::sin(a) + std::sin(e)) * 0.5;
				d += nn * (h * amp);
				V gr = V(13, 24, 8) * (std::cos(a) * 0.5) + V(21, -12, 19) * (std::cos(e) * 0.5);
				gr -= nn * gr.dot(nn);
				nn = (nn - gr * amp).unit();
			}
			q += d;
			pp[i * 3] = (float)q.x; pp[i * 3 + 1] = (float)q.y; pp[i * 3 + 2] = (float)q.z;
			oct(nn, no + i * 4);
			V t = std::fabs(nn.y) < 0.9 ? V(0, 1, 0).cross(nn).unit() : V(1, 0, 0);
			oct(t, no + i * 4 + 2);
			no[i * 4 + 3] = (uint16_t)(32768 + no[i * 4 + 3] / 2);
		} };
		// la tôle se partage entre les cœurs quand le maillage en vaut la peine
		int k2 = n < 3000 ? 1 : std::max(1, std::min(6, (int)std::thread::hardware_concurrency()));
		std::vector<std::thread> th;
		for (int i = 1; i < k2; i++) th.emplace_back(run, (int)((int64_t)n * i / k2), (int)((int64_t)n * (i + 1) / k2));
		run(0, n / k2);
		for (std::thread &x : th) x.join();
		return out;
	}
};

// Flux audio d'un moteur : calculé par le fil audio de Godot, donc sans trou quand l'image ralentit.
class SonMoteur : public AudioStream {
	GDCLASS(SonMoteur, AudioStream)
public:
	son::Moteur m;
	bool pret = false;

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("fiche", "reglages"), &SonMoteur::fiche);
		ClassDB::bind_method(D_METHOD("regle", "valeurs", "rates"), &SonMoteur::regle);
		ClassDB::bind_method(D_METHOD("rendu", "images"), &SonMoteur::rendu);
	}

public:
	void fiche(const Dictionary &d) {
		son::Fiche f;
		PackedFloat32Array a = d["angles"];
		PackedInt32Array b = d["bancs"], s = d["rangs"];
		f.cyl = std::max(1, std::min(16, (int)a.size()));
		for (int i = 0; i < f.cyl && i < a.size(); i++) { f.angle[i] = a[i]; f.bank[i] = std::min(3, b[i]); f.slot[i] = s[i]; }
		f.banks = std::max(1, std::min(4, (int)d["nb_bancs"]));
		f.cc = d["cm3"]; f.cr = d["rapport"]; f.hp = d["ch"]; f.idle = d["ralenti"]; f.redline = d["rupteur"]; f.valves = d["soupapes"];
		f.diesel = d["diesel"]; f.turbo = d["turbo"]; f.blower = d["compresseur"]; f.rotary = d["rotatif"]; f.ev = d["electrique"]; f.direct = d["directe"]; f.flat = d["plat"]; f.chain = d["chaine"]; f.pushrod = d["culbute"];
		f.seed = (uint32_t)(int64_t)d["graine"];
		pret = false;
		m.init(f, AudioServer::get_singleton()->get_mix_rate());
		pret = true;
	}
	// régime, charge, pression, turbo, papillon, froid, bas moteur, haut moteur, turbo usé, fuite, libre, habitacle, volume, vitesse, démarreur, tourne, coupure, cliquetis
	void regle(const PackedFloat32Array &v, const PackedFloat32Array &mis) {
		if (v.size() < 18) return;
		son::Etat &w = m.want;
		float *o[18] = {&w.rpm, &w.load, &w.boost, &w.spool, &w.throttle, &w.cold, &w.low, &w.top, &w.turbo_noise, &w.leak, &w.open, &w.cabin, &w.volume, &w.speed, &w.starter, &w.running, &w.cut, &w.clatter};
		for (int i = 0; i < 18; i++) *o[i] = std::isfinite(v[i]) ? v[i] : 0.0f;
		for (int i = 0; i < 16 && i < mis.size(); i++) w.mis[i] = mis[i];
	}
	PackedFloat32Array rendu(int n) { PackedFloat32Array o; o.resize(n * 2); if (pret) m.run(o.ptrw(), n); return o; }
	Ref<AudioStreamPlayback> _instantiate_playback() const override;
	String _get_stream_name() const override { return "moteur"; }
	double _get_length() const override { return 0; }
	bool _is_monophonic() const override { return true; }
};

class SonLecture : public AudioStreamPlayback {
	GDCLASS(SonLecture, AudioStreamPlayback)
	bool on = false;
	std::vector<float> tmp;

protected:
	static void _bind_methods() {}

public:
	Ref<SonMoteur> s;
	void _start(double) override { on = true; }
	void _stop() override { on = false; }
	bool _is_playing() const override { return on; }
	int32_t _get_loop_count() const override { return 0; }
	double _get_playback_position() const override { return 0; }
	void _seek(double) override {}
	int32_t _mix(AudioFrame *b, float, int32_t n) override {
		if (!on || s.is_null() || !s->pret) { for (int i = 0; i < n; i++) b[i].left = b[i].right = 0; return n; }
		if ((int)tmp.size() < n * 2) tmp.resize(n * 2);
		s->m.run(tmp.data(), n);
		for (int i = 0; i < n; i++) { b[i].left = tmp[i * 2]; b[i].right = tmp[i * 2 + 1]; }
		return n;
	}
};
Ref<AudioStreamPlayback> SonMoteur::_instantiate_playback() const { Ref<SonLecture> p; p.instantiate(); p->s = Ref<SonMoteur>(const_cast<SonMoteur *>(this)); return p; }

static void init(ModuleInitializationLevel l) { if (l == MODULE_INITIALIZATION_LEVEL_SCENE) { GDREGISTER_CLASS(MondeSouple); GDREGISTER_CLASS(SonMoteur); GDREGISTER_CLASS(SonLecture); } }
static void fin(ModuleInitializationLevel) {}
extern "C" GDExtensionBool GDE_EXPORT souple_init(GDExtensionInterfaceGetProcAddress a, GDExtensionClassLibraryPtr b, GDExtensionInitialization *c) {
	GDExtensionBinding::InitObject o(a, b, c);
	o.register_initializer(init); o.register_terminator(fin);
	o.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return o.init();
}
