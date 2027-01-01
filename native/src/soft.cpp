#include "soft.hpp"
#include <atomic>
#include <thread>

namespace soft {

static inline V blend(const Body &o, const Bind &b, V Node::*f) {
	V r;
	for (int i = 0; i < 8; i++) r += o.n[b.n[i]].*f * b.w[i];
	return r;
}
static inline void spread(Body &o, const Bind &b, const V &f) {
	for (int i = 0; i < 8; i++) o.n[b.n[i]].f += f * b.w[i];
}

int World::add(const std::vector<V> &verts, R mass, R front, R h, R x0, R x1, R cell, R strength) {
	b.emplace_back();
	Body &o = b.back();
	V lo(1e9, 1e9, 1e9), hi(-1e9, -1e9, -1e9);
	for (const V &v : verts) for (int k = 0; k < 3; k++) { lo[k] = std::min(lo[k], v[k]); hi[k] = std::max(hi[k], v[k]); }
	R wide = std::max(std::fabs(lo.z), std::fabs(hi.z));
	lo.z = -wide; hi.z = wide;
	V ext = hi - lo;
	lo -= ext * 0.004; ext = ext * 1.008;
	o.nx = std::max(4, (int)std::lround(ext.x / cell));
	o.ny = std::max(3, (int)std::lround(ext.y / (cell * 0.95)));
	o.nz = std::max(4, (int)std::lround(ext.z / cell));
	o.nz += o.nz & 1;
	o.lo = lo;
	o.cs = V(ext.x / o.nx, ext.y / o.ny, ext.z / o.nz);
	const int nx = o.nx, ny = o.ny, nz = o.nz;
	// mailles occupées : chaque colonne est pleine entre le bas et le haut de la tôle
	std::vector<int> bot(nx * nz, 99), top(nx * nz, -1);
	for (const V &v : verts) {
		int i = (int)clamp((v.x - lo.x) / o.cs.x, 0, nx - 1), j = (int)clamp((v.y - lo.y) / o.cs.y, 0, ny - 1), k = (int)clamp((v.z - lo.z) / o.cs.z, 0, nz - 1);
		int c = i * nz + k;
		int c2 = i * nz + (nz - 1 - k);
		bot[c] = std::min(bot[c], j); top[c] = std::max(top[c], j);
		bot[c2] = std::min(bot[c2], j); top[c2] = std::max(top[c2], j);
	}
	std::vector<int> id((nx + 1) * (ny + 1) * (nz + 1), -1);
	auto ni = [&](int i, int j, int k) { return (i * (ny + 1) + j) * (nz + 1) + k; };
	o.cell.assign(nx * ny * nz, -1);
	std::vector<R> wt;
	for (int i = 0; i < nx; i++) for (int k = 0; k < nz; k++) {
		int c = i * nz + k;
		if (top[c] < 0) { bot[c] = 1; top[c] = 1; }
		for (int j = bot[c]; j <= top[c]; j++) {
			Bind bb;
			for (int q = 0; q < 8; q++) {
				int a = i + (q & 1), d = j + ((q >> 1) & 1), e = k + ((q >> 2) & 1);
				int &s = id[ni(a, d, e)];
				if (s < 0) {
					s = (int)o.n.size();
					Node n;
					n.q = lo + V(a * o.cs.x, d * o.cs.y, e * o.cs.z);
					o.n.push_back(n); wt.push_back(0);
				}
				wt[s] += 0.125;
				bb.n[q] = s; bb.w[q] = 0.125;
			}
			o.cell[(i * ny + j) * nz + k] = (int)o.cn.size();
			o.cn.push_back(bb);
		}
	}
	// masses : concentrées en bas, puis ajustées pour retrouver le centre de gravité voulu
	const R xg = x0 * front + x1 * (1 - front);
	const int N = (int)o.n.size();
	std::vector<R> base(N);
	for (int i = 0; i < N; i++) base[i] = (0.35 + 0.65 * wt[i]) * (o.n[i].q.y < lo.y + ext.y * 0.55 ? 1.0 : 0.45);
	R ax = 0, ay = 0, az = 0;
	for (int it = 0; it < 60; it++) {
		R sz = 0, szz = 0, s = 0, sx = 0, sy = 0, sxx = 0, syy = 0;
		for (int i = 0; i < N; i++) {
			R w = base[i] * clamp(1 + ax * (o.n[i].q.x - xg) + ay * (o.n[i].q.y - h) + az * o.n[i].q.z, 0.25, 4.0);
			o.n[i].m = w; s += w; sx += w * (o.n[i].q.x - xg); sy += w * (o.n[i].q.y - h);
			sxx += w * std::pow(o.n[i].q.x - xg, 2); syy += w * std::pow(o.n[i].q.y - h, 2); sz += w * o.n[i].q.z; szz += w * o.n[i].q.z * o.n[i].q.z;
		}
		for (Node &n : o.n) n.m *= mass / s;
		ax -= 0.6 * sx / sxx; ay -= 0.6 * sy / syy; az -= 0.6 * sz / szz;
	}
	o.mass = mass;
	for (Node &n : o.n) {
		n.im = 1 / n.m; n.p = n.q; o.com0 += n.q * (n.m / mass);
		// l'habitacle sert de repère : les zones d'absorption peuvent s'écraser sans entraîner la caméra
		R u = (n.q.x - x0) / (x1 - x0);
		bool cab = u > 0.28 && u < 0.95 && n.q.y < lo.y + ext.y * 0.62;
		n.w = cab ? n.m : n.m * 0.02;
	}
	// poutres : arêtes, diagonales de face et de volume
	for (int i = 0; i <= nx; i++) for (int j = 0; j <= ny; j++) for (int k = 0; k <= nz; k++) {
		int a = id[ni(i, j, k)];
		if (a < 0) continue;
		for (int di = 0; di <= 1; di++) for (int dj = -1; dj <= 1; dj++) for (int dk = -1; dk <= 1; dk++) {
			if (di == 0 && (dj < 0 || (dj == 0 && dk <= 0))) continue;
			int I = i + di, J = j + dj, K = k + dk;
			if (I > nx || J < 0 || J > ny || K < 0 || K > nz) continue;
			int c = id[ni(I, J, K)];
			if (c < 0) continue;
			bool ok = false;
			for (int q = 0; q < 8 && !ok; q++) {
				int ci = i - (q & 1), cj = j - ((q >> 1) & 1), ck = k - ((q >> 2) & 1);
				if (ci < 0 || cj < 0 || ck < 0 || ci >= nx || cj >= ny || ck >= nz || o.cell[(ci * ny + cj) * nz + ck] < 0) continue;
				ok = I >= ci && I <= ci + 1 && J >= cj && J <= cj + 1 && K >= ck && K <= ck + 1;
			}
			if (!ok) continue;
			Beam e;
			e.a = a; e.b = c;
			e.len0 = e.len = (o.n[a].q - o.n[c].q).len();
			int diag = std::abs(di) + std::abs(dj) + std::abs(dk);
			R mm = std::min(o.n[a].m, o.n[c].m), kk = diag == 1 ? 1.0 : (diag == 2 ? 0.55 : 0.3);
			e.k = 2.6e5 * mm * kk;
			e.d = 2 * 0.045 * std::sqrt(e.k * mm);
			V mid = (o.n[a].q + o.n[c].q) * 0.5;
			R u = (mid.x - x0) / (x1 - x0), yy = (mid.y - lo.y) / ext.y;
			// nez et coffre s'écrasent, cellule de survie rigide, pavillon intermédiaire
			R z = 1.0 + 3.4 * clamp((u + 0.02) / 0.32, 0, 1) * clamp((1.16 - u) / 0.24, 0, 1);
			if (yy > 0.62) z *= 0.42;
			R out = std::fabs(mid.z) / (ext.z * 0.5);
			if (out > 0.8) z *= 0.75;
			e.fy = strength * mass / 1350.0 * 4700.0 * kk * z;
			o.e.push_back(e);
		}
	}
	// points de contact : un échantillon de la tôle tous les 14 cm environ, surtout les faces extérieures
	std::vector<int> best;
	const R st = 0.14;
	int gx = (int)(ext.x / st) + 1, gy = (int)(ext.y / st) + 1, gz = (int)(ext.z / st) + 1;
	std::vector<int> pick(gx * gy * gz, -1);
	std::vector<R> far(gx * gy * gz, -1);
	V mid = lo + ext * 0.5;
	for (int i = 0; i < (int)verts.size(); i++) {
		V r = verts[i] - lo;
		int c = ((int)(r.x / st) * gy + (int)(r.y / st)) * gz + (int)(r.z / st);
		V s = verts[i] - mid;
		R d = std::fabs(s.x) / ext.x + std::fabs(s.y) / ext.y + std::fabs(s.z) / ext.z;
		if (d > far[c]) { far[c] = d; pick[c] = i; }
	}
	// on garde les cases du dehors : première et dernière occupées sur chaque rangée des trois axes
	std::vector<char> keep(pick.size(), 0);
	int dim[3] = {gx, gy, gz};
	for (int ax2 = 0; ax2 < 3; ax2++) {
		int p1 = (ax2 + 1) % 3, p2 = (ax2 + 2) % 3;
		for (int u = 0; u < dim[p1]; u++) for (int v = 0; v < dim[p2]; v++) {
			int first = -1, last = -1;
			for (int t = 0; t < dim[ax2]; t++) {
				int q[3]; q[ax2] = t; q[p1] = u; q[p2] = v;
				int c = (q[0] * gy + q[1]) * gz + q[2];
				if (pick[c] >= 0) { if (first < 0) first = c; last = c; }
			}
			if (first >= 0) keep[first] = keep[last] = 1;
		}
	}
	for (size_t c = 0; c < pick.size(); c++) if (keep[c]) { Point q; q.b = bind(o, verts[pick[c]]); o.pts.push_back(q); }
	frame(o, 20);
	return (int)b.size() - 1;
}

Bind World::bind(const Body &o, V q) const {
	V r = q - o.lo;
	int i = (int)clamp(r.x / o.cs.x, 0, o.nx - 1), j = (int)clamp(r.y / o.cs.y, 0, o.ny - 1), k = (int)clamp(r.z / o.cs.z, 0, o.nz - 1);
	int c = o.cell[(i * o.ny + j) * o.nz + k];
	for (int s = 1; c < 0 && s < o.ny + o.nx; s++) {
		// maille vide : la plus proche dans la colonne, puis dans les colonnes voisines
		for (int d = -s; d <= s && c < 0; d++) for (int t = -s; t <= s && c < 0; t++) {
			int J = j + d, I = i + t;
			if (J < 0 || J >= o.ny || I < 0 || I >= o.nx || (std::abs(d) != s && std::abs(t) != s)) continue;
			c = o.cell[(I * o.ny + J) * o.nz + k];
			if (c >= 0) { j = J; i = I; }
		}
	}
	Bind b = o.cn[c < 0 ? 0 : c];
	R u = clamp(r.x / o.cs.x - i, -1, 2), v = clamp(r.y / o.cs.y - j, -1, 2), w = clamp(r.z / o.cs.z - k, -1, 2);
	for (int s = 0; s < 8; s++) b.w[s] = ((s & 1) ? u : 1 - u) * ((s & 2) ? v : 1 - v) * ((s & 4) ? w : 1 - w);
	return b;
}

// Repère de l'habitacle par ajustement de forme (extraction de rotation itérative), vitesse et inertie d'ensemble.
void World::frame(Body &o, int iter) const {
	V cp, cq, mv; R s = 0;
	for (const Node &n : o.n) { cp += n.p * n.w; cq += n.q * n.w; s += n.w; }
	cp = cp * (1 / s); cq = cq * (1 / s);
	M A; A.c[0] = A.c[1] = A.c[2] = V();
	V L, P, C; R I[6] = {0, 0, 0, 0, 0, 0};
	for (const Node &n : o.n) {
		V p = n.p - cp, q = n.q - cq;
		for (int k = 0; k < 3; k++) A.c[k] += p * (n.w * q[k]);
		P += n.v * n.m; C += n.p * n.m;
	}
	C = C * (1 / o.mass); P = P * (1 / o.mass);
	for (const Node &n : o.n) {
		V r = n.p - C;
		L += r.cross(n.v - P) * n.m;
		I[0] += n.m * (r.y * r.y + r.z * r.z); I[1] += n.m * (r.x * r.x + r.z * r.z); I[2] += n.m * (r.x * r.x + r.y * r.y);
		I[3] -= n.m * r.x * r.y; I[4] -= n.m * r.x * r.z; I[5] -= n.m * r.y * r.z;
	}
	for (int it = 0; it < iter; it++) {
		V w; R d = 0;
		for (int k = 0; k < 3; k++) { w += o.rot.c[k].cross(A.c[k]); d += o.rot.c[k].dot(A.c[k]); }
		w = w * (1 / (std::fabs(d) + 1e-9));
		if (w.len2() < 1e-18) break;
		o.rot = soft::rot(w) * o.rot;
	}
	o.rot.c[0] = o.rot.c[0].unit();
	o.rot.c[2] = o.rot.c[0].cross(o.rot.c[1]).unit();
	o.rot.c[1] = o.rot.c[2].cross(o.rot.c[0]);
	o.c = cp - o.rot * cq;
	M T; T.c[0] = V(I[0], I[3], I[4]); T.c[1] = V(I[3], I[1], I[5]); T.c[2] = V(I[4], I[5], I[2]);
	inverse(T, o.iinv);
	o.om = o.iinv * L; o.vel = P;
	V a(1e9, 1e9, 1e9), z(-1e9, -1e9, -1e9);
	for (const Node &n : o.n) for (int k = 0; k < 3; k++) { a[k] = std::min(a[k], n.p[k]); z[k] = std::max(z[k], n.p[k]); }
	o.alo = a; o.ahi = z;
}

void World::place(Body &o, const M &r, const V &p, const V &v) {
	for (Node &n : o.n) { n.p = p + r * n.q; n.v = v; n.f = V(); }
	o.rot = r;
	frame(o, 5);
	for (Wheel &w : o.w) { w.p = p + r * w.rest; w.v = v; w.w = -(r.c[0].dot(v)) / w.radius; w.off = false; w.bend = V(); }
	o.sleep = false; o.still = 0;
}

void World::beams(Body &o, R dt) {
	(void)dt;
	for (Beam &e : o.e) {
		Node &a = o.n[e.a], &b = o.n[e.b];
		V d = b.p - a.p;
		R l = std::sqrt(d.len2()) + 1e-12;
		d = d * (1 / l);
		R el = e.k * (l - e.len);
		// écoulement plastique : la longueur au repos suit dès que la limite est atteinte
		R c = e.len / e.len0;
		R lim = e.fy;
		if (el < 0) { if (c < 0.55) lim *= 1 + (0.55 - c) * 28; }
		else lim *= 1.35 + (c > 1.1 ? (c - 1.1) * 14 : 0);
		if (std::fabs(el) > lim) {
			R t = el > 0 ? lim : -lim;
			R nl = l - t / e.k;
			R w = std::fabs(nl - e.len) / e.len0;
			a.strain += w * 0.12; b.strain += w * 0.12; o.plastic += w; o.dirty += w;
			e.len = nl; el = t;
		}
		V f = d * (el + e.d * d.dot(b.v - a.v));
		a.f += f; b.f -= f;
	}
}

bool World::hit_box(const Box &x, const V &p, R rad, V &n, R &pen) const {
	V l = x.r.t(p - x.c);
	V d(std::fabs(l.x) - x.h.x, std::fabs(l.y) - x.h.y, std::fabs(l.z) - x.h.z);
	if (d.x > rad || d.y > rad || d.z > rad) return false;
	if (d.x <= 0 && d.y <= 0 && d.z <= 0) {
		int k = d.x > d.y ? (d.x > d.z ? 0 : 2) : (d.y > d.z ? 1 : 2);
		n = x.r.c[k] * (l[k] > 0 ? 1.0 : -1.0); pen = rad - d[k];
		return true;
	}
	V q(std::max(d.x, 0.0) * (l.x > 0 ? 1 : -1), std::max(d.y, 0.0) * (l.y > 0 ? 1 : -1), std::max(d.z, 0.0) * (l.z > 0 ? 1 : -1));
	R t = q.len();
	if (t >= rad) return false;
	n = x.r * (q * (1 / t)); pen = rad - t;
	return true;
}

static inline V contact_force(const V &v, const V &n, R pen, R k, R c, R mu) {
	R vn = v.dot(n);
	// la tôle rend peu : la force chute dès que les surfaces s'écartent
	R f = k * pen * (1 - 0.75 * clamp(vn * 2.0, 0, 1)) - c * vn;
	if (f <= 0) return V();
	V t = v - n * vn;
	R s = t.len();
	return n * f - t * (mu * f / (s + 0.12));
}

static inline R hash(int x, int z, int k) {
	uint32_t a = (uint32_t)x * 374761393u + (uint32_t)z * 668265263u + (uint32_t)k * 2147483647u;
	a = (a ^ (a >> 13)) * 1274126177u;
	return ((a ^ (a >> 16)) & 0xffff) / 32767.5 - 1.0;
}
static R noise(R x, R z, int k) {
	R fx = std::floor(x), fz = std::floor(z), u = x - fx, v = z - fz;
	int i = (int)fx, j = (int)fz;
	u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v);
	return (hash(i, j, k) * (1 - u) + hash(i + 1, j, k) * u) * (1 - v) + (hash(i, j + 1, k) * (1 - u) + hash(i + 1, j + 1, k) * u) * v;
}
// l'amplitude croît avec la longueur d'onde, comme sur un relevé de route (ISO 8608, entre les classes A et B)
R bumps(R x, R z) {
	return 0.0060 * noise(x / 9.0, z / 9.0, 1) + 0.0030 * noise(x / 3.1, z / 3.1, 2) + 0.0013 * noise(x / 1.1, z / 1.1, 3) + 0.0006 * noise(x / 0.42, z / 0.42, 4);
}

