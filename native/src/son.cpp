#include "son.hpp"
#include <algorithm>

namespace son {
static const float TAU = 6.2831853f;
static inline float cl(float v, float a, float b) { return v < a ? a : (v > b ? b : v); }
static inline float mix(float a, float b, float t) { return a + (b - a) * t; }
static inline float soft(float x) { return x / (1 + std::fabs(x)); }

void Moteur::init(const Fiche &x, float rate) {
	f = x; sr = rate; r.s = 2463534242u ^ (x.seed * 2654435761u); if (!r.s) r.s = 1;
	const float V = std::max(0.25f, f.cc / 1000.0f / std::max(1, f.cyl));       // litres par cylindre
	const float ms = sr / 1000.0f;
	for (int i = 0; i < f.cyl; i++) {
		// longueur de tubulure : égale sur un collecteur soigné, très inégale sur un quatre à plat turbo
		float len = f.turbo ? 0.26f : (f.hp / f.cc > 0.085f ? 0.62f : 0.40f);
		float uneven = f.flat && f.turbo ? 0.75f : (f.hp / f.cc > 0.085f ? 0.05f : 0.22f);
		len += uneven * f.slot[i] * 0.33f + 0.02f * (i % 3);
		float d = len / 0.56f * ms;                                             // gaz chauds : 560 m/s
		c[i].fw.size(d); c[i].bk.size(d);
		c[i].ph = f.angle[i];
	}
	for (int b = 0; b < f.banks; b++) {
		float s = 1 + 0.045f * b;
		l[b].fw.size(1.15f * s / 0.47f * ms); l[b].bk.size(1.15f * s / 0.47f * ms);
		l[b].cfw.size(0.52f * s / 0.40f * ms); l[b].cbk.size(0.52f * s / 0.40f * ms);
		l[b].tfw.size(0.78f * s / 0.38f * ms); l[b].tbk.size(0.78f * s / 0.38f * ms);
	}
	k_flow = 330.0f * std::pow(0.45f / V, 0.33f) * (f.valves > 2.5f ? 1.25f : 1.0f);
	const float sz = std::pow(cl(f.cc / 1800.0f, 0.4f, 4.0f), -0.16f);         // un gros bloc sonne plus grave
	const float bf[8] = {330, 610, 890, 1270, 1740, 2380, 3250, 4400}, bg[8] = {0.8f, 1.0f, 1.0f, 0.95f, 0.8f, 0.7f, 0.5f, 0.32f};
	for (int i = 0; i < 8; i++) block[i].set(bf[i] * sz * (1 + 0.05f * r.n()), 7 + 2 * i * 0.5f, bg[i], sr);
	const float hf[6] = {1450, 2050, 2800, 3800, 5200, 7000};
	for (int i = 0; i < 6; i++) head[i].set(hf[i] * sz * (1 + 0.05f * r.n()), 11, 1.0f - i * 0.12f, sr);
	const float kf[4] = {190, 420, 760, 1300};
	for (int i = 0; i < 4; i++) knock[i].set(kf[i] * sz, 6, 1.0f - i * 0.2f, sr);
	const float inf[4] = {95, 235, 480, 1050};
	for (int i = 0; i < 4; i++) intake[i].set(inf[i] * std::pow(cl(f.cc / 2000.0f, 0.4f, 4.0f), -0.25f), 2.2f + i * 0.6f, 1.0f - 0.2f * i, sr);
	const float tf[3] = {720, 1450, 2600};
	for (int i = 0; i < 3; i++) tin[i].set(tf[i] * (1 + 0.06f * r.n()), 5, 1.0f, sr);
	const float bxf[3] = {118, 215, 372};
	for (int i = 0; i < 3; i++) box[i].set(bxf[i] * sz, 4, 1.0f, sr);
	const float rm[6] = {11.3f, 17.9f, 23.7f, 31.1f, 41.3f, 53.9f};
	for (int i = 0; i < 6; i++) { room[i].size(rm[i] * ms); rl[i] = 0; }
	// même niveau moyen d'un moteur à l'autre : essai à mi-régime en charge
	gain = 1; agc = 1; floor = 1e-4f;
	Etat keep = want;
	want = Etat(); want.rpm = f.ev ? 6000 : mix(f.idle, f.redline, 0.55f); want.load = 0.8f; want.throttle = 0.8f; want.running = 1; want.volume = 1; now = want;
	float s = 0; int n = (int)(sr * 0.5f), m = 0;
	for (int i = 0; i < n; i++) { float L, R; if (f.ev) electric(L, R); else sample(L, R); if (i > n / 3) { s += L * L; m++; } }
	gain = 0.20f / std::max(1e-5f, std::sqrt(s / std::max(1, m)));
	floor = std::max(1e-4f, agc * 0.06f);
	want = keep; now = Etat(); now.volume = want.volume; deg = 0;
}

void Moteur::electric(float &L, float &R) {
	float hz = now.rpm / 60.0f;
	ev1 += hz / sr; if (ev1 > 1e6) ev1 -= 1e6;
	float a = (float)std::fmod(ev1, 1.0) * TAU, t = 0.12f + 0.88f * std::fabs(now.load), v = cl(now.rpm / 9000.0f, 0, 1);
	// ordres électromagnétiques, denture du réducteur, découpage de l'onduleur
	float o = std::sin(a * 8) * 0.30f + std::sin(a * 24) * 0.42f * t + std::sin(a * 48 + 0.4f) * 0.30f * t + std::sin(a * 23) * 0.22f + std::sin(a * 46) * 0.10f;
	o *= mix(0.25f, 1.0f, v);
	sph += (8000.0 + 380.0 * std::sin(a * 4)) / sr; sph -= std::floor(sph);
	float pwm = std::sin((float)sph * TAU) * 0.035f * now.running * (0.4f + t);
	hiss += (r.n() - hiss) * 0.08f;
	float g = std::min(1.0f, now.rpm / 250.0f);
	float y = (o * g * mix(0.5f, 1.0f, t) + pwm + hiss * 0.5f * v) * gain;
	L = y; R = y * 0.96f;
}

void Moteur::sample(float &L, float &R) {
	const float dt = 1.0f / sr;
	const float firing = f.cyl * (f.rotary ? 2 : 1) / 2.0f;
	// au démarreur, chaque compression freine le vilebrequin
	float crank = now.rpm;
	if (now.starter > 0.05f && now.running < 0.5f) crank *= 1 + 0.30f * std::sin((float)deg / 720.0f * TAU * firing);
	const float step = crank * 6.0f * dt;                                       // degrés par échantillon
	deg += step; if (deg >= 720) deg -= 720;
	const float load = now.load, rpmk = cl(now.rpm / f.redline, 0, 1.2f);
	const float evo = f.diesel ? 142.0f : 134.0f, evc = 375.0f, ivo = 350.0f, ivc = 585.0f;
	float bank_in[4] = {0, 0, 0, 0}, ik = 0, bump = 0, tick = 0, slap = 0, flow = 0;
	const int per = f.rotary ? 2 : 1;
	float inp[16];
	for (int i = 0; i < f.cyl; i++) {
		Cyl &k = c[i];
		float ph = (float)deg - f.angle[i];
		if (f.rotary) ph = ph * 1.0f;
		ph = std::fmod(ph + 1440.0f, 720.0f / per) * per;
		const float was = k.last; k.last = ph;
		const bool wrap = ph < was - 200;
		if (wrap) {
			// point mort haut de combustion
			const float jit = mix(0.16f, 0.05f, cl(load * 2 + rpmk, 0, 1)) * (1 + now.cold);
			k.var = 1 + jit * r.n();
			k.ig = now.running * (1 - now.cut) * (r.u() < now.mis[i] ? 0.0f : 1.0f);
			float e = k.ig * k.var;
			if (f.diesel) bump += e * (0.85f + 0.55f * load + 0.7f * now.cold) * (0.75f + 0.5f * r.u());
			else bump += e * (0.30f + 0.55f * load) * (f.direct ? 1.25f : 1.0f) * (0.8f + 0.4f * r.u());
			slap += now.low * (0.35f + 0.65f * load) * (i == (int)(f.seed % f.cyl) ? 1.6f : 0.35f) * (0.7f + 0.6f * r.u());
			if (now.running < 0.5f) bump += 0.05f;
			if (f.direct || f.diesel) tick += (0.35f + 0.3f * r.u()) * now.running * (f.diesel ? 0.7f : 1.0f);
		}
		auto cross = [&](float a) { return was < a && ph >= a; };
		const float vt = (f.pushrod ? 1.5f : 1.0f) * (0.30f + 1.1f * rpmk) + now.top * 2.6f * (i % 3 == 0 ? 1.0f : 0.3f);
		if (cross(evc) || cross(ivc)) tick += vt * (0.7f + 0.6f * r.u());
		if (cross(evo)) {
			// pression restante à l'ouverture : c'est elle qui fait le coup d'échappement
			float full = f.diesel ? 2.3f : 3.1f;
			k.p = (0.16f + full * std::pow(load, 1.15f)) * (1 + 0.65f * now.boost) * k.ig * k.var + 0.05f;
			if (now.starter > 0.05f && now.running < 0.5f) k.p = 0.10f;
			k.turb = 0;
		}
		const float back = k.bk.read();
		float src = 0, A = 0;
		if (ph > evo && ph < evc) {
			float u = (ph - evo) / (evc - evo);
			A = std::sin(u * 3.14159f); A = f.rotary ? cl(u * 12, 0, 1) * cl((1 - u) * 5, 0, 1) : std::min(1.0f, A * 1.35f);
			const float th = ph / 360.0f * TAU, vol = 1.0f / (f.cr - 1) + 0.5f * (1 - std::cos(th));
			const float dv = 0.5f * std::sin(th) * step / 360.0f * TAU;
			const float d = k.p - back * 0.35f;
			const float q = A * (d >= 0 ? std::sqrt(d * (1 + d * 0.6f)) : -std::sqrt(-d) * 0.7f);
			k.p += -k_flow * q / vol * dt - (1 + k.p) * dv / vol;
			k.p = cl(k.p, -0.6f, 9.0f);
			// turbulence : le souffle suit le débit de chaque bouffée
			k.turb += (r.n() - k.turb) * 0.55f;
			src = q * (1 + k.turb * (0.30f + 0.35f * load));
		}
		if (ph > ivo && ph < ivc) {
			float u = (ph - ivo) / (ivc - ivo), s = std::sin(u * 3.14159f);
			ik += std::min(1.0f, s * s * 1.6f) * (1 + 0.35f * r.n() * (0.4f + load));
		}
		k.lp += (back - k.lp) * 0.55f;
		k.fw.write(src + k.lp * (0.86f - 0.5f * A));
		inp[i] = 0; flow += src;
		bank_in[f.bank[i]] += 0;
	}
	// collecteurs : jonction de tubes égaux
	float out = 0;
	for (int b = 0; b < f.banks; b++) {
		int nb = 0; float sum = 0;
		for (int i = 0; i < f.cyl; i++) if (f.bank[i] == b) { inp[i] = c[i].fw.read(); sum += inp[i]; nb++; }
		Line &p = l[b];
		const float back = p.bk.read(), area = 1.9f;
		const float pj = 2 * (sum + back * area) / (nb + area);
		for (int i = 0; i < f.cyl; i++) if (f.bank[i] == b) c[i].bk.write((pj - inp[i]) * 0.93f);
		float dn = pj - back;
		if (pop > 0 && r.u() < pop * dt * 60) dn += (6 + 10 * r.u()) * pop;
		// turbine et catalyseur : amortissent les fronts ; ligne libre : ils passent
		const float cut = cl((f.turbo ? 0.30f : 0.52f) + 0.22f * now.open + 0.12f * load, 0.05f, 0.95f);
		p.lp += (dn - p.lp) * cut;
		float steep = p.lp + 0.10f * load * p.lp * std::fabs(p.lp) / (1 + std::fabs(p.lp) * 0.4f) * 2.2f;   // les fortes ondes se raidissent
		const float in = p.fw.read(); p.fw.write(steep * 0.97f);
		// silencieux : détente brutale puis retour au tube
		const float m = mix(0.66f, 0.22f, now.open);
		const float cb = p.cbk.read();
		p.rl += ((-m * in + (1 - m) * cb) - p.rl) * 0.5f;
		p.bk.write(p.rl * 0.92f);
		const float enter = (1 + m) * in * 0.5f + m * cb;
		const float ci = p.cfw.read(); p.cfw.write(enter * mix(0.86f, 0.97f, now.open));
		const float tb = p.tbk.read();
		p.cbk.write((m * ci + (1 - m) * tb) * 0.85f);
		const float ti = (1 - m) * ci * 1.4f - m * tb;
		const float te = p.tfw.read(); p.tfw.write(ti);
		// jet à la sortie : souffle modulé par chaque bouffée, il monte avec le débit
		p.dr += (std::fabs(te) - p.dr) * 0.004f;
		const float lev = p.dr * 1.6f + 1e-3f, front = lev * std::tanh(te / lev * 1.9f);  // fronts raidis dans la ligne
		p.tl += (te - p.tl) * 0.24f;
		p.tbk.write(-0.72f * p.tl);                                              // sortie ouverte : renvoie une onde inverse
		p.hp += (te - p.hp) * 0.012f;
		p.jl += (r.n() - p.jl) * 0.55f; p.jh += (p.jl - p.jh) * 0.10f;
		p.fl += (front - p.fl) * 0.16f;
		const float hot = cl(load * 0.8f + rpmk * 0.5f, 0, 1);
		p.out = (te - p.tl) * 2.6f + (front - p.fl) * (0.4f + 1.9f * hot) + (te - p.hp) * (0.10f + 0.05f * cl(f.cc / 1000.0f - 1, 0, 6) * (0.5f + 0.5f * now.open)) + (p.jl - p.jh) * (0.35f * p.dr + 0.8f * std::fabs(te)) * hot * 5.0f;                       // l'aigu rayonne mieux que le grave
		out += p.out * (b & 1 ? 0.92f : 1.0f);
	}
	out /= std::sqrt((float)f.banks);
	// fuite avant silencieux : claquement sec
	if (now.leak > 0) out += flow * now.leak * 0.35f;
	// tôles de la ligne
	float sheet = 0; for (int i = 0; i < 3; i++) sheet += tin[i].run(out) * 1.6f;
	float body = 0; for (int i = 0; i < 3; i++) body += box[i].run(out) * 1.2f;
	float exh = out * 0.62f + sheet * 0.38f + body * 0.22f;
	// admission : débit pulsé dans le répartiteur, d'autant plus audible que le papillon est ouvert
	ik -= dc; dc += ik * 0.002f;
	ex += (ik - ex) * 0.10f;
	const float edge = (ik - ex) * 2.2f + ik * 0.10f;                           // front de l'onde d'aspiration
	float in = edge * 0.35f; for (int i = 0; i < 4; i++) in += intake[i].run(edge) * (0.8f + 0.7f * i);
	in *= (0.05f + 0.95f * now.throttle * now.throttle) * (0.25f + rpmk) * (f.turbo ? 0.45f : 1.0f) * (f.diesel ? 0.6f : 1.0f);
	// bloc : combustion, soupapes, injecteurs, bielles
	env += (std::max(bump, 0.0f) * (f.diesel ? 60 : 150) - env) * (f.diesel ? 0.32f : 0.10f);
	float hit = env * (1 + 0.5f * r.n() * (f.diesel ? 1.0f : 0.4f));
	float bl = 0; for (int i = 0; i < 8; i++) bl += block[i].run(hit) * (f.diesel ? 1.0f : (i < 4 ? 1.0f : 0.5f));
	float hd = 0; for (int i = 0; i < 6; i++) hd += head[i].run(tick * 13 * (0.7f + 0.6f * r.u()));
	float kn = 0; for (int i = 0; i < 4; i++) kn += knock[i].run(slap * 150);
	// entraînements, courroie, air brassé
	hiss += (r.n() - hiss) * 0.16f; hiss2 += (hiss - hiss2) * 0.05f;
	tph += now.rpm / 60.0 * dt; if (tph > 4096) tph -= 4096;
	const float a = (float)std::fmod(tph, 1.0) * TAU;
	float gear = (std::sin(a * (f.chain ? 21 : 19)) * 0.5f + std::sin(a * 38) * 0.25f + std::sin(a * 2.7f * 12) * 0.35f) * (0.012f + 0.05f * rpmk);
	float air = (hiss - hiss2) * (0.10f + 0.55f * rpmk) * 0.55f;
	float clat = now.clatter > 0 ? (r.u() < now.clatter * 0.0025f ? r.n() * 60 : 0) : 0;
	float mech = bl * (f.diesel ? 0.62f : 0.34f) + hd * 0.17f + kn * 0.5f + (gear + air) * std::min(1.0f, now.rpm / 300) + head[1].run(clat) * 0.6f;
	// turbo : sifflement de l'arbre, souffle, décharge au lâcher
	float tb = 0;
	if (f.turbo || f.blower || now.boost > 0.02f) {
		if (f.blower) { wph += now.rpm / 60.0 * 2.1 * 4 * dt; tb = (std::sin((float)std::fmod(wph, 1.0) * TAU) + 0.5f * std::sin((float)std::fmod(wph * 2, 1.0) * TAU)) * (0.03f + 0.10f * load) * std::min(1.0f, now.rpm / 1500); }
		else {
			const float sp = cl(now.spool, 0, 1.8f);
			wph += (700.0 + 6200.0 * sp / (1 + 0.35 * sp)) * (1 + 0.004 * r.n()) * dt; if (wph > 4096) wph -= 4096;
			tb = std::sin((float)std::fmod(wph, 1.0) * TAU) * (0.010f + 0.045f * sp) * (sp > 0.02f ? 1.0f : 0.0f) * (1 + 5 * now.turbo_noise);
			tb += now.turbo_noise * std::sin((float)std::fmod(wph * 0.5, 1.0) * TAU) * 0.20f * std::min(1.0f, sp * 3 + 0.2f);
			tb += (r.n() - hiss) * 0.05f * sp * now.throttle;
		}
		if (prev_spool - now.spool > 0.0f && now.throttle < 0.15f && prev_spool > 0.35f && blow < 0.02f) blow = std::min(1.0f, prev_spool);
		prev_spool += (now.spool - prev_spool) * 0.0004f;
		blow *= 1 - 3.6f * dt; if (blow < 0.02f) blow = std::min(blow, 0.0199f);
		flutter += 27 * dt * TAU; if (flutter > TAU) flutter -= TAU;
		if (blow > 0.021f) tb += hiss * 0.85f * blow * (0.65f + 0.35f * std::sin(flutter) * (0.3f + now.open));
	}
	// démarreur : moteur électrique qui peine à chaque compression
	float st = 0;
	if (now.starter > 0.01f) {
		sph += crank / 60.0 * 11.5 * dt; if (sph > 4096) sph -= 4096;
		const float b = (float)std::fmod(sph, 1.0) * TAU, wail = 0.75f + 0.25f * std::sin((float)deg / 720.0f * TAU * firing + 1.4f);
		float s = std::sin(b * 2) * 0.45f + std::sin(b * 9) * 0.55f + std::sin(b * 18 + 0.6f) * 0.35f + std::sin(b * 27) * 0.18f;
		st = (soft(s * 2.2f) * 0.30f + hiss * 0.18f) * wail * now.starter;
	}
	// quatre régimes d'écoute : l'échappement domine dehors, le bloc et l'admission au capot
	const float idlek = cl(1.35f - now.rpm / (f.idle * 2.2f), 0, 1);
	float y = exh * (0.62f + 0.22f * now.open) + in * 0.55f + mech * mix(0.75f, 1.1f, idlek) + tb * 1.4f;
	// l'oreille s'adapte : l'écart entre ralenti et pleine charge est resserré
	agc += (std::fabs(y) - agc) * 0.00012f;
	y *= gain * std::pow(std::max(agc, floor), -0.45f);
	y += st * 0.20f;
	air1 += (y - air1) * 0.62f; y = air1;                                      // l'air absorbe l'extrême aigu
	// pièce : premières réflexions, différentes à gauche et à droite
	float wetL = 0, wetR = 0;
	for (int i = 0; i < 6; i++) { float d = room[i].read(); rl[i] += (d - rl[i]) * 0.42f; room[i].write(y + rl[(i + 1) % 6] * 0.42f * (i & 1 ? -1 : 1)); if (i & 1) wetR += rl[i]; else wetL += rl[i]; }
	const float wet = mix(0.16f, 0.07f, now.cabin);
	L = y + wetL * wet; R = y + wetR * wet;
}

void Moteur::run(float *lr, int n) {
	const float s = 1 - std::exp(-1.0f / (0.012f * sr)), q = 1 - std::exp(-1.0f / (0.035f * sr));
	for (int i = 0; i < n; i++) {
#define G(x, k) now.x += (want.x - now.x) * k
		G(rpm, s); G(load, q); G(boost, q); G(spool, q); G(throttle, s); G(cold, q); G(low, q); G(top, q); G(turbo_noise, q); G(leak, q); G(open, q); G(cabin, q); G(volume, q); G(starter, s); G(clatter, q); G(assist, q);
#undef G
		now.running = want.running; now.cut = want.cut; now.speed = want.speed;
		for (int c1 = 0; c1 < f.cyl; c1++) now.mis[c1] = want.mis[c1];
		pop = want.running > 0.5f && want.throttle < 0.1f && want.open > 0.5f && now.rpm > f.redline * 0.45f ? 0.35f : 0.0f;
		float L = 0, R = 0;
		const float keep = now.rpm; now.rpm *= now.speed;                       // le ralenti d'image ralentit aussi le son
		if (now.volume > 0.0005f) { if (f.ev) electric(L, R); else sample(L, R); }
		now.rpm = keep;
		// habitacle : le grave passe, l'aigu reste dehors
		cab1 += (L - cab1) * 0.12f; cab2 += (R - cab2) * 0.12f;
		L = mix(L, cab1 * 1.15f + L * 0.12f, now.cabin); R = mix(R, cab2 * 1.15f + R * 0.12f, now.cabin);
		dc2 += ((L + R) * 0.5f - dc2) * 0.0012f; L -= dc2; R -= dc2;
		// au repos le son est discret, à fond il remplit
		const float v = now.volume * mix(0.55f, 1.0f, cl(now.rpm / f.redline + now.load * 0.5f, 0, 1));
		if (!(std::fabs(L) < 1e4f) || !(std::fabs(R) < 1e4f)) { L = R = 0; Fiche k = f; Etat w = want; init(k, sr); want = w; }
		lr[i * 2] = std::tanh(L * v * 1.25f) * 0.85f; lr[i * 2 + 1] = std::tanh(R * v * 1.25f) * 0.85f;
	}
}
} // namespace son
