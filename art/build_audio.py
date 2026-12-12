# Процедурные звуки и музыка «Крох»: всё синтезируется с нуля (numpy), без чужих сэмплов.
# Запуск: blender -b --factory-startup -P art/build_audio.py
import os
import struct
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "assets", "audio")
OUT = os.path.normpath(OUT)
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(20261212)


# ---------------------------------------------------------------- базовые блоки

def T(d):
    return np.arange(int(round(d * SR))) / SR


def silence(d):
    return np.zeros(int(round(d * SR)))


def noise(d):
    return rng.standard_normal(int(round(d * SR)))


def filt(x, lo=None, hi=None, order=2):
    """Фильтр Баттерворта по модулю, через БПФ (нулевая фаза)."""
    n = len(x)
    if n == 0:
        return x
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    H = np.ones_like(f)
    if lo:
        H *= 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1e-3)) ** (2 * order))
    if hi:
        H *= 1.0 / np.sqrt(1.0 + (f / hi) ** (2 * order))
    return np.fft.irfft(X * H, n)


def expdec(t, tau):
    return np.exp(-t / tau)


def att(t, a):
    return np.clip(t / max(a, 1e-4), 0.0, 1.0)


def sweep(f0, f1, d, curve="exp"):
    t = T(d)
    if curve == "exp":
        f = f0 * (f1 / f0) ** (t / d)
    else:
        f = f0 + (f1 - f0) * t / d
    return np.sin(2 * np.pi * np.cumsum(f) / SR), t


def place(dst, src, at):
    i = int(round(at * SR))
    if i >= len(dst):
        return dst
    j = min(len(dst), i + len(src))
    dst[i:j] += src[: j - i]
    return dst


def fade(x, a=0.005, r=0.02):
    n = len(x)
    e = np.ones(n)
    na, nr = int(a * SR), int(r * SR)
    if na:
        e[:na] = np.linspace(0, 1, na)
    if nr:
        e[-nr:] *= np.linspace(1, 0, nr)
    return x * e


def ir(decay=1.8, damp=5200.0, n_ch=2, pre=0.015):
    n = int((decay * 1.15 + pre) * SR)
    t = np.arange(n) / SR
    env = np.exp(-6.9 * t / decay)
    out = []
    for _ in range(n_ch):
        h = filt(rng.standard_normal(n), lo=180, hi=damp) * env
        h[: int(pre * SR)] = 0.0
        out.append(h / np.sqrt(np.sum(h ** 2)))
    return out


def reverb(x, wet=0.3, decay=1.8, damp=5200.0, circular=False):
    """Свёртка с синтетическим откликом комнаты. circular=True — хвост
    заворачивается в начало: идеальная бесшовная петля."""
    if x.ndim == 1:
        x = np.stack([x, x], axis=1)
    hs = ir(decay, damp, 2)
    out = np.zeros_like(x) if circular else np.zeros((len(x) + len(hs[0]), 2))
    for c in range(2):
        h = hs[c]
        if circular:
            n = len(x)
            hh = np.zeros(n)
            for k in range(0, len(h), n):
                seg = h[k:k + n]
                hh[: len(seg)] += seg
            y = np.fft.irfft(np.fft.rfft(x[:, c]) * np.fft.rfft(hh), n)
            out[:, c] = x[:, c] * (1 - wet) + y * wet * 2.2
        else:
            n = len(x) + len(h)
            y = np.fft.irfft(np.fft.rfft(x[:, c], n) * np.fft.rfft(h, n), n)
            out[: len(x), c] += x[:, c] * (1 - wet)
            out[:, c] += y * wet * 2.2
    return out


