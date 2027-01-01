// Synthèse sonore d'un moteur, échantillon par échantillon : pression des cylindres à l'ouverture des soupapes,
// ondes dans les tubulures, le collecteur, la ligne et le silencieux, admission, bruits du bloc et du turbo.
// Aucun enregistrement n'est joué ; le timbre a été comparé à des prises de son réelles.
#pragma once
#include <cmath>
#include <cstdint>
#include <vector>

namespace son {
struct Rng { uint32_t s = 2463534242u; float u() { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return (s >> 8) * (1.0f / 16777216.0f); } float n() { return u() * 2 - 1; } };
struct Delay {
	std::vector<float> b; int p = 0;
	void size(float n) { b.assign(n < 1 ? 1 : (int)(n + 0.5f), 0.0f); p = 0; }
	float read() const { return b[p]; }
	void write(float v) { b[p] = v; if (++p >= (int)b.size()) p = 0; }
};
struct Mode {                                  // résonateur amorti
	float a1 = 0, a2 = 0, g = 0, y1 = 0, y2 = 0;
	void set(float f, float q, float gain, float sr) { float r = std::exp(-3.14159265f * f / q / sr); a1 = 2 * r * std::cos(6.2831853f * f / sr); a2 = -r * r; g = gain * (1 - r); }
	float run(float x) { float y = g * x + a1 * y1 + a2 * y2; y2 = y1; y1 = y; return y; }
};
struct Fiche {
	int cyl = 4; float angle[16] = {0}; int bank[16] = {0}; int slot[16] = {0}; int banks = 1;
	float cc = 1600, cr = 10, hp = 120, idle = 850, redline = 6500, valves = 4;
	bool diesel = false, turbo = false, blower = false, rotary = false, ev = false, direct = false, flat = false, chain = false, pushrod = false, hybrid = false;
	uint32_t seed = 1;
};
struct Etat {                                  // commandes, lissées dans la synthèse
	float rpm = 0, load = 0, boost = 0, spool = 0, throttle = 0, cold = 0, low = 0, top = 0, turbo_noise = 0, leak = 0, open = 0, cabin = 0, volume = 1, speed = 1, starter = 0, running = 0, cut = 0, clatter = 0, assist = 0;
	float mis[16] = {0};
};
struct Moteur {
	Fiche f;
	Etat want, now;
	float sr = 48000;
	void init(const Fiche &x, float rate);
	void run(float *lr, int n);                // stéréo entrelacée
private:
	struct Cyl { float p = 0, ph = 0, last = 0, var = 1, ig = 0, turb = 0; Delay fw, bk; float lp = 0, lp2 = 0; };
	struct Line { Delay fw, bk, cfw, cbk, tfw, tbk; float lp = 0, rl = 0, tl = 0, dr = 0, hp = 0, out = 0, jl = 0, jh = 0, fl = 0; };
	Cyl c[16]; Line l[4];
	Mode block[8], head[6], intake[4], tin[3], knock[4], box[3];
	Rng r;
	double deg = 0, tph = 0, sph = 0, wph = 0, ev1 = 0;
	float gain = 1, k_flow = 300, hiss = 0, hiss2 = 0, blow = 0, prev_spool = 0, flutter = 0, pop = 0, cab1 = 0, cab2 = 0, dc = 0, dc2 = 0, fan = 0, wob = 0, ripple = 0, env = 0, agc = 1, floor = 1e-4f;
	Delay room[6]; float rl[6] = {0};
	float ex = 0, air1 = 0;
	void sample(float &L, float &R);
	void electric(float &L, float &R);
};
} // namespace son