// Neuf nombres par segment : a (x, z, altitude), b, demi-largeur, demi-chaussée, genre.
void Land::bridge(const float *d, size_t n) {
	deck.clear(); cell.clear();
	for (size_t i = 0; i + 8 < n; i += 9) {
		Deck q{d[i], d[i + 1], d[i + 2], d[i + 3], d[i + 4], d[i + 5], d[i + 6], d[i + 7], (int)d[i + 8]};
		const int id = (int)deck.size(); deck.push_back(q);
		const R m = q.hw + 1.5;
		for (R x = std::floor((std::min(q.ax, q.bx) - m) / 40) * 40; x <= std::max(q.ax, q.bx) + m; x += 40)
			for (R z = std::floor((std::min(q.az, q.bz) - m) / 40) * 40; z <= std::max(q.az, q.bz) + m; z += 40) cell[key(x + 1, z + 1)].push_back(id);
	}
}

R Land::at(R x, R z, V *n, R ref) const {
	if (n) *n = V(0, 1, 0);
	if (!on()) return 0;
	R u = (x - x0) / step, v = (z - z0) / step;
	u = clamp(u, 1.0, nx - 2.001); v = clamp(v, 1.0, nz - 2.001);
	int i = (int)std::floor(u + 0.5), j = (int)std::floor(v + 0.5);
	i = std::min(std::max(i, 1), nx - 2); j = std::min(std::max(j, 1), nz - 2);
	R a = u - i, b = v - j;
	R wa[3] = {0.5 * (0.5 - a) * (0.5 - a), 0.75 - a * a, 0.5 * (0.5 + a) * (0.5 + a)}, wb[3] = {0.5 * (0.5 - b) * (0.5 - b), 0.75 - b * b, 0.5 * (0.5 + b) * (0.5 + b)};
	R da[3] = {a - 0.5, -2 * a, a + 0.5}, db[3] = {b - 0.5, -2 * b, b + 0.5};
	R s = 0, gx = 0, gz = 0;
	for (int q = 0; q < 3; q++) for (int p = 0; p < 3; p++) {
		R y = h[(size_t)(j + q - 1) * nx + i + p - 1];
		s += y * wa[p] * wb[q]; gx += y * da[p] * wb[q]; gz += y * wa[p] * db[q];
	}
	if (n) *n = V(-gx / step, 1, -gz / step).unit();
	if (ref > -1e8 && !deck.empty()) {
		auto it = cell.find(key(x, z));
		if (it != cell.end()) for (int id : it->second) {
			const Deck &q = deck[id];
			const R dx = q.bx - q.ax, dz = q.bz - q.az, l2 = std::max(dx * dx + dz * dz, 1e-4), l = std::sqrt(l2);
			const R t = ((x - q.ax) * dx + (z - q.az) * dz) / l2, e = 0.35 / l;
			if (t < -e || t > 1 + e || std::fabs((x - q.ax) * dz - (z - q.az) * dx) / l > q.hw + 0.5) continue;
			const R y = q.ay + (q.by - q.ay) * t;
			if (y > ref + 0.9 || y <= s) continue;
			s = y; if (n) { const R k = (q.by - q.ay) / l2; *n = V(-dx * k, 1, -dz * k).unit(); }
		}
	}
	return s;
}