def write(name, x, loop=False, peak=0.89):
    x = np.asarray(x, dtype=np.float64)
    if x.ndim == 1:
        x = x[:, None]
    m = float(np.max(np.abs(x))) or 1.0
    x = x / m * peak
    pcm = (np.clip(x, -1, 1) * 32767.0).astype("<i2")
    ch = x.shape[1]
    data = pcm.tobytes()
    frames = len(pcm)
    fmt = struct.pack("<4sIHHIIHH", b"fmt ", 16, 1, ch, SR, SR * ch * 2, ch * 2, 16)
    chunks = fmt + struct.pack("<4sI", b"data", len(data)) + data
    if loop:
        smpl = struct.pack("<9I", 0, 0, int(1e9 / SR), 60, 0, 0, 0, 1, 0)
        smpl += struct.pack("<6I", 0, 0, 0, frames - 1, 0, 0)
        chunks += struct.pack("<4sI", b"smpl", len(smpl)) + smpl
    with open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.write(struct.pack("<4sI4s", b"RIFF", 4 + len(chunks), b"WAVE"))
        f.write(chunks)
    print("  %-14s %5.2f c  %s" % (name, frames / SR, "петля" if loop else ""))


def wrap(x, n):
    """Всё, что звучит после конца петли, переносим в её начало."""
    y = x[:n].copy()
    k = n
    while k < len(x):
        seg = x[k:k + n]
        y[: len(seg)] += seg
        k += n
    return y


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12.0)


# ---------------------------------------------------------------- шаги, прыжок

def step(seed):
    r = np.random.default_rng(seed)
    d = 0.09
    t = T(d)
    body = filt(r.standard_normal(len(t)), lo=90, hi=r.uniform(1300, 2100)) * expdec(t, 0.014) * att(t, 0.0015)
    tick = filt(r.standard_normal(len(t)), lo=2600, hi=5200) * expdec(t, 0.0035) * 0.35
    thump = np.sin(2 * np.pi * r.uniform(150, 190) * t) * expdec(t, 0.02) * 0.5
    return fade(body + tick + thump, 0.0005, 0.02)


def jump():
    s, t = sweep(240, 520, 0.12)
    hup = s * att(t, 0.01) * expdec(t, 0.05) * 0.6
    w = filt(noise(0.2), lo=500, hi=3000)
    tw = T(0.2)
    w *= np.sin(np.pi * np.clip(tw / 0.2, 0, 1)) ** 2 * 0.35
    x = silence(0.25)
    place(x, w, 0.0)
    place(x, hup, 0.0)
    return fade(x)


def land():
    s, t = sweep(150, 62, 0.16)
    th = s * expdec(t, 0.045) * att(t, 0.002)
    cl = filt(noise(0.05), lo=200, hi=1600) * expdec(T(0.05), 0.008) * 0.6
    x = silence(0.2)
    place(x, th, 0.0)
    place(x, cl, 0.0)
    return fade(x, 0.0005, 0.03)


# ---------------------------------------------------------------- предметы

def pickup():
    x = silence(0.28)
    for i, (f0, f1) in enumerate([(620, 760), (930, 1180)]):
        s, t = sweep(f0, f1, 0.09)
        e = att(t, 0.006) * expdec(t, 0.05)
        tone = (s + 0.25 * np.sin(2 * np.pi * np.cumsum(np.full(len(t), f1 * 2.0)) / SR)) * e
        place(x, tone * (0.9 - i * 0.2), i * 0.06)
    return fade(x)


def whoosh(d=0.32, f0=600, f1=2400):
    n = noise(d)
    t = T(d)
    bands = [filt(n, lo=f * 0.6, hi=f * 1.4) for f in np.geomspace(f0, f1, 6)]
    pos = t / d * (len(bands) - 1)
    y = np.zeros_like(t)
    for i, b in enumerate(bands):
        y += b * np.clip(1 - np.abs(pos - i), 0, 1)
    env = np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.6
    return fade(y * env)


def clink(base=2350.0, seed=0):
    r = np.random.default_rng(seed)
    d = 0.45
    t = T(d)
    y = np.zeros_like(t)
    for ratio, amp, tau in [(1.0, 1.0, 0.16), (1.647, 0.6, 0.1), (2.52, 0.45, 0.06), (3.45, 0.3, 0.035)]:
        f = base * ratio * r.uniform(0.98, 1.02)
        y += amp * np.sin(2 * np.pi * f * t + r.uniform(0, 6.28)) * expdec(t, tau)
    y += filt(r.standard_normal(len(t)), lo=1500, hi=9000) * expdec(t, 0.003) * 0.8
    return fade(y * att(t, 0.0005), 0.0, 0.05)


