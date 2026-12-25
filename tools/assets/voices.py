"""French dialogue: Piper voices, deepened and aged per character. Reads the missions, writes audio/voice_*.adp and voices.txt.
Usage: voices.py <folder with gilles.onnx, upmc.onnx and their .json>"""
import glob, os, sys
import numpy as np
from concurrent.futures import ProcessPoolExecutor
from fractions import Fraction
from scipy.signal import butter, resample_poly, sosfilt
from sounds import OUT, SR, save
# name: (model, speaker, pitch factor, pace, drive)
CAST = {"Elias": ("gilles", None, .91, 1.02, 1.3), "Tom": ("upmc", 1, 1.0, 1.10, 1.0), "Brandt": ("upmc", 1, .85, 1.02, 1.5), "Bandit": ("gilles", None, 1.07, .95, 1.4), "Clara": ("upmc", 0, 1.0, 1.0, 1.1),
        "Silas": ("gilles", None, .80, 1.12, 1.6), "Kane": ("upmc", 1, .76, 1.14, 1.2), "Hollis": ("upmc", 1, 1.12, .98, 1.0), "Ruiz": ("gilles", None, 1.13, 1.0, 1.1), "Moss": ("upmc", 1, .92, 1.0, 1.8), "Drake": ("gilles", None, .86, .98, 1.8),
        "Jonas": ("upmc", 1, 1.20, .97, 1.0), "Nestor": ("gilles", None, .98, 1.02, 1.0), "Abel": ("upmc", 1, 1.06, .95, 1.4), "Joe": ("upmc", 1, .90, 1.15, 1.2), "Joseph": ("gilles", None, 1.02, 1.04, 1.0), "Marthe": ("upmc", 0, .88, 1.05, 1.1)}
SPELL = [("Elias", "Éliasse"), ("Silas", "Silasse"), ("...", ", "), ("Y'a", "Il y a"), ("Mercy", "Mersi"), ("Crowe", "Cro"), ("Brandt", "Brant"), ("Vane", "Vène"), ("Red Hollow", "Rède Hollo"), ("Hollis", "Holis"), ("Kane", "Kène"), ("Dunn", "Deune"), ("Drake", "Drèque"), ("Ruiz", "Rouisse"), ("Mateo", "Matéo"), ("Joe", "Djo"), ("Psst", "Psite"), ("Moss", "Mosse")]

def lines():
    for m in sorted(glob.glob(f"{OUT}/missions/m*.txt")):
        for l in open(m, encoding="utf-8"):
            p = l.strip().split("|")
            if p[0].startswith("?"): p = p[1:]
            if p[0] == "say": yield p[1], p[2], p[3]

def speak(job):
    folder, who, items = job; from piper_tts import PiperVoice, SynthesisConfig
    model, sp, pitch, pace, drive = CAST[who]; v = PiperVoice.load(f"{folder}/{model}.onnx"); res = []
    for id_, s in items:
        for a, b in SPELL: s = s.replace(a, b)
        s = s.strip(" ,")
        x = np.concatenate([np.concatenate([c.audio_float_array, np.zeros(int(.16*c.sample_rate))]) for c in v.synthesize(s, SynthesisConfig(speaker_id=sp, length_scale=pace*pitch, noise_scale=.333, noise_w_scale=.333))])
        f = Fraction(SR / v.config.sample_rate / pitch).limit_denominator(400); x = resample_poly(x, f.numerator, f.denominator)   # lower and larger throat
        e = np.abs(x) > .02*np.abs(x).max(); a, b = e.argmax(), len(e) - e[::-1].argmax(); x = x[max(0, a - 400):b + 2400]
        lo = sosfilt(butter(2, [90, 260], "band", fs=SR, output="sos"), x); x = sosfilt(butter(2, 70, "high", fs=SR, output="sos"), x) + .35*lo; x = np.tanh(x/np.abs(x).max()*drive)
        x[-1200:] *= np.linspace(1, 0, 1200); save(f"voice_{id_}", x, .92, 24000); res.append((id_, len(x)/SR))
    return res

if __name__ == "__main__":
    by = {}; [by.setdefault(w, []).append((i, s)) for w, i, s in lines()]
    with ProcessPoolExecutor(3) as ex: r = sorted(sum(ex.map(speak, [(sys.argv[1], w, l[k:k+14]) for w, l in by.items() for k in range(0, len(l), 14)]), []))
    open(f"{OUT}/voices.txt", "w").write("".join(f"{i} {t:.2f}\n" for i, t in r)); print(r)