void World::contacts(Body &o, R dt) {
	const R mk = o.mass / std::max<size_t>(o.pts.size(), 1);
	const R k = 1.5e5 * std::max(mk, 2.0), c = 420.0 * std::max(mk, 2.0);
	const R here = land.at(o.c.x, o.c.z, nullptr, o.c.y);
	const bool low = o.alo.y < here + (land.on() ? 0.9 : 0.12);
	for (Point &q : o.pts) {
		q.p = blend(o, q.b, &Node::p);
		V gn(0, 1, 0);
		const R gy = !land.on() ? 0.0 : (low && q.p.y < here + 0.9 ? land.at(q.p.x, q.p.z, &gn, q.p.y) : -1e9);
		const bool gr = low && q.p.y < gy;
		if (!gr && o.near_box.empty()) continue;
		V f; bool any = false;
		V nn; R pen;
		if (gr) { V v = blend(o, q.b, &Node::v); f += contact_force(v, gn, gy - q.p.y, k, c, 0.45); any = true; }
		for (int i : o.near_box) {
			const Box &x = box[i];
			if (!hit_box(x, q.p, 0.02, nn, pen)) continue;
			V v = blend(o, q.b, &Node::v) - x.v;
			f += contact_force(v, nn, std::min(pen, 0.12), k, c, x.mu); any = true;
		}
		if (any && f.len2() > 0) {
			spread(o, q.b, f);
			o.push += f * dt; R w = f.len(); o.push_p += q.p * w; o.push_w += w;
		}
	}
}