# ---------------------------------------------------------------- пайка, ток

def crackles(d, rate, tau=0.002, lo=1800, hi=9000, seed=1):
    r = np.random.default_rng(seed)
    y = silence(d)
    n = r.poisson(rate * d)
    pulse_t = T(0.02)
    base = filt(r.standard_normal(len(pulse_t)), lo=lo, hi=hi)
    for _ in range(n):
        a = r.uniform(0.2, 1.0) ** 2
        k = r.uniform(0.5, 1.5)
        p = base * expdec(pulse_t, tau * k) * a * (1 if r.random() > 0.5 else -1)
        place(y, p, r.uniform(0, d))
    return y


def solder():
    d = 1.9
    t = T(d)
    hiss = filt(noise(d), lo=2200, hi=9500)
    mod = filt(noise(d), hi=28)
    mod = 0.55 + 0.45 * np.tanh(mod / (np.std(mod) + 1e-9))
    sizzle = hiss * mod * 0.28
    cr = crackles(d, 55, seed=5) * 1.1
    env = att(t, 0.12) * np.clip((d - t) / 0.35, 0, 1)
    low = filt(noise(d), lo=120, hi=700) * 0.08
    return fade((sizzle + cr + low) * env)


def power_click():
    x = silence(0.45)
    for at, a in [(0.0, 1.0), (0.2, 0.55)]:
        s, t = sweep(180, 85, 0.08)
        th = s * expdec(t, 0.022) * att(t, 0.001)
        cl = filt(noise(0.03), lo=1100, hi=4200) * expdec(T(0.03), 0.004)
        place(x, th * a, at)
        place(x, cl * 0.7 * a, at)
    return fade(x, 0.0, 0.05)


def burn():
    d = 2.6
    x = silence(d)
    t = T(0.04)
    place(x, filt(noise(0.04), lo=80, hi=12000) * expdec(t, 0.006) * 1.6, 0.0)
    s, tb = sweep(120, 38, 0.6)
    place(x, s * expdec(tb, 0.16) * 1.2, 0.0)
    place(x, clink(4300, seed=9) * 0.35, 0.03)
    tail = crackles(2.2, 70, seed=11) * np.exp(-T(2.2) / 0.7)
    fizz = filt(noise(2.2), lo=3000, hi=10000) * np.exp(-T(2.2) / 0.5) * 0.25
    place(x, tail + fizz, 0.06)
    return fade(x, 0.0, 0.2)


def dim():
    d = 1.4
    t = T(d)
    f = 118 - 30 * (t / d)
    ph = 2 * np.pi * np.cumsum(f) / SR
    sq = sum(np.sin(k * ph) / k for k in range(1, 16, 2))
    buzz = filt(sq, lo=60, hi=1800) * (0.6 + 0.4 * np.sin(2 * np.pi * 7 * t)) * np.exp(-t / 0.55) * att(t, 0.02)
    cr = crackles(d, 18, seed=3) * np.exp(-t / 0.6) * 0.5
    return fade(buzz * 0.5 + cr)


def ir_pulse():
    s, t = sweep(1900, 950, 0.12)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 30 * t)
    y = s * vib * att(t, 0.008) * expdec(t, 0.045)
    y += 0.2 * np.sin(2 * np.pi * 3800 * t) * expdec(t, 0.02)
    return fade(y)


def tv_on():
    d = 1.2
    x = silence(d)
    s, t = sweep(95, 60, 0.12)
    place(x, s * expdec(t, 0.04) * 0.9, 0.0)
    st = filt(noise(0.5), lo=500, hi=7000) * np.exp(-T(0.5) / 0.15) * att(T(0.5), 0.01) * 0.5
    place(x, st, 0.02)
    tw = T(1.0)
    whine = np.sin(2 * np.pi * 7800 * tw) * att(tw, 0.05) * np.exp(-tw / 0.4) * 0.05
    place(x, whine, 0.05)
    return fade(x, 0.0, 0.1)


