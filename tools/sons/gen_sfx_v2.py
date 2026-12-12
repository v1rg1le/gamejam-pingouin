# [SONS 2.9] Bruitages PROVISOIRES, deuxième fournée (polish de décembre).
# En attendant les enregistrements de Léo : de meilleurs provisoires pour les
# sons qui n'ont pas encore de vraie version (PUMP, boost, combo, record, fin
# du bonus, réapparition, grappin lâché, rotation, validation des menus, vent,
# vitesse, ambiance, manual).
# Tout est calculé (bruit filtré, sinus, cordes pincées, petite réverbération) :
# aucun son récupéré ailleurs.
# Sortie : WAV mono 44,1 kHz 16 bits, mêmes noms que la 1re fournée
# (nom_01.wav … ou nom.wav pour les boucles, bouclables sans clic).
# Usage : python3 tools/sons/gen_sfx_v2.py <dossier de sortie>
import numpy as np, os, sys
from scipy.signal import butter, sosfilt
from scipy.io import wavfile

SR = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "sfx_v2"
os.makedirs(OUT, exist_ok=True)


# --- outils de base ---------------------------------------------------------
def t(d): return np.arange(int(d * SR)) / SR
def white(d, rng): return rng.uniform(-1, 1, int(d * SR))
def brown(d, rng):
    """bruit « marron » (grave, doux) : bruit blanc intégré, recentré"""
    x = np.cumsum(rng.normal(0, 1, int(d * SR)))
    x = hp(x, 20)
    return x / (np.max(np.abs(x)) or 1)
def _f(kind, x, f, order=2): return sosfilt(butter(order, f, kind, fs=SR, output='sos'), x)
def lp(x, f, o=2): return _f('lowpass', x, f, o)
def hp(x, f, o=2): return _f('highpass', x, f, o)
def bp(x, lo, hi, o=2): return _f('bandpass', x, [lo, min(hi, SR / 2 - 200)], o)
def env_ad(n, a, d_curve=5.0):
    e = np.ones(n); na = max(1, int(a * SR)); e[:na] = np.linspace(0, 1, na) ** 1.5
    if n > na: e[na:] = np.exp(-d_curve * np.linspace(0, 1, n - na))
    return e
def env_shape(n, pts):
    """enveloppe par points [(temps relatif 0..1, valeur)]"""
    xs, ys = zip(*pts)
    return np.interp(np.linspace(0, 1, n), xs, ys)
def sine_sweep(f0, f1, d, curve=1.0, vib=0.0, vib_hz=6.0):
    tt = t(d); f = f0 + (f1 - f0) * (tt / d) ** curve
    f = f * (1 + vib * np.sin(2 * np.pi * vib_hz * tt))
    return np.sin(2 * np.pi * np.cumsum(f) / SR)
def tri(freq, d):
    """onde triangle douce (son « jeu vidéo » sans agressivité)"""
    ph = (t(d) * freq) % 1.0
    return 4 * np.abs(ph - 0.5) - 1
def band_sweep(x, f0, f1, q=0.35, steps=60):
    """filtre passe-bande qui glisse de f0 à f1 (par morceaux fondus)"""
    n = len(x); out = np.zeros(n); seg = n // steps + 1; pad = 2048
    win = np.hanning(2 * seg)
    for i in range(steps):
        a = i * seg - seg // 2
        lo_i, hi_i = max(0, a), min(n, a + 2 * seg)
        if lo_i >= hi_i: continue
        fc = f0 * (f1 / f0) ** (i / max(1, steps - 1))
        src0 = max(0, lo_i - pad)
        y = bp(x[src0:hi_i], fc * (1 - q), fc * (1 + q))[lo_i - src0:]
        w = win[(lo_i - a):(lo_i - a) + len(y)]
        out[lo_i:lo_i + len(y)] += y * w
    return out
def pluck(freq, d, rng, damp=0.996, bright=0.5):
    """corde pincée (Karplus-Strong) : grappin, corde"""
    n = int(d * SR); p = max(2, int(SR / freq))
    buf = rng.uniform(-1, 1, p) * bright + lp(rng.uniform(-1, 1, p), 2000) * (1 - bright)
    out = np.zeros(n)
    for i in range(n):
        out[i] = buf[i % p]
        buf[i % p] = damp * 0.5 * (buf[i % p] + buf[(i + 1) % p])
    return out
