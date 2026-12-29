// Rend un moteur dans un fichier WAV pour comparer son spectre à celui de prises de son réelles.
// g++ -O2 -Isrc outils/ecoute.cpp src/son.cpp -o /tmp/ecoute ; /tmp/ecoute type sortie.wav
#include "son.hpp"
#include <cstdio>
#include <cstring>
#include <string>
using namespace son;
int main(int n, char **a) {
	Fiche f; std::string t = a[1];
	auto ord = [&](std::vector<int> o) { f.cyl = o.size(); for (int i = 0; i < f.cyl; i++) { f.angle[o[i] - 1] = 720.0f * i / f.cyl; f.slot[i] = i; } };
	ord({1, 3, 4, 2});
	if (t == "eb2") { ord({1, 3, 2}); f.cc = 1199; f.hp = 130; f.turbo = f.direct = true; f.idle = 850; f.redline = 6500; }
	if (t == "hdi") { f.cc = 1499; f.hp = 130; f.turbo = f.diesel = true; f.idle = 780; f.redline = 5000; f.cr = 16.4; }
	if (t == "thp") { f.cc = 1598; f.hp = 180; f.turbo = f.direct = f.chain = true; f.redline = 6500; }
	if (t == "mi16") { f.cc = 1905; f.hp = 160; f.redline = 7200; f.idle = 900; }
	if (t == "v8") { ord({1, 8, 4, 3, 6, 5, 7, 2}); f.cc = 5000; f.hp = 300; f.banks = 2; f.valves = 2; f.pushrod = true; f.idle = 650; f.redline = 6000; for (int i = 0; i < 8; i++) { f.bank[i] = i % 2; f.slot[i] = i / 2; } }
	Moteur m; m.init(f, 48000);
	std::vector<short> out; float b[960];
	const float T = 12; float boost = 0;
	for (int i = 0; i < T * 100; i++) {
		float x = i / 100.0f; Etat &w = m.want; w.running = x > 1; w.volume = 1; w.throttle = 0.05f; w.load = 0.10f; w.rpm = f.idle; w.starter = 0;
		if (x < 1) { w.starter = 1; w.rpm = 230; }
		if (x > 4 && x < 9) { float u = (x - 4) / 5; w.rpm = f.idle * 1.4f + (f.redline - f.idle * 1.4f) * u; w.load = w.throttle = 1; boost += (0.9f - boost) * 0.02f; }
		else if (x >= 9) { w.rpm = f.redline - (f.redline - f.idle) * std::min(1.0f, (x - 9) / 2.5f); w.load = 0.02f; w.throttle = 0; boost *= 0.97f; }
		if (f.turbo) { w.boost = boost; w.spool = boost; }
		m.run(b, 480); for (int j = 0; j < 960; j++) out.push_back((short)(b[j] * 32000));
	}
	FILE *o = fopen(a[2], "wb"); unsigned d = out.size() * 2, v; short s; fwrite("RIFF", 1, 4, o); v = d + 36; fwrite(&v, 4, 1, o); fwrite("WAVEfmt ", 1, 8, o); v = 16; fwrite(&v, 4, 1, o); s = 1; fwrite(&s, 2, 1, o); s = 2; fwrite(&s, 2, 1, o); v = 48000; fwrite(&v, 4, 1, o); v = 192000; fwrite(&v, 4, 1, o); s = 4; fwrite(&s, 2, 1, o); s = 16; fwrite(&s, 2, 1, o); fwrite("data", 1, 4, o); fwrite(&d, 4, 1, o); fwrite(out.data(), 2, out.size(), o); fclose(o);
}