def radio():
    d = 0.32
    x = silence(d)
    tq = T(0.15)
    sq = filt(noise(0.15), lo=1100, hi=4200) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 55 * tq)))
    sq *= att(tq, 0.005) * np.clip((0.15 - tq) / 0.04, 0, 1)
    place(x, sq * 0.55, 0.0)
    tb = T(0.08)
    ph = 2 * np.pi * 1400 * tb
    beep = (np.sin(ph) + 0.2 * np.sin(3 * ph)) * att(tb, 0.004) * np.clip((0.08 - tb) / 0.01, 0, 1)
    place(x, beep * 0.5, 0.17)
    return fade(x)


def notebook():
    d = 0.6
    x = silence(d)
    at = 0.0
    for i in range(4):
        dd = rng.uniform(0.03, 0.07)
        b = filt(noise(dd), lo=900, hi=7000) * np.sin(np.pi * np.clip(T(dd) / dd, 0, 1))
        place(x, b * rng.uniform(0.4, 1.0), at)
        at += rng.uniform(0.04, 0.09)
    th = filt(noise(0.08), lo=80, hi=900) * expdec(T(0.08), 0.02)
    place(x, th * 0.8, at + 0.02)
    return fade(x)


def ui(f=1200.0):
    t = T(0.07)
    y = np.sin(2 * np.pi * f * t) * expdec(t, 0.015) * att(t, 0.002)
    y += filt(noise(0.07), lo=2000, hi=8000) * expdec(t, 0.002) * 0.3
    return fade(y)


# ---------------------------------------------------------------- инструменты

def mbox(freq, dur, vel=1.0):
    """Музыкальная шкатулка / челеста."""
    t = T(dur)
    y = np.zeros_like(t)
    for ratio, amp, tau in [(1.0, 1.0, 1.4), (2.0, 0.22, 0.7), (3.0, 0.07, 0.35), (4.07, 0.1, 0.18), (2.76, 0.05, 0.25)]:
        f = freq * ratio
        if f > 16000:
            continue
        y += amp * np.sin(2 * np.pi * f * t) * np.exp(-t / tau)
    y *= att(t, 0.003)
    y += filt(rng.standard_normal(len(t)), lo=3000, hi=12000) * np.exp(-t / 0.002) * 0.05
    return fade(y * vel, 0.0, 0.05)


def marimba(freq, dur, vel=1.0):
    t = T(dur)
    y = np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.35)
    y += 0.35 * np.sin(2 * np.pi * freq * 4.0 * t) * np.exp(-t / 0.06)
    y += 0.08 * np.sin(2 * np.pi * freq * 9.9 * t) * np.exp(-t / 0.02)
    return fade(y * att(t, 0.002) * vel, 0.0, 0.03)


def pluck(freq, dur, vel=1.0):
    t = T(dur)
    y = np.zeros_like(t)
    for k in range(1, 7):
        y += np.sin(2 * np.pi * freq * k * t) / k ** 1.6 * np.exp(-t * (2.2 + k * 1.5))
    return fade(y * att(t, 0.004) * vel, 0.0, 0.05)


def pad_chord(freqs, dur):
    t = T(dur)
    y = np.zeros_like(t)
    for f in freqs:
        for det in (-0.004, 0.0, 0.0045):
            ff = f * (1 + det)
            ph = rng.uniform(0, 6.28)
            for k in range(1, 9):
                if ff * k > 6000:
                    break
                y += np.sin(2 * np.pi * ff * k * t + ph * k) / k
    env = np.clip(t / 0.9, 0, 1) * np.clip((dur - t) / 1.0, 0, 1)
    return filt(y, hi=1100, order=1) * env