def bell(freq, d, rng, decay=4.5, partials=((1, 1), (2.0, .45), (3.01, .18), (4.17, .1), (5.43, .05))):
    tt = t(d)
    y = sum(a * np.sin(2 * np.pi * freq * m * tt + rng.uniform(0, 6)) * np.exp(-decay * m ** 0.6 * tt)
            for m, a in partials)
    na = int(0.002 * SR); y[:na] *= np.linspace(0, 1, na)
    return y
def reverb(x, wet=0.25, size=1.0):
    """petite salle (4 filtres en peigne + 2 passe-tout, à la Schroeder)"""
    def comb(x, ms, g):
        dl = int(ms * size * SR / 1000); y = np.copy(x)
        for i in range(dl, len(y)): y[i] += g * y[i - dl]
        return y
    def allpass(x, ms, g):
        dl = int(ms * SR / 1000); y = np.zeros_like(x)
        for i in range(len(x)):
            xd = x[i - dl] if i >= dl else 0.0
            yd = y[i - dl] if i >= dl else 0.0
            y[i] = -g * x[i] + xd + g * yd
        return y
    tail = np.concatenate([x, np.zeros(int(0.6 * size * SR))])
    c = sum(comb(tail, ms, g) for ms, g in ((29.7, .78), (37.1, .76), (41.1, .74), (43.7, .72))) / 4
    c = allpass(allpass(c, 5.0, .7), 1.7, .7)
    c = lp(c, 6000)
    dry = np.concatenate([x, np.zeros(len(tail) - len(x))])
    return dry * (1 - wet) + c * wet
def norm(x, peak): return x / (np.max(np.abs(x)) or 1) * peak
def fade(x, fi=0.003, fo=0.03):
    x = x.copy(); a, b = int(fi * SR), int(fo * SR)
    if a: x[:a] *= np.linspace(0, 1, a)
    if b: x[-b:] *= np.linspace(1, 0, b)
    return x
def loopable(x, xf=0.6):
    n = int(xf * SR); w = np.sin(np.linspace(0, np.pi / 2, n)) ** 2
    y = x[:-n].copy(); y[:n] = x[:n] * w + x[-n:] * (1 - w)
    return y
def save(name, x, peak, loop=False):
    # pas de fondu sur une boucle : il ferait un « trou » à chaque tour
    x = norm(x if loop else fade(x), peak)
    wavfile.write(os.path.join(OUT, name + '.wav'), SR, (np.clip(x, -1, 1) * 32767).astype(np.int16))
def variants(name, fn, peak, k=3):
    for i in range(k):
        save('%s_%02d' % (name, i + 1), fn(np.random.default_rng(1000 + 17 * i + len(name)), i), peak)
def note(n):  # demi-tons depuis le la 440
    return 440.0 * 2 ** (n / 12)


# --- les sons ---------------------------------------------------------------
def pump(r, i):
    """PUMP : Pinpouin pousse sur ses pattes (« whoump » sourd + neige tassée)"""
    d = 0.32; n = int(d * SR)
    f0 = 120 * (1 + 0.06 * (i - 1))
    body = sine_sweep(f0, f0 * 0.55, d, curve=0.6) * env_ad(n, 0.008, 7.0)
    snow = bp(white(d, r), 900, 3200) * env_ad(n, 0.004, 14.0) * 0.5
    crunch = lp(white(d, r) * (r.uniform(0, 1, n) > 0.985), 5000) * env_ad(n, 0.001, 9.0) * 0.6
    return body + snow + crunch

def boost(r, i):
    """flèches de boost : souffle qui monte + note qui grimpe (turbo)"""
    d = 0.75; n = int(d * SR)
    air = band_sweep(white(d, r), 350, 4200 + 400 * i, q=0.4) * env_shape(n, [(0, 0), (.12, 1), (.7, .8), (1, 0)])
    tone = (sine_sweep(260, 880, d, curve=1.6, vib=0.012, vib_hz=11) * 0.5 +
            sine_sweep(520, 1760, d, curve=1.6) * 0.18) * env_shape(n, [(0, 0), (.08, .7), (.75, .6), (1, 0)])
    return reverb(air * 0.9 + tone * 0.55, wet=0.18, size=0.7)