void World::wheels(Body &o, R dt, V &tq) {
	const M &r = o.rot;
	for (size_t i = 0; i < o.w.size(); i++) {
		Wheel &w = o.w[i];
		V f(0, -g * w.m, 0), ax, up = r.c[1];
		V m0 = blend(o, w.mount, &Node::p), mv = blend(o, w.mount, &Node::v);
		R side = w.rest.z > 0 ? 1.0 : -1.0;
		if (!w.off) {
			// l'axe suit la structure locale : pincement et carrossage apparaissent quand la caisse plie
			V in = (m0 - blend(o, w.inner, &Node::p)).unit();
			V in0 = r * w.inner_dir;
			V dv0 = in - in0; R fl = dv0.len();                            // jeu élastique ignoré
			dv0 = dv0 * (fl > 0.03 ? (fl - 0.03) / fl : 0.0);
			ax = (r.c[2] * side + dv0 + r * V(w.bend.x * side * 0.9, w.bend.y * 0.5, 0)).unit();
			ax = ax * side;
			R st = w.steer;
			if (st != 0) { ax = soft::rot(up * st) * ax; }
			V d = w.p - m0, dv = w.v - mv;
			V l = r.t(d) - w.bend, lv = r.t(dv);
			// verticale : ressort, amortisseur, butées ; horizontale : bras et silentblocs
			R comp = l.y; w.comp = comp;
			R fy = -w.k * comp - w.c * lv.y * (lv.y > 0 ? 0.75 : 1.25);
			R over = std::fabs(comp) - w.travel;
			if (over > 0) fy -= (comp > 0 ? 1 : -1) * over * 4.5e5 * (comp * lv.y < 0 ? 0.25 : 1.0);     // la butée absorbe et rend peu
			size_t mate = i ^ 1;
			if (mate < o.w.size() && !o.w[mate].off) fy -= w.bar * (comp - o.w[mate].comp);
			fy = clamp(fy, -9e4, 9e4);
			const R kh = 9.0e5, ch = 5200;
			R fx = -kh * l.x - ch * lv.x, fz = -kh * l.z - ch * lv.z;
			R h = std::sqrt(fx * fx + fz * fz), lim = 30.0 * o.mass;
			if (h > lim) {
				R s = lim / h;
				R ex = (1 - s) * h / kh;
				w.bend.x += l.x * std::min(1.0, ex / (std::hypot(l.x, l.z) + 1e-9)); w.bend.z += l.z * std::min(1.0, ex / (std::hypot(l.x, l.z) + 1e-9));
				fx *= s; fz *= s; o.plastic += ex;
			}
			if (over > 0.05) { w.bend.y += (comp > 0 ? 1 : -1) * (over - 0.05) * 0.5; }
			V F = r * V(fx, fy, fz);
			f += F; spread(o, w.mount, -F);
			if (std::hypot(w.bend.x, w.bend.z) > 0.20 || std::fabs(w.bend.y) > 0.15) { w.off = true; w.spin = w.w; }
		} else {
			ax = w.axle.len2() > 0.5 ? w.axle : r.c[2];
			w.torque = 0; w.brake = 0;
			// roue libre : l'axe tombe peu à peu, elle finit à plat
			ax = (ax + V(0, 1, 0) * (dt * 0.5)).unit();
		}
		w.axle = ax; w.up = up;
		// pneu contre le sol et les obstacles : disque de rayon R et de demi-largeur l
		w.contact = false; w.fz = 0;
		R t_road = 0, slope = 0, worst = 0;
		w.slip = 0; w.alpha = 0; w.mz = 0; w.vs = 0;
		R power = 0;
		auto touch = [&](const V &n, R dist, const V &vs, R mu, bool road) {
			R na = n.dot(ax), np = std::sqrt(std::max(0.0, 1 - na * na));
			R reach = w.radius * np + w.width * 0.5 * std::fabs(na);
			R pen = reach - dist;
			if (pen <= 0) return;
			V v = w.v - vs;
			R vn = v.dot(n);
			const bool wall = std::fabs(n.y) < 0.35;
			R fz = std::max(0.0, w.kt * pen * (1 + pen * 9) - (wall ? 3500.0 : 900.0 + std::min(pen, 0.12) * 5.0e4) * vn);
			fz = std::min(fz, wall ? 5.5e4 : 1.6e5);
			if (np < 0.35) { f += contact_force(v, n, pen, w.kt, 900, 0.5); return; }
			V tl = ax.cross(n).unit(), tt = n.cross(tl);                  // tl : sens de roulement vers l'avant
			if (tl.dot(r.c[0]) > 0 && !w.off) tl = -tl;
			R vl = v.dot(tl), vt = v.dot(tt), den = std::max(std::fabs(vl), 3.0);
			R s = (w.w * w.radius - vl) / den, al = std::atan2(vt, std::max(std::fabs(vl), 2.5));
			// la dérive ne s'installe qu'après une fraction de tour : la carcasse doit d'abord se tordre
			if (road) { w.lag += (al - w.lag) * std::min(1.0, dt * (std::fabs(vl) + 4.0) / 0.42); al = w.lag; }
			// un pneu chargé adhère proportionnellement moins ; froid ou surchauffé, il perd aussi du grip
			const R ld = clamp(fz / w.fz0, 0.0, 4.0), dT = (w.temp - w.t_opt) / 75.0;
			R muz = mu * w.mu * w.grip * (road ? ground_mu * w.smu : 0.8) * (1.085 - 0.085 * ld) * std::max(0.62, 1.02 - 0.22 * dT * dT);
			R pk = std::max(muz, 0.05) * fz;
			// rigidités : elles plafonnent quand la charge monte
			const R st = 1.55 / (0.55 + ld);
			R sx = 13.0 * s * st, sy = 12.5 * std::tan(clamp(al, -1.3, 1.3)) * st + 0.9 * na * ax.dot(tt);          // le carrossage pousse du côté où la roue penche
			if (w.lock) { R sp = std::hypot(vl, vt) + 0.3; sx = -13.0 * vl / sp; sy = 13.0 * vt / sp; }
			// glissement combiné : l'effort total est partagé selon la direction du glissement
			R rho = std::sqrt(sx * sx + sy * sy) + 1e-9;
			R F0 = pk * std::sin(1.47 * std::atan(rho)) / rho;
			R fl = F0 * sx * 1.06, ft = -F0 * sy * w.lat;                             // un peu plus d'adhérence en long qu'en travers
			// chasse du pneu : elle s'effondre à l'approche de la limite, le volant s'allège
			w.mz += ft * std::max(0.0, 0.040 * (1 - rho / 3.2));
			R slide = std::hypot(w.w * w.radius - vl, vt);
			power += std::hypot(fl, ft) * slide; w.vs = std::max(w.vs, slide * std::min(1.0, rho / 1.6));
			V F = n * fz + tl * fl + tt * ft;
			f += F;
			V arm = n * -(w.radius - pen * 0.5);
			tq += arm.cross(tl * fl + tt * ft);
			t_road += fl * w.radius;
			slope += pk * 13.0 * st * 1.47 / (1 + rho * rho) * w.radius / den;
			if (fz > worst) { worst = fz; w.slip = s; w.alpha = al; }
			w.fz += fz; w.contact = true;
		};
		V gn; R gy = land.at(w.p.x, w.p.z, &gn, w.p.y);
		if (w.p.y - gy < w.radius * 1.4) {
			R b = 0;
			if (uneven > 0) {
				b = bumps(w.p.x, w.p.z) * uneven * w.rough;
				// vibreur : crans tous les 45 cm, montés sur un bourrelet
				if (w.kerb > 0) b += w.kerb * (0.7 + 0.3 * std::sin((w.p.x + w.p.z * 0.6) * 14.0));
			}
			touch(gn, (w.p.y - gy) * gn.y - b, V(), 1.0, true);
			if (w.drag > 0 && w.fz > 0) f -= w.v * (w.drag * w.fz / (w.v.len() + 1.0));
		}
		// température de la bande de roulement : chauffée par le glissement et le roulage, refroidie par l'air et le sol
		{
			R sp = w.v.len();
			w.heat = power;
			w.temp += dt * (power * 0.55 / 5200.0 + sp * w.fz * 4.0e-7 - (w.temp - 24.0) * (0.0035 + 0.00075 * sp));
			w.temp = clamp(w.temp, 5.0, 320.0);
		}
		for (int j : o.near_box) {
			const Box &x = box[j];
			V n; R pen;
			if (hit_box(x, w.p, w.radius * 1.05, n, pen)) touch(n, w.radius * 1.05 - pen, x.v, 1.0, n.y > 0.6);
		}
		// rotation de la roue, intégrée implicitement pour rester stable à l'arrêt
		w.slope = slope;
		R J = w.inertia + slope * w.radius * dt;
		R nw = w.w + (w.torque - t_road) * dt / J;
		if (w.brake > 0) {
			R vl = -(w.v.dot(r.c[0]));
			// antiblocage : la pression est relâchée quand la roue décroche, puis remonte ; une dizaine de cycles par seconde
			if (w.abs && vl > 1.8) {
				if (w.slip < -0.165) w.abs_on = true; else if (w.slip > -0.115) w.abs_on = false;
				w.bleed = clamp(w.bleed + (w.abs_on ? -11.0 : 13.0) * dt, 0.15, 1.0);
			} else { w.bleed = 1; w.abs_on = false; }
			R dw = w.brake * w.bleed * dt / J;
			nw = nw > 0 ? std::max(nw - dw, 0.0) : std::min(nw + dw, 0.0);
		} else { w.bleed = 1; w.abs_on = false; }
		if (w.lock) nw = 0;
		w.w = clamp(nw, -600, 600);
		w.spin += w.w * dt;
		w.v += f * (dt / w.m);
		w.p += w.v * dt;
		// moyeu trop loin (pas extrême) : on ne laisse pas la roue traverser le sol
		if (w.p.y < gy + 0.03) { w.p.y = gy + 0.03; if (w.v.y < 0) w.v.y = 0; }
	}
}