def bass(freq, dur, vel=1.0):
    t = T(dur)
    y = np.sin(2 * np.pi * freq * t) + 0.15 * np.sin(4 * np.pi * freq * t)
    return fade(y * att(t, 0.01) * np.exp(-t / 0.9) * vel, 0.0, 0.08)


# ---------------------------------------------------------------- музыка

CHORDS = {
    "F": [53, 57, 60], "Am": [57, 60, 64], "Bb": [58, 62, 65], "Dm": [50, 53, 57], "Gm": [55, 58, 62],
    "C": [48, 52, 55], "C7": [48, 52, 58], "Bbm": [58, 61, 65],
}


def lullaby():
    """Колыбельная «Крохи» (3/4, 76 уд/мин, 16 тактов) — оригинальная мелодия."""
    bpm = 76.0
    beat = 60.0 / bpm
    bars = ["F", "Am", "Bb", "F", "Dm", "Gm", "C", "C7", "F", "Am", "Bb", "Bbm", "F", "C", "F", "C"]
    melody = [
        [(69, 2), (72, 1)], [(76, 2), (74, 1)], [(74, 1), (72, 1), (70, 1)], [(69, 3)],
        [(69, 1), (74, 1), (77, 1)], [(79, 2), (77, 1)], [(76, 1), (74, 1), (72, 1)], [(70, 2), (72, 1)],
        [(69, 2), (72, 1)], [(76, 2), (79, 1)], [(77, 1), (76, 1), (74, 1)], [(73, 3)],
        [(72, 1), (69, 1), (72, 1)], [(74, 2), (76, 1)], [(77, 3)], [(72, 1), (70, 1), (67, 1)],
    ]
    total = beat * 3 * len(bars)
    n_loop = int(round(total * SR))
    L = silence(total + 4.0)
    R = silence(total + 4.0)
    for b, ch in enumerate(bars):
        t0 = b * beat * 3
        notes = CHORDS[ch]
        # бас на первую долю
        root = notes[0] - 12 if notes[0] >= 50 else notes[0]
        bs = bass(midi(root - 12 + 12), beat * 2.8, 0.55)
        place(L, bs, t0)
        place(R, bs, t0)
        # тихие переборы на 2 и 3 долю
        for k, n in enumerate([notes[1] + 12, notes[2] + 12]):
            p = pluck(midi(n), beat * 1.6, 0.22 + 0.04 * rng.random())
            tt = t0 + beat * (k + 1) + rng.uniform(-0.006, 0.006)
            place(L, p * (0.8 if k == 0 else 1.0), tt)
            place(R, p * (1.0 if k == 0 else 0.8), tt)
        # подложка
        pd = pad_chord([midi(n) for n in notes], beat * 3 + 1.0) * 0.045
        place(L, pd, t0)
        place(R, pd, t0)
        # мелодия
        tt = t0
        for n, dur in melody[b]:
            v = 0.78 + 0.12 * rng.random()
            m = mbox(midi(n), max(dur * beat + 1.2, 1.8), v)
            j = rng.uniform(-0.008, 0.008)
            place(L, m * 0.95, tt + j)
            place(R, m * 1.0, tt + j + 0.004)
            tt += dur * beat
    # хвосты нот, вылезшие за конец, заворачиваем в начало — бесшовная петля
    x = np.stack([wrap(L, n_loop), wrap(R, n_loop)], axis=1)
    return reverb(x, wet=0.38, decay=2.6, damp=4200, circular=True)