def combo(r, i):
    """combo de figures : deux notes vives (tierce majeure), un peu plus haut par variante"""
    base = 7 + 2 * i      # mi5, fa#5, sol#5
    y = np.zeros(int(0.6 * SR))
    for k, (st, at) in enumerate(((base, 0.0), (base + 4, 0.075), (base + 7, 0.15))):
        b = bell(note(st), 0.45, r, decay=6.0) * (0.85 if k < 2 else 1.0)
        s = int(at * SR); y[s:s + len(b)] += b[:len(y) - s]
    sparkle = hp(white(0.6, r), 7000) * env_ad(len(y), 0.01, 10) * 0.08
    return reverb(y + sparkle, wet=0.22, size=0.8)

def record(r, i):
    """record battu : petite fanfare (do-mi-sol-do) en triangle + cloches"""
    seq = [(3, 0.0), (7, 0.11), (10, 0.22), (15, 0.36)] if i == 0 else [(5, 0.0), (9, 0.11), (12, 0.22), (17, 0.36)]
    d = 1.35; y = np.zeros(int(d * SR))
    for k, (st, at) in enumerate(seq):
        last = k == len(seq) - 1
        dur = 0.9 if last else 0.22
        nn = int(dur * SR)
        v = (tri(note(st), dur) * 0.5 + bell(note(st + 12), dur, r, decay=5.0) * 0.35)
        v *= env_shape(nn, [(0, 0), (.02, 1), (.6 if last else .5, .7), (1, 0)])
        if last:
            v *= 1 + 0.15 * np.sin(2 * np.pi * 5.5 * t(dur))   # léger vibrato final
        s = int(at * SR); y[s:s + nn] += v[:len(y) - s]
    return reverb(y, wet=0.28, size=1.0)

def bonus_fin(r, i):
    """fin des 30 s de bonus : trois cloches qui descendent, posées"""
    y = np.zeros(int(1.1 * SR))
    for k, st in enumerate((12, 7, 3)):
        b = bell(note(st), 0.8, r, decay=4.0) * (0.9 if k < 2 else 1.0)
        s = int(k * 0.16 * SR); y[s:s + len(b)] += b[:len(y) - s]
    return reverb(y, wet=0.3, size=1.1)

def reapparition(r, i):
    """réapparition : scintillement magique qui monte + souffle"""
    d = 0.7; n = int(d * SR); y = np.zeros(n)
    steps = (0, 4, 7, 12, 16) if i != 1 else (2, 5, 9, 14, 17)
    for k, st in enumerate(steps):
        b = bell(note(st + 12), 0.4, r, decay=7.0) * (0.5 + 0.12 * k)
        s = int(k * 0.06 * SR); y[s:s + len(b)] += b[:n - s]
    swell = band_sweep(white(d, r), 1500, 7000, q=0.3) * env_shape(n, [(0, 0), (.35, .5), (1, 0)]) * 0.5
    return reverb(y + swell, wet=0.3, size=0.9)

def grappin_lacher(r, i):
    """on lâche le grappin : corde qui se détend (pincée) + petit souffle"""
    d = 0.45; n = int(d * SR)
    s = pluck(150 + 25 * i, d, r, damp=0.993, bright=0.35) * env_ad(n, 0.002, 4.0)
    s = lp(s, 3500)
    air = band_sweep(white(d, r), 2500, 900, q=0.35) * env_ad(n, 0.01, 7.0) * 0.35
    return s + air

def rotation(r, i):
    """rotation en l'air : « swish » court, comme un bâton qu'on fait tourner"""
    d = 0.28; n = int(d * SR)
    f0, f1 = (700, 2600) if i % 2 == 0 else (2600, 900)
    x = band_sweep(white(d, r), f0 * (1 + 0.1 * i), f1, q=0.25) * env_shape(n, [(0, 0), (.35, 1), (1, 0)])
    return x