void World::broad() {
	const int nb = (int)box.size();
	for (Body &o : b) {
		o.near_box.clear();
		V c = (o.alo + o.ahi) * 0.5, h = (o.ahi - o.alo) * 0.5 + V(0.6, 0.6, 0.6);
		for (int i = 0; i < nb; i++) {
			const Box &x = box[i];
			if (!x.on) continue;
			V d = x.c - c;
			bool ok = true;
			for (int k = 0; k < 3 && ok; k++) {
				R e = std::fabs(x.r.c[0][k]) * x.h.x + std::fabs(x.r.c[1][k]) * x.h.y + std::fabs(x.r.c[2][k]) * x.h.z;
				ok = std::fabs(d[k]) < e + h[k];
			}
			if (ok) o.near_box.push_back(i);
		}
		if (o.sleep) for (int i : o.near_box) if (box[i].v.len2() > 0) o.sleep = false;
	}
	pnear.clear();
	for (size_t a = 0; a < b.size(); a++) for (size_t k = 0; k < b[a].pan.size(); k++) {
		Panel &p = b[a].pan[k];
		if (p.state == 0) continue;
		if (!p.sleep) {
			p.near_box.clear();
			for (int i = 0; i < nb; i++) { V n; R pen; if (box[i].on && hit_box(box[i], p.p, 1.6, n, pen)) p.near_box.push_back(i); }
		}
		if (p.state != 2) continue;
		for (size_t j = 0; j < b.size(); j++) {
			Body &q = b[j];
			if ((p.sleep && q.sleep) || (j == a && p.t < 0.35)) continue;
			bool ok = true;
			for (int c = 0; c < 3; c++) ok = ok && p.p[c] > q.alo[c] - 1.0 && p.p[c] < q.ahi[c] + 1.0;
			if (!ok) continue;
			for (size_t i = 0; i < q.pts.size(); i++) {
				const V at = blend(q, q.pts[i].b, &Node::p), l = p.rot.t(at - p.p);
				if (l.len2() > 1.7) continue;
				for (const V &c : p.q) if ((l - c).len2() < 0.09) { pnear.push_back({(int)a, (int)k, (int)j, (int)i}); break; }
			}
		}
	}
	// voiture contre voiture : couples de points voisins, renouvelés tous les quelques pas
	pairs.clear();
	const R mar = 0.34;
	for (size_t i = 0; i < b.size(); i++) for (size_t j = i + 1; j < b.size(); j++) {
		Body &p = b[i], &q = b[j];
		if (p.sleep && q.sleep) continue;
		V lo, hi; bool ok = true;
		for (int k = 0; k < 3; k++) { lo[k] = std::max(p.alo[k], q.alo[k]) - 0.25; hi[k] = std::min(p.ahi[k], q.ahi[k]) + 0.25; if (lo[k] > hi[k]) ok = false; }
		if (!ok) continue;
		p.sleep = q.sleep = false;
		auto inside = [&](const V &v) { return v.x > lo.x && v.y > lo.y && v.z > lo.z && v.x < hi.x && v.y < hi.y && v.z < hi.z; };
		std::vector<int> A, B;
		for (size_t s = 0; s < p.pts.size(); s++) { p.pts[s].p = blend(p, p.pts[s].b, &Node::p); if (inside(p.pts[s].p)) A.push_back((int)s); }
		for (size_t s = 0; s < q.pts.size(); s++) { q.pts[s].p = blend(q, q.pts[s].b, &Node::p); if (inside(q.pts[s].p)) B.push_back((int)s); }
		for (int s : A) for (int t : B) if ((p.pts[s].p - q.pts[t].p).len2() < mar * mar) pairs.push_back({(int)i, (int)j, s, t});
	}
}