def cartoon():
    """Весёлая мелодия мультика из телевизора (2/4, 132 уд/мин)."""
    bpm = 132.0
    e = 60.0 / bpm / 2  # восьмая
    mel = [72, 76, 79, 76, 77, 81, 79, None, 76, 79, 84, 79, 81, 79, 76, None,
           74, 77, 81, 77, 79, 83, 81, 79, 76, 74, 72, 76, 74, 67, 72, None]
    bass_line = [48, 55, 53, 55, 48, 55, 53, 55, 50, 57, 55, 59, 48, 55, 43, 48]
    total = e * len(mel)
    x = silence(total + 0.5)
    for i, n in enumerate(mel):
        if n is None:
            continue
        place(x, marimba(midi(n), 0.5, 0.8 + 0.2 * rng.random()), i * e)
    for i, n in enumerate(bass_line):
        place(x, pluck(midi(n), 0.3, 0.6), i * 2 * e)
        if i % 2 == 1:
            # «ум-па»: щелчок на слабую долю
            place(x, filt(noise(0.03), lo=3000, hi=9000) * expdec(T(0.03), 0.005) * 0.25, i * 2 * e + e)
    x = wrap(x, int(round(total * SR)))
    return reverb(x, wet=0.18, decay=0.9, damp=6000, circular=True)


def success():
    x = silence(3.2)
    for i, n in enumerate([65, 69, 72, 77, 81]):
        place(x, mbox(midi(n + 12), 2.4, 0.9 - i * 0.05), i * 0.11)
    for n in [77, 81, 84]:
        place(x, mbox(midi(n + 12), 2.6, 0.35), 0.62)
    return reverb(x, wet=0.35, decay=2.2, damp=6000)


def fail():
    x = silence(1.6)
    for i, n in enumerate([64, 60]):
        place(x, pluck(midi(n), 1.0, 0.8), i * 0.22)
    return reverb(x, wet=0.25, decay=1.2)


def ambience():
    """Ночная комната: тихий шум, гул холодильника, часы. 24 с, бесшовно."""
    d = 24.0
    t = T(d)
    n = len(t)
    room = np.stack([filt(rng.standard_normal(n), lo=40, hi=520, order=1) for _ in range(2)], axis=1) * 0.06
    hum = (np.sin(2 * np.pi * 50 * t) * 0.5 + np.sin(2 * np.pi * 100 * t) * 0.3 + np.sin(2 * np.pi * 150 * t) * 0.12)
    hum *= 0.012 * (0.8 + 0.2 * np.sin(2 * np.pi * t / d))
    x = room + hum[:, None]
    for s in range(int(d)):
        f = 3100 if s % 2 == 0 else 2500
        tk = T(0.03)
        tick = (np.sin(2 * np.pi * f * tk) * 0.5 + filt(noise(0.03), lo=1500, hi=6000) * 0.5) * expdec(tk, 0.004) * 0.05
        place(x[:, 0], tick * 0.9, s + 0.0)
        place(x[:, 1], tick * 0.6, s + 0.0)
    return x


# ---------------------------------------------------------------- сборка

print("Звуки «Крох» ->", OUT)
for i in range(4):
    write("step_%d" % (i + 1), step(100 + i), peak=0.7)
write("jump", jump(), peak=0.6)
write("land", land(), peak=0.75)
write("pickup", pickup(), peak=0.7)
write("throw", whoosh(0.34, 500, 2600), peak=0.6)
write("clink", clink(2350, 2), peak=0.7)
write("desolder", clink(3100, 4) * 0.6 + np.pad(filt(noise(0.2), lo=300, hi=3000) * expdec(T(0.2), 0.03), (0, int(0.45 * SR) - int(0.2 * SR))), peak=0.7)
write("solder", solder(), peak=0.6)
write("power_click", power_click(), peak=0.85)
write("burn", burn(), peak=0.95)
write("dim", dim(), peak=0.6)
write("ir_pulse", ir_pulse(), peak=0.45)
write("tv_on", tv_on(), peak=0.7)
write("radio", radio(), peak=0.55)
write("notebook", notebook(), peak=0.6)
write("ui_select", ui(1250), peak=0.5)
write("ui_back", ui(820), peak=0.5)
write("success", success(), peak=0.8)
write("fail", fail(), peak=0.6)
write("music_lullaby", lullaby(), loop=True, peak=0.8)
write("cartoon", cartoon(), loop=True, peak=0.8)
write("ambience_room", ambience(), loop=True, peak=0.5)
print("готово")
