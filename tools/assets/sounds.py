"""Every sound effect and all the music are synthesised here: no sample, no licence."""
import os, struct, sys
import numpy as np
from concurrent.futures import ProcessPoolExecutor
from scipy.signal import butter, lfilter, sosfilt, fftconvolve, resample_poly
from common import OUT

SR = 48000
STEP = [7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,34,37,41,45,50,55,60,66,73,80,88,97,107,118,130,143,157,173,190,209,230,253,279,307,337,371,408,449,494,544,598,658,724,796,876,963,1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,2749,3024,3327,3660,4026,4428,4871,5358,5894,6484,7132,7845,8630,9493,10442,11487,12635,13899,15289,16818,18500,20350,22385,24623,27086,29794,32767]
NEXT = [-1,-1,-1,-1,2,4,6,8]

def adpcm(x):
    out = bytearray((len(x) + 1) // 2); pred = idx = 0
    for i, v in enumerate(np.clip(np.round(x * 32767), -32768, 32767).astype(int).tolist()):
        s = STEP[idx]; d = v - pred; code = 0
        if d < 0: code = 8; d = -d
        diff = s >> 3
        if d >= s: code |= 4; d -= s; diff += s
        if d >= s >> 1: code |= 2; d -= s >> 1; diff += s >> 1
        if d >= s >> 2: code |= 1; diff += s >> 2
        pred = max(-32768, min(32767, pred - diff if code & 8 else pred + diff)); idx = max(0, min(88, idx + NEXT[code & 7]))
        out[i >> 1] |= code << (4 * (i & 1))
    return bytes(out)

def save(name, x, peak=0.9, rate=SR):
    x = np.atleast_2d(np.asarray(x, float)); x = x if rate == SR else resample_poly(x, rate // 1000, SR // 1000, axis=1); x = x - x.mean(1, keepdims=True)
    if peak: x = x * peak / max(np.abs(x).max(), 1e-9)
    os.makedirs(f"{OUT}/audio", exist_ok=True)
    with open(f"{OUT}/audio/{name}.adp", "wb") as f:
        f.write(b"ADP1" + struct.pack("<3I", rate, len(x), x.shape[1])); [f.write(adpcm(c)) for c in x]
    return f"{name} {x.shape[1]/rate:.2f}s"

R = np.random.default_rng(1873)
T = lambda s: np.arange(int(s * SR)) / SR
noise = lambda s: R.standard_normal(int(s * SR))
def bp(x, lo, hi, o=2): return sosfilt(butter(o, [lo, hi], "band", fs=SR, output="sos"), x)
def lp(x, f, o=2): return sosfilt(butter(o, f, "low", fs=SR, output="sos"), x)
def hp(x, f, o=2): return sosfilt(butter(o, f, "high", fs=SR, output="sos"), x)
def env(s, a, d): t = T(s); return np.minimum(t / max(a, 1e-5), 1) * np.exp(-np.maximum(t - a, 0) / d)
def put(dst, src, at, g=1.0): i = int(at * SR); n = min(len(src), len(dst) - i); dst[i:i+n] += src[:n] * g if n > 0 else 0; return dst
def ring(fs, ds, s, amp=None): t = T(s); return sum((1 if amp is None else amp[i]) * np.sin(2*np.pi*f*t + i) * np.exp(-t/d) for i, (f, d) in enumerate(zip(fs, ds)))

def click(f=2800, d=0.006, s=0.08, body=420): return bp(noise(s), f*0.6, min(f*1.9, 20000)) * env(s, .0003, d) + 0.6 * ring([body, body*2.3, f*1.1], [.012, .008, .01], s, [.6, .5, .3])

def shot(low, body, crack, dur, tail):
    t = T(dur); x = np.zeros_like(t)
    blast = np.exp(-t / 0.0022) * (1 - t / 0.0035)                      # Friedlander pressure wave
    x += 2.6 * lp(blast, 9000)
    x += crack * hp(noise(dur), 2200) * env(dur, .0002, .010) + body * bp(noise(dur), 220, 2600) * env(dur, .0008, .050)
    x += low * np.sin(2*np.pi*(48*t + 70*0.035*(1 - np.exp(-t/0.035)))) * env(dur, .002, .10)
    x += tail * lp(noise(dur), 900) * env(dur, .02, .28) + 0.35 * tail * bp(noise(dur), 300, 1800) * env(dur, .06, .40)
    y = np.tanh(2.2 * x)
    for d, g in ((.071, .22), (.118, .16), (.193, .12), (.31, .07)): put(y, lp(y[:int((dur-d)*SR)], 1700), d, g)  # facades
    return y * np.minimum(1, (dur - t) / 0.2)

def impact(lo, hi, d, tone=None, s=0.35):
    x = bp(noise(s), lo, hi) * env(s, .0004, d)
    return x + (ring(*tone, s) * .5 if tone else 0)

def voice_formant(f0, vow, s, breath=.15):
    n = int(s * SR); f = np.interp(np.arange(n)/n, np.linspace(0, 1, len(f0)), f0) * (1 + .02 * lp(R.standard_normal(n), 9) * 20)
    ph = np.cumsum(f) / SR; src = 2 * (ph % 1) - 1; src = lp(src, 2500) + breath * R.standard_normal(n); out = np.zeros(n)
    for F, B, g in vow: out += g * lfilter([1 - np.exp(-2*np.pi*B/SR)], [1, -2*np.exp(-np.pi*B/SR)*np.cos(2*np.pi*F/SR), np.exp(-2*np.pi*B/SR)], src)
    return out * np.minimum(1, np.arange(n)/900) * np.linspace(1, 0, n)**.7

def fx():
    yield "shot_revolver", shot(1.6, 1.1, .75, 1.5, .5)
    x = shot(1.5, 1.2, 1.0, 2.1, .55); [put(x, click(1900, .012, .12, 300), a, g) for a, g in ((.34, .16), (.52, .20))]; yield "shot_carbine", x
    x = shot(2.5, 1.5, .8, 2.3, .8); [put(x, click(1300, .018, .14, 210), a, g) for a, g in ((.42, .18), (.66, .22))]; yield "shot_shotgun", x
    yield "empty", click(3400, .004, .09, 700)
    x = np.zeros(int(.3*SR)); put(x, click(4200, .005, .08, 900), .0, .5); put(x, click(2300, .009, .1, 480), .11); yield "reload_round", x
    x = np.zeros(int(.4*SR)); put(x, click(1700, .012, .14, 260), .02); put(x, click(3000, .007, .1, 620), .16, .8); yield "reload_done", x
    x = np.zeros(int(.45*SR)); put(x, bp(noise(.3), 500, 3000) * np.hanning(int(.3*SR)), 0, .35); put(x, click(2400, .008, .1, 400), .27); yield "swap", x
    yield "impact_wood", impact(300, 3500, .018, ([190, 410, 730], [.05, .03, .02])) + .5 * impact(2500, 9000, .05)
    yield "impact_stone", impact(900, 8000, .02) + .4 * impact(2000, 6000, .09)
    x = impact(1500, 9000, .006, ([1870, 2930, 4410, 6200], [.22, .16, .1, .06]), .9); yield "impact_metal", x
    yield "impact_dirt", lp(impact(120, 1800, .045), 1600) + .3 * impact(1500, 5000, .12)
    yield "impact_body", impact(90, 700, .03, ([95, 140], [.05, .03])) + .25 * impact(900, 3000, .015)
    x = np.zeros(int(1.0*SR)); put(x, impact(2500, 14000, .02), 0)
    for _ in range(34): f = R.uniform(2600, 9500); put(x, ring([f, f*1.47], [R.uniform(.015, .07), .02], .25), abs(R.normal(.06, .13)) % .7, R.uniform(.08, .3))
    yield "glass", x
    t = T(.34); f = 2600 * np.exp(-t*3.2) + 700; yield "whiz", (np.sin(2*np.pi*np.cumsum(f)/SR) * .35 + bp(noise(.34), 1500, 6000)) * np.exp(-((t-.09)/.055)**2) + hp(noise(.34), 5000) * np.exp(-((t-.085)/.004)**2) * .8
    x = np.zeros(int(.7*SR)); put(x, lp(impact(60, 500, .06), 500), 0, 2); put(x, voice_formant([150, 125, 95], [(650, 90, 1), (1150, 110, .6), (2500, 160, .25)], .42), .03, .9); yield "hurt", x
    x = np.zeros(int(1.9*SR)); put(x, voice_formant([140, 110, 70], [(520, 90, 1), (950, 110, .6), (2400, 160, .2)], .9, .3), .05); put(x, lp(impact(40, 300, .1, None, .6), 300), .85, 3); yield "death", x
    for i, (p, v) in enumerate([([165, 190, 120], (690, 1100)), ([130, 145, 88], (480, 900)), ([185, 150, 105], (600, 1500))]): yield f"groan{i+1}", voice_formant(p, [(v[0], 90, 1), (v[1], 120, .6), (2500, 180, .25)], .55 + .1*i, .25)
    x = ring([392, 787, 1178, 1571, 2109, 2660, 3210], [2.2, 1.5, 1.0, .7, .45, .3, .2], 4, [1, .8, .7, .5, .4, .3, .2]) + .5 * np.pad(click(2500, .01, .1), (0, 4*SR - int(.1*SR))); yield "bell", x
    t = T(1.0); yield "focus_on", np.sin(2*np.pi*np.cumsum(260*np.exp(-t*2.4) + 45)/SR) * env(1.0, .02, .4) + .3 * lp(noise(1.0), 700) * env(1, .25, .2)
    t = T(.6); yield "focus_off", np.sin(2*np.pi*np.cumsum(60 + 260*t**1.6)/SR) * np.sin(np.pi*t/.6)**1.5
    x = np.zeros(int(.75*SR)); [put(x, lp(impact(80, 900, .03), 1100) + .35 * impact(1200, 5000, .03), a, g) for a, g in ((.0, 1), (.21, .8), (.42, .95), (.60, .7))]; yield "steps", x
    x = np.zeros(int(.6*SR)); [put(x, np.sin(2*np.pi*(46*T(.2) + 1.4*(1-np.exp(-T(.2)/.02)))) * env(.2, .006, .045), a, g) for a, g in ((0, 1), (.19, .7))]; yield "heart", x
    yield "ui_move", click(3000, .004, .06, 800); x = np.zeros(int(.3*SR)); put(x, click(2200, .008, .1, 520), 0); put(x, click(2900, .008, .1, 700), .09); yield "ui_ok", x

    # Missions 2 to 12
    t = T(3.2); x = 3.4 * lp(np.exp(-t/.012)*(1 - t/.02), 3000) + 2.2 * np.sin(2*np.pi*(31*t + 95*.06*(1-np.exp(-t/.06)))) * env(3.2, .003, .38) + 1.5 * lp(noise(3.2), 900) * env(3.2, .004, .30) + .9 * lp(noise(3.2), 260) * env(3.2, .05, .8); x = np.tanh(1.8*x)
    for _ in range(60): put(x, impact(300, 3500, .012, None, .12), .25 + R.exponential(.6), R.uniform(.03, .16))   # falling debris
    yield "explosion", x * np.minimum(1, (3.2 - t)/.5)
    t = T(1.3); f = 230 + 90*np.sin(2*np.pi*1.1*t) + 60*lp(noise(1.3), 5)*8; g = (np.cumsum(f*.11)/SR*9 % 1 < .3)*1.0; yield "creak", bp(lp(g, 3000)*(.4 + .6*np.sin(np.pi*t/1.3)), 250, 3200) * np.sin(np.pi*t/1.3)**.5 + .5*np.pad(impact(80, 700, .04, None, .3), (int(1.0*SR), 0))[:len(t)]
    x = np.zeros(int(.45*SR)); put(x, lp(impact(200, 2600, .03), 2600), 0, .7); put(x, click(2600, .01, .12, 520), .13, .8); yield "pickup", x
    t = T(6.5); x = lp(noise(6.5), 170) * (env(6.5, .25, 1.5) + .7*np.interp(t, [0, 1.2, 1.7, 3, 6.5], [0, 0, 1, .2, 0])) + .25 * bp(noise(6.5), 200, 1200) * env(6.5, .02, .35); yield "thunder", x * np.minimum(1, (6.5-t)/1.2)

def loop(x, f=1.0): n = int(f*SR); w = np.linspace(0, 1, n); y = x[:-n].copy(); y[:n] = x[:n]*np.sqrt(w) + x[-n:]*np.sqrt(1-w); return y
def ambience():
    s = 13; n = s*SR; out = []
    for c in range(2):
        g = 1 + .6*np.interp(np.arange(n), np.linspace(0, n, 14), R.random(14)*2-1); w = lp(noise(s), 420) * g + .22 * bp(noise(s), 500, 900) * g**3
        out.append(loop(w, 1.5))
    yield "wind", np.array(out), .5
    x = .25 * lp(noise(8), 380) * (1 + .4 * lp(noise(8), 6) * 40)
    for _ in range(170): put(x, bp(noise(.05), R.uniform(700, 2500), R.uniform(3500, 11000)) * env(.05, .0003, R.uniform(.002, .009)), R.uniform(0, 7.9), R.uniform(.05, .8)**2*1.6)
    yield "fire", loop(x, .5), .7
    s = 9; out = []
    for c in range(2):
        x = .5*bp(noise(s), 900, 7000) + .5*lp(noise(s), 500)
        for _ in range(420): put(x, ring([R.uniform(900, 3800)], [R.uniform(.004, .014)], .05), R.uniform(0, s - .1), R.uniform(.1, 1)**2*1.5)
        out.append(loop(x, 1))
    yield "rain", np.array(out), .5, 32000
    # Train: rail joints two by two, chuffing locomotive ahead, rolling rumble
    s = 9.6; beat = .8; out = []
    for c in range(2):
        x = 1.1*lp(noise(s + .5), 130) + .16*bp(noise(s + .5), 300, 1400)
        for k in range(int(s/beat) + 1):
            for a, g in ((0, 1), (.16, .85), (.46, .5), (.60, .42)): put(x, impact(90, 900, .03, ([130, 410, 1240], [.06, .04, .03])), k*beat + a, g*.75*(1 if c else .9))
        for k in range(int((s + .5)/.2)): put(x, bp(noise(.2), 250, 1700)*env(.2, .02, .05), k*.2, .22 if k % 4 else .42)
        out.append(loop(x, .5))
    yield "train", np.array(out), .6, 32000
    s = 14; out = []
    for c in range(2):
        x = .8*lp(noise(s), 95) + .05*bp(noise(s), 300, 600)
        for _ in range(9): f = R.uniform(900, 2100); d = ring([f, f*1.5], [.05, .03], .3); at = R.uniform(0, s - 2); [put(x, d, at + e, g) for e, g in ((0, .5), (.17, .2), (.36, .12), (.55, .06))]
        for _ in range(3): put(x, lp(impact(60, 500, .12, None, .8), 400), R.uniform(0, s - 2), .8)
        out.append(loop(x, 1.5))
    yield "mine", np.array(out), .45, 32000

# ---- Music: plucked strings, whistle, harmonica-like reed, frame drum; written for this game
def pluck(f, s, bright=.5, pos=.18):
    n = int(s*SR); P = SR/f; N = int(P - .5); a = P - .5 - N; ex = R.uniform(-1, 1, N); ex = lp(ex, 1500 + 9000*bright, 1); ex = ex - np.roll(ex, int(N*pos))
    damp = .996 if f < 200 else .993; k = np.convolve([.5, .5], [1 - a, a]) * damp   # averaging (string loss) + fractional delay (tuning)
    y = lfilter([1], np.concatenate([[1], np.zeros(N - 1), -k]), np.pad(ex, (0, n - N)))
    return (y + .4*lp(y, 220)) * np.minimum(1, (s - np.arange(n)/SR)/.05)
def whistle(f, s, vib=5.6, slide=0):
    t = T(s); v = 1 + .011*np.sin(2*np.pi*vib*t)*np.clip((t-.18)/.3, 0, 1); g = 1 + slide*np.exp(-t/.05)
    p = 2*np.pi*np.cumsum(f*v*g)/SR; e = np.minimum(t/.05, 1)*np.minimum(1, (s-t)/.09); return (np.sin(p) + .06*np.sin(2*p) + .035*bp(noise(s), f*.8, f*1.3))*e
def reed(f, s):
    t = T(s); p = np.cumsum(f*(1+.004*np.sin(2*np.pi*4.8*t)))/SR; x = sum(np.sin(2*np.pi*p*k)/k**.9*(1 if k % 2 else .55) for k in range(1, 9)); e = np.minimum(t/.12, 1)*np.minimum(1, (s-t)/.15); return bp(x, 180, 3200)*e*(1+.22*np.sin(2*np.pi*4.8*t))
def drum(f=62, d=.22, s=.7): t = T(s); return np.sin(2*np.pi*(f*t + 2.0*(1-np.exp(-t/.018))))*np.exp(-t/d) + .25*lp(noise(s), 1300)*np.exp(-t/.018)
def shaker(s=.12): return hp(noise(s), 5000)*np.hanning(int(s*SR))
midi = lambda m: 440*2**((m-69)/12)
def mix(tracks, s, wet=.25):
    L = np.zeros(int(s*SR)); Rr = np.zeros(int(s*SR))
    for x, at, g, pan in tracks: put(L, x, at % s, g*np.sqrt((1-pan)/2+.0)); put(Rr, x, at % s, g*np.sqrt((1+pan)/2))
    ir = noise(2.2)*np.exp(-T(2.2)/.5); ir2 = noise(2.2)*np.exp(-T(2.2)/.5); k = 1/np.sqrt((ir**2).sum())
    def rv(x, i): y = fftconvolve(x, lp(i, 4500)*k); o = y[:len(x)].copy(); m = len(y)-len(x); o[:m] += y[len(x):]; return o   # tail wraps: seamless loop
    return np.array([L + wet*rv(L, ir), Rr + wet*rv(Rr, ir2)])

def song(name):
    global R; R = np.random.default_rng(sum(map(ord, name)))
    tr = []; Am, F, G, E, Dm, C = [45,52,57,60,64], [41,48,53,57,60], [43,50,55,59,62], [40,47,52,56,59], [50,57,62,65], [48,52,55,60,64]
    def arp(chords, bar, pat, g=.5, br=.45):
        for b, ch in enumerate(chords):
            for i, k in enumerate(pat):
                if k is not None: tr.append((pluck(midi(ch[k % len(ch)]), 2.4, br), b*bar + i*bar/len(pat) + R.normal(0, .006), g*R.uniform(.8, 1), -.35))
    def tune(notes, beat, inst, g, pan=.15, at=0):
        t = at
        for m, d in notes:
            if m: tr.append((inst(midi(m), d*beat*.97+.05), t, g, pan))
            t += d*beat
    if name == "menu":
        bar = 3.2; arp([Am, F, G, E, Am, Dm, E, Am], bar, [0, 2, 3, 4, 3, 2, 3, 2]); s = 8*bar
        tune([(76,3),(74,1),(72,2),(69,2),(None,1),(72,1),(74,1),(72,1),(71,4),(76,3),(77,1),(76,2),(72,2),(71,3),(68,1),(69,4)], .8, lambda f, d: whistle(f, d, slide=-.04), .34)
        [tr.append((drum(55, .3), b*bar, .5, 0)) for b in range(8)]
    elif name == "calm":
        bar = 4.0; arp([Am, Am, Dm, Am, F, G, E, Am], bar, [0, None, 2, 4, None, 3, 2, None], .4, .3); s = 8*bar
        tune([(None,8),(69,3),(72,1),(71,2),(64,2),(None,8),(65,2),(67,2),(68,4),(69,4),(None,4)], 1.0, reed, .11)
    elif name == "combat":
        bar = 1.84; s = 16*bar; q = bar/8
        for b in range(16):
            ch = [Am, Am, F, G, Am, Am, Dm, E][b % 8]
            for i, k in enumerate([0, 2, 1, 2, 0, 3, 1, 2]): tr.append((pluck(midi(ch[k % len(ch)]) * (1 if i % 4 else .5), .9, .8), b*bar + i*q, .5 if i % 4 == 0 else .34, -.3))
            for i, g in ((0, 1), (3, .7), (4, .9), (6, .55), (7, .45)): tr.append((drum(58 if i % 4 == 0 else 84, .16), b*bar + i*q, .85*g, .1))
            for i in range(8): tr.append((shaker(), b*bar + i*q, .10 if i % 2 else .18, .5))
        tune([(None,16),(69,2),(72,2),(76,3),(74,1),(72,2),(71,2),(69,4),(77,3),(76,1),(74,2),(72,2),(71,4),(68,4),(None,8)]*1, q*2, lambda f, d: whistle(f, d, 6.5), .22, at=0)
    elif name == "duel":
        bar = 4.6; s = 6*bar
        for b in range(6):
            tr.append((pluck(midi(33), 4.4, .3), b*bar, .8, 0)); tr.append((pluck(midi(40 if b % 2 else 41), 3.4, .3), b*bar + bar/2, .5, -.2))
            for i in range(4): tr.append((drum(50, .25), b*bar + i*bar/4, .32 if i else .6, 0))
            for i, m in enumerate([88, 84, 81, 84]): tr.append((ring([midi(m), midi(m)*2.76, midi(m)*5.4], [1.0, .3, .12], 1.6, [1, .3, .15]), b*bar + i*bar/4, .075, .45))  # pocket watch chime
        tune([(None,2),(69,5),(68,1),(69,4),(None,2),(72,3),(71,3),(None,4)], bar/4, reed, .10)
    elif name == "saloon_fight":   # galloping ragtime on a battered piano
        def piano(f, d): n = int(d*SR); t = np.arange(n)/SR; return sum(np.sin(2*np.pi*f*k*np.sqrt(1 + 4e-4*k*k)*dt*t)*np.exp(-t*(2.2 + k*1.3))/k**1.15 for k in range(1, 9) for dt in (1, 1.0035))*np.minimum(1, t/.002)*np.minimum(1, (d-t)/.04)
        bar = 1.72; q = bar/8; s = 16*bar
        for b in range(16):
            ch = [Am, Am, Dm, Am, F, Am, E, Am][b % 8]
            for i in (0, 4): tr.append((piano(midi(ch[0] - (12 if i == 0 else 5)), .5), b*bar + i*q, .55, -.35))
            for i in (2, 6): [tr.append((piano(midi(m), .3), b*bar + i*q, .20, -.1)) for m in ch[1:4]]
            for i in range(0, 8, 2): tr.append((drum(60 if i % 4 == 0 else 95, .13), b*bar + i*q, .55, .1))
            for i in range(8): tr.append((shaker(.08), b*bar + i*q, .07 if i % 2 else .13, .5))
        tune([(None,16),(69,1),(72,1),(76,2),(75,1),(76,1),(72,2),(74,1),(77,1),(81,2),(77,2),(76,2),(72,1),(74,1),(76,2),(81,1),(80,1),(81,2),(77,1),(76,1),(74,1),(72,1),(71,1),(74,1),(72,2),(76,1),(80,1),(83,1),(80,1),(76,1),(74,1),(71,2),(69,4),(None,4),(None,8)], q, lambda f, d: piano(f, max(d, .25)), .34, .3)
    elif name == "tension":
        bar = 5.2; s = 6*bar
        for b in range(6):
            tr.append((reed(midi([33, 33, 32, 33, 29, 28][b]), bar*.98), b*bar, .20, 0)); tr.append((pluck(midi([45, 46, 44, 45, 41, 40][b]), 3.5, .25), b*bar + .4, .45, -.3)); tr.append((pluck(midi([52, 53, 52, 57, 48, 47][b]), 3, .25), b*bar + 2.4, .3, .3))
            for a, g in ((0, .7), (.42, .4)): tr.append((drum(44, .28), b*bar + a, g, 0)); tr.append((drum(44, .28), b*bar + bar/2 + a, g*.8, 0))
        tune([(None,3),(76,2),(75,3),(None,4),(72,2),(71,4),(None,3),(69,2),(68,4),(None,3)], bar/5, lambda f, d: whistle(f, d, 4.6), .09)
    else:  # victory
        s = 13; bar = 2.4; arp([Am, F, C, G, Am], bar, [0, 1, 2, 3, 4, 3, 2, 1], .5); tune([(69,1),(72,1),(76,2),(77,1),(76,1),(72,2),(74,2),(71,2),(69,5)], .62, lambda f, d: whistle(f, d, slide=-.05), .34)
        [tr.append((drum(52, .3), b*bar, .7, 0)) for b in range(5)]
    x = mix(tr, s, .32); return f"music_{name}", x, .75, SR if name in ("menu", "calm", "combat", "duel", "victory") else 32000

def job(a): return save(*a)
def songjob(n): return save(*song(n))
if __name__ == "__main__":
    with ProcessPoolExecutor(4) as ex:
        a = [ex.submit(songjob, n) for n in ("menu", "calm", "combat", "duel", "victory", "saloon_fight", "tension")] + [ex.submit(job, j) for j in list(fx()) + list(ambience())]
        for r in a: print(r.result())