// Ouvrants -----------------------------------------------------------------
V moved(const Body &o, const Bind &b) {                    // déplacement d'un point par rapport au neuf, repère voiture
	V r;
	for (int i = 0; i < 8; i++) r += (o.local(o.n[b.n[i]].p) - o.n[b.n[i]].q) * b.w[i];
	return r;
}

void World::loosen(Body &o, Panel &p, int state) {
	if (p.state == 0) {
		const V d0 = moved(o, p.bh[0]), d1 = moved(o, p.bh[1]), dl = moved(o, p.bl);
		p.rot = o.rot; p.p = o.c + o.rot * p.cm;
		p.ha[0] = p.H[0] + d0 - p.cm; p.ha[1] = p.H[1] + d1 - p.cm; p.la = p.L + dl - p.cm;
		const V r = p.p - (o.c + o.rot * o.com0);
		p.om = o.om; p.v = o.vel + o.om.cross(r);
		// tôle pliée : l'ouvrant ne se referme plus, d'autant moins que la structure a bougé
		p.rest = clamp((dl - (d0 + d1) * 0.5).len() * 2.0, 0.0, 0.85);
		// la tôle comprimée se détend : l'ouvrant s'entrebâille franchement
		const V axis = (p.H[1] - p.H[0]).unit();
		const V arm = p.L - (p.H[0] + p.H[1]) * 0.5;
		R sg = axis.cross(arm).dot(p.out) > 0 ? 1 : -1;
		const V w = o.rot * axis * (sg * 1.6);
		p.om += w; p.v += w.cross(o.rot * (p.cm - (p.H[0] + p.H[1]) * 0.5));
	}
	if (state == 2 && p.state < 2) p.v += o.rot * p.out * 0.6;
	p.state = state; p.t = 0; p.still = 0; p.sleep = false;
	o.dirty = 1;
}