def ui_ok(r, i):
    """validation dans les menus : deux petites notes qui montent (douces)"""
    y = np.zeros(int(0.32 * SR))
    for k, st in enumerate((12, 19)):
        dur = 0.16; nn = int(dur * SR)
        v = (tri(note(st), dur) * 0.6 + np.sin(2 * np.pi * note(st + 12) * t(dur)) * 0.2) * env_ad(nn, 0.004, 6.0)
        s = int(k * 0.07 * SR); y[s:s + nn] += v[:len(y) - s]
    return reverb(y, wet=0.15, size=0.5)

def manual_gagne(r, i):
    """manual encaissé : « ding-ding » de pièces"""
    y = np.zeros(int(0.7 * SR))
    for k, st in enumerate((19 + i, 26 + i)):
        b = bell(note(st), 0.5, r, decay=6.5, partials=((1, 1), (2.76, .5), (5.4, .2), (8.9, .08)))
        s = int(k * 0.09 * SR); y[s:s + len(b)] += b[:len(y) - s]
    return reverb(y, wet=0.2, size=0.6)


# --- boucles (bouclables sans clic) ------------------------------------------
def vent_boucle(r):
    """vent de la glisse : souffle qui ondule lentement"""
    d = 9.0; n = int(d * SR); tt = t(d)
    b = brown(d, r)
    lfo = 0.65 + 0.35 * np.sin(2 * np.pi * tt / 3.0) * np.sin(2 * np.pi * tt / 4.5 + 1)
    x = band_sweep(white(d, r), 500, 900, q=0.6, steps=30) * 0.5 + lp(b, 900) * 0.8
    whistle = bp(white(d, r), 1400, 1700, 4) * (0.5 + 0.5 * np.sin(2 * np.pi * tt / 2.25)) * 0.25
    return loopable((x + whistle) * lfo, 1.0)

def vitesse_boucle(r):
    """très grande vitesse : souffle aigu qui « flotte » (vibration de l'air)"""
    d = 5.0; tt = t(d)
    x = bp(white(d, r), 1800, 6000) * (0.7 + 0.3 * np.sin(2 * np.pi * 9.0 * tt))
    x += lp(brown(d, r), 400) * 0.6
    return loopable(x, 0.8)

def ambiance_vent(r):
    """ambiance : grand vent lointain sur la montagne, très grave"""
    d = 12.0; tt = t(d)
    # (pas trop grave non plus : un haut-parleur de téléphone ne rend rien sous ~200 Hz)
    x = lp(brown(d, r), 450) * (0.75 + 0.25 * np.sin(2 * np.pi * tt / 6.0))
    x += bp(white(d, r), 300, 900) * 0.18 * (0.5 + 0.5 * np.sin(2 * np.pi * tt / 4.0 + 2))
    return loopable(x, 1.5)

def manual_boucle(r):
    """manual : les griffes frottent la neige (grain régulier)"""
    d = 3.0; n = int(d * SR); tt = t(d)
    grain = (r.uniform(0, 1, n) > 0.93).astype(float) * r.uniform(0.3, 1, n)
    x = bp(white(d, r), 2200, 6500) * 0.35 + bp(grain, 1500, 5000) * 0.9
    x *= 0.8 + 0.2 * np.sin(2 * np.pi * 4.0 * tt)
    return loopable(x, 0.4)


if __name__ == "__main__":
    variants('pump', pump, 0.55)
    variants('boost', boost, 0.55, k=1)
    variants('combo', combo, 0.5)
    variants('record', record, 0.55, k=2)
    variants('bonus_fin', bonus_fin, 0.5, k=1)
    variants('reapparition', reapparition, 0.5)
    variants('grappin_lacher', grappin_lacher, 0.5)
    variants('rotation', rotation, 0.4)
    variants('ui_ok', ui_ok, 0.4, k=1)
    variants('manual_gagne', manual_gagne, 0.5)
    for name, fn, peak in (('vent_boucle', vent_boucle, 0.45), ('vitesse_boucle', vitesse_boucle, 0.4),
                           ('ambiance_vent', ambiance_vent, 0.4), ('manual_boucle', manual_boucle, 0.35)):
        save(name, fn(np.random.default_rng(len(name) * 7)), peak, loop=True)
    print("ok", sorted(os.listdir(OUT)))