void World::latches(Body &o) {
	if (o.sleep) return;
	const R a = std::min(o.acc.len(), 900.0);
	for (Panel &p : o.pan) {
		if (p.state != 0) continue;
		const V d0 = moved(o, p.bh[0]), d1 = moved(o, p.bh[1]), dl = moved(o, p.bl);
		const R shift = (dl - (d0 + d1) * 0.5).len(), twist = (d0 - d1).len();
		const R pull = p.mass * a / p.f_latch;
		if (shift / p.gap + pull > 1) {
			const R tear = twist / 0.16 + shift / (p.gap * 6.5) + p.mass * a / (p.f_hinge * 2.2);
			loosen(o, p, tear > 1 ? 2 : 1);
		}
	}
}

void World::panels(Body &o, R dt) {
	for (Panel &p : o.pan) {
		if (p.state == 0 || p.sleep) continue;
		p.t += dt;
		V f(0, -g * p.mass, 0), tq;
		auto push = [&](const V &arm, const V &F) { f += F; tq += arm.cross(F); };
		if (p.state == 1) {
			R worst = 0;
			for (int i = 0; i < 2; i++) {
				const V arm = p.rot * p.ha[i], at = blend(o, p.bh[i], &Node::p), av = blend(o, p.bh[i], &Node::v);
				const V d = p.p + arm - at, dv = p.v + p.om.cross(arm) - av;
				V F = d * -2.0e5 - dv * 900.0;
				worst = std::max(worst, d.len());
				const R l = F.len();
				if (l > 3e4) F = F * (3e4 / l);
				push(arm, F); spread(o, p.bh[i], -F);
			}
			// butée de fermeture (la serrure ne retient plus) et butée d'ouverture
			const V mid = (p.ha[0] + p.ha[1]) * 0.5, axis = (p.ha[1] - p.ha[0]).unit();
			const V a0 = p.la - mid, now = o.rot.t(p.rot * a0);
			const V side = axis.cross(a0).unit();
			const R sg = side.dot(p.out) > 0 ? 1.0 : -1.0;
			const R ang = std::atan2(now.dot(side) * sg, now.dot(a0.unit()));
			const R w = (p.om - o.om).dot(o.rot * axis) * sg;
			R m = 0;
			const R Ih = p.mass * a0.len2() * 0.33;
			if (ang < p.rest) m = Ih * ((p.rest - ang) * (ang < 0 ? 9000 : 420) - w * (ang < 0 ? 60 : 14));
			else if (ang > p.open) m = Ih * (-(ang - p.open) * 3500 - w * 22);
			else m = -Ih * w * 0.8;
			m = clamp(m, -2500, 2500);
			tq += o.rot * axis * (m * sg);
			if (worst * 2.0e5 > p.f_hinge || (ang > p.open + 0.55)) loosen(o, p, 2);
		}
		// l'air : prise au vent d'une plaque
		const V n = p.rot * p.out;
		const R vn = p.v.dot(n);
		V air = n * (-0.72 * p.area * vn * std::fabs(vn));
		if (p.state == 1) { const V fw = o.vel - n * o.vel.dot(n); air += n * (0.20 * p.area * fw.len2()); }
		f += air;
		tq -= p.om * (0.05 * p.mass * p.area * (1 + p.om.len() * 0.12));
		const R pk = 4.0e4, pc = 170;
		for (const V &q : p.q) {
			const V arm = p.rot * q, at = p.p + arm;
			{ V gn; R gy = land.at(at.x, at.z, &gn, at.y); if (at.y < gy) push(arm, contact_force(p.v + p.om.cross(arm), gn, gy - at.y, pk, pc, 0.42)); }
			for (int i : p.near_box) { V nn; R pen; if (hit_box(box[i], at, 0.015, nn, pen)) push(arm, contact_force(p.v + p.om.cross(arm) - box[i].v, nn, std::min(pen, 0.10), pk, pc, box[i].mu)); }
		}
		p.v += f * (dt / p.mass);
		const V L = p.rot.t(tq), wl = p.rot.t(p.om);
		const V gy(wl.y * wl.z * (p.I.z - p.I.y), wl.z * wl.x * (p.I.x - p.I.z), wl.x * wl.y * (p.I.y - p.I.x));
		V al((L.x - gy.x) / p.I.x, (L.y - gy.y) / p.I.y, (L.z - gy.z) / p.I.z);
		p.om += p.rot * al * dt;
		R w2 = p.om.len(); if (w2 > 45) p.om = p.om * (45 / w2);
		R s2 = p.v.len(); if (s2 > 90) p.v = p.v * (90 / s2);
		p.p += p.v * dt;
		p.rot = soft::rot(p.om * dt) * p.rot;
		if (p.state == 2 && p.t > 0.8 && p.v.len2() < 0.004 && p.om.len2() < 0.03) { p.still += dt; if (p.still > 0.5) { p.sleep = true; p.v = p.om = V(); } }
		else p.still = 0;
	}
}

// Ouvrant libre contre les voitures, la sienne comprise.
void World::touch_panels(R dt) {
	(void)dt;
	for (const PNear &q : pnear) {
		Panel &p = b[q.a].pan[q.k];
		Body &o = b[q.b];
		Point &s = o.pts[q.i];
		const V at = blend(o, s.b, &Node::p);
		// distance du point au plan de l'ouvrant, dans son rectangle
		const V l = p.rot.t(at - p.p);
		R d = l.dot(p.out);
		const V fl = l - p.out * d;
		R best = 1e9; V arm;
		for (const V &c : p.q) { V e = l - c; R k = e.len2(); if (k < best) { best = k; arm = c; } }
		if (best > 0.05) continue;
		(void)fl;
		V n = at - (p.p + p.rot * arm); R len = n.len();
		if (len > 0.13 || len < 1e-6) continue;
		n = n * (1 / len);
		arm = p.rot * arm;
		V f = contact_force(blend(o, s.b, &Node::v) - (p.v + p.om.cross(arm)), n, 0.13 - len, 3.0e4, 120, 0.4);
		spread(o, s.b, f);
		p.v -= f * (dt / p.mass);
		const V L = p.rot.t(arm.cross(-f));
		p.om += p.rot * V(L.x / p.I.x, L.y / p.I.y, L.z / p.I.z) * dt;
		p.sleep = false; p.still = 0;
	}
}

void World::body(Body &o, R dt) {
	panels(o, dt);
	if (o.sleep) return;
	{
		V tq;
		beams(o, dt);
		contacts(o, dt);
		wheels(o, dt, tq);
		tq += o.rot.c[1] * o.extra_yaw;
		// efforts d'ensemble : pesanteur, traînée, appui, couples des roues répartis comme sur un solide
		V al = o.iinv * tq;
		R sp = o.vel.len();
		V a = V(0, -g, 0) - o.vel * (o.drag * sp / o.mass);
		V cg = o.c + o.rot * o.com0;
		if (o.down_f + o.down_r > 0) a -= o.rot.c[1] * ((o.down_f + o.down_r) * sp * sp / o.mass);
		const R damp = 1 - 0.25 * dt;
		for (Node &n : o.n) {
			n.v += (n.f * n.im + a + al.cross(n.p - cg)) * dt;
			// amortit seulement ce qui s'écarte du mouvement d'ensemble
			V rig = o.vel + o.om.cross(n.p - cg);
			n.v = rig + (n.v - rig) * damp;
			R s2 = n.v.len2();
			if (s2 > 22500) n.v = n.v * (150 / std::sqrt(s2));
			n.p += n.v * dt;
			n.f = V();
		}
	}
}

void World::touch_pairs(R dt) {
	for (const Pair &q : pairs) {
		Body &p = b[q.a], &o = b[q.b];
		Point &s = p.pts[q.i], &t = o.pts[q.j];
		V ps = blend(p, s.b, &Node::p), pt = blend(o, t.b, &Node::p);
		V d = ps - pt; R l = d.len();
		const R rad = 0.19;
		if (l > rad || l < 1e-6) continue;
		V n = d * (1 / l);
		R mk = std::max(2.0, std::min(p.mass / p.pts.size(), o.mass / o.pts.size()));
		V f = contact_force(blend(p, s.b, &Node::v) - blend(o, t.b, &Node::v), n, rad - l, 0.6e5 * mk, 90 * mk, 0.35);
		spread(p, s.b, f); spread(o, t.b, -f);
		R w = f.len();
		p.push += f * dt; p.push_p += ps * w; p.push_w += w;
		o.push -= f * dt; o.push_p += pt * w; o.push_w += w;
	}
}

void World::step(R dt) {
	int k = std::max(1, (int)std::lround(dt / sub));
	R h = dt / k;
	for (Body &o : b) for (const Wheel &q : o.w) if (std::fabs(q.torque) > 1) o.sleep = false;
	for (Body &o : b) { o.push = V(); o.push_p = V(); o.push_w = 0; }
	std::vector<V> v0;
	for (Body &o : b) v0.push_back(o.vel);
	// une voiture par cœur : les sous-pas sont synchronisés, le résultat ne dépend pas du nombre de cœurs
	int awake = 0;
	for (Body &o : b) awake += !o.sleep;
	const int hw = cores > 0 ? cores : std::max(1, (int)std::thread::hardware_concurrency() - 1);
	const int T = std::max(1, std::min(std::min(awake, hw), 6));
	std::atomic<int> go(0), done(0);
	auto share = [&](int t, int i) {
		int c = 0;
		for (Body &o : b) {
			if (o.sleep) continue;
			if (c++ % T != t) continue;
			if (i % 3 == 0) frame(o, 2);
			body(o, h);
		}
	};
	auto wait = [](std::atomic<int> &a, int v) { for (int s = 0; a.load(std::memory_order_acquire) < v; s++) if (s > 400) std::this_thread::yield(); };
	std::vector<std::thread> th;
	for (int t = 1; t < T; t++) th.emplace_back([&, t] {
		for (int i = 0; i < k; i++) { wait(go, i + 1); share(t, i); done.fetch_add(1, std::memory_order_acq_rel); }
	});
	for (int i = 0; i < k; i++) {
		if (i % 6 == 0) broad();
		go.store(i + 1, std::memory_order_release);
		share(0, i);
		wait(done, (i + 1) * (T - 1));
		touch_pairs(h);
		touch_panels(h);
		for (Body &o : b) if (o.sleep) panels(o, h);
	}
	for (std::thread &x : th) x.join();
	for (size_t i = 0; i < b.size(); i++) {
		Body &o = b[i];
		if (o.sleep) { o.acc = V(); continue; }
		frame(o, 2);
		o.acc = (o.vel - v0[i]) * (1 / dt);
		latches(o);
		R j = o.push.len() / o.mass;
		if (j > 0.05 && o.push_w > 0) {
			Hit x; x.p = o.push_p * (1 / o.push_w); x.n = o.push.unit(); x.j = j; o.hits.push_back(x);
			if (o.hits.size() > 64) o.hits.erase(o.hits.begin());
		}
		// une voiture posée et immobile s'endort : elle ne coûte plus rien jusqu'au prochain choc
		bool drv = false;
		for (const Wheel &w : o.w) if (std::fabs(w.torque) > 1) drv = true;
		if (o.prop && o.vel.len2() < 0.0009 && o.om.len2() < 0.0009 && !drv) o.still += dt; else o.still = 0;
	}
}
} // namespace soft
