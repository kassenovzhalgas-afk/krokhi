"""Rebuild room Foley, rides and xylophone. Run after the legacy build_audio.py.

Python with NumPy, SciPy and soundfile. All sources are generated here from resonant
modes, band-limited noise and oscillators. No samples, instruments or network needed.
"""
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal

RATE = 44100
OUT = Path(__file__).resolve().parents[2] / "game/assets/audio"
TAU = np.pi * 2
rng = np.random.default_rng(17027)
levels = {}


def grid(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def sine(t, hz, phase=0):
    return np.sin(TAU * hz * t + phase)


def glide(hz, harmonics=(1.0,)):
    phi = TAU / RATE * np.cumsum(hz)
    return sum(a * np.sin(n * phi) for n, a in enumerate(harmonics, 1))


def env(t, decay, attack=0.001, delay=0):
    time = np.maximum(t - delay, 0)
    return (1 - np.exp(-time / attack)) * np.exp(-time / decay)


def bell(t, middle, width):
    return np.exp(-0.5 * ((t - middle) / width) ** 2)


def rms(y):
    return np.sqrt(np.mean(y * y))


def air(t, lo, hi, q=4):
    """Filtered circular white noise. Periodic at the buffer length."""
    f = np.fft.rfftfreq(t.size, 1 / RATE)
    spectrum = np.fft.rfft(rng.normal(size=t.size))
    spectrum *= (1 + (f / hi) ** (2 * q)) ** -0.5
    spectrum *= (1 + (lo / np.maximum(f, 1)) ** (2 * q)) ** -0.5
    spectrum[0] = 0
    y = np.fft.irfft(spectrum, n=t.size)
    return y / rms(y)


def modes(t, partials, delay=0, attack=0.001):
    return sum(
        gain * sine(t - delay, hz) * env(t, decay, attack, delay)
        for hz, gain, decay in partials
    )


def interior(y, wet):
    """Small wooden room. Different early reflection paths, nearly mono low end."""
    t = grid(0.32)
    channels = []
    for bounces in [(0.009, 0.026, 0.037), (0.013, 0.022, 0.041)]:
        ir = 0.017 * air(t, 460, 5300) * env(t, 0.047, 0.013, 0.019)
        for time, amount in zip(bounces, [0.83, -0.52, 0.41]):
            ir[round(time * RATE)] += amount
        tail = signal.fftconvolve(y, ir)[:len(y)]
        channels.append(y + wet * tail)
    return np.column_stack(channels)


def save(key, y, db=-18.5, wet=0.075, loop=False):
    # Loop sources use integer cycles, circular filters and no printed tail.
    if loop:
        y = y - y.mean()
    else:
        y = signal.sosfilt(signal.butter(2, 41, "high", fs=RATE, output="sos"), y)
        if wet:
            y = interior(y, wet)
        n = min(len(y) // 4, 660)
        fade = np.ones(len(y))
        fade[:25] = np.sin(np.linspace(0, np.pi / 2, 25)) ** 2
        fade[-n:] = np.cos(np.linspace(0, np.pi / 2, n)) ** 2
        y *= fade.reshape((-1,) + (1,) * (y.ndim - 1))
    # Balance audible sections in 20 ms windows. Protect the short first strike.
    power = y**2 if y.ndim == 1 else np.mean(y**2, axis=1)
    windows = np.mean(power[:len(y) // 882 * 882].reshape(-1, 882), axis=1)
    active = windows > np.max(windows) * 0.01
    target = 10 ** (db / 20)
    y *= target / np.sqrt(np.mean(windows[active]))
    y = np.tanh(y / 0.765) * 0.765
    assert np.isfinite(y).all() and 0.10 < abs(y).max() < 0.78, key
    if loop:
        # A seam should look like any one sample step, never a click.
        assert abs(y[0] - y[-1]) <= np.std(np.diff(y)) * 4.6, key
    path = OUT / (key + ".wav")
    sf.write(path, y, RATE, subtype="PCM_16")
    check, sr = sf.read(path)
    assert sr == RATE and check.shape == y.shape and abs(check - y).max() < 0.000031, key
    rms_db = db + 20 * np.log10(rms(check) / (target * np.sqrt(active.mean())))
    levels[key] = (len(y) / RATE, rms_db, 20 * np.log10(abs(check).max()))


def feet():
    # A heel, a softer toe a few ms later, a sole scuff and a resonant surface.
    # Independent takes rather than pitch-shifting the same transient repeatedly.
    for surface in ("", "_felt", "_shell"):
        for i, detune in enumerate((1, 0.942, 1.061, 0.977, 0.77)):
            landing = i == 4
            t = grid(0.385 if landing else 0.147)
            body = 1.45 if landing else 1.0
            delay = (0.054 if landing else 0.024) * rng.uniform(0.86, 1.14)
            punch = glide(detune * (118 + 155 * np.exp(-t / 0.012)), (1, 0.25))
            y = punch * env(t, 0.025 * body, 0.0017) * (1.1 if landing else 0.61)
            y += 0.28 * air(t, 110, 480) * env(t, 0.031 * body, 0.003, delay)
            if surface == "":
                y += modes(t, [(283 * detune, 0.8, 0.029 * body), (506, 0.5, 0.018),
                               (940, 0.36, 0.014), (1662, 0.23, 0.009)])
                y += 0.42 * air(t, 620, 3200) * env(t, 0.012, 0.0007)
                y += 0.23 * air(t, 890, 2310) * env(t, 0.015, 0.001, delay)
            elif surface == "_felt":
                y += 0.7 * air(t, 140, 605) * env(t, 0.037 * body, 0.004)
                y += 0.26 * air(t, 920, 2700) * env(t, 0.023 * body, 0.008)
                y += 0.06 * air(t, 3400, 5900) * env(t, 0.026, 0.006, delay)
            else:
                y += modes(t, [(414, 0.68, 0.025 * body), (672 * detune, 0.4, 0.021),
                               (1210, 0.33, 0.013), (2347, 0.24, 0.011)])
                y += 0.34 * air(t, 1100, 5100) * env(t, 0.008, 0.0007)
                y += modes(t, [(843, 0.47, 0.021), (1753, 0.26, 0.013)], delay)
            if landing:
                y += air(t, 310, 1780) * env(t, 0.055, 0.01) * 0.34
                y += glide(76 + 82 * np.exp(-t / 0.021)) * env(t, 0.066, 0.004)
                save("land" + surface, y, -17.0 if surface != "_felt" else -18.6)
            else:
                save(f"step{surface}_{i+1}", y, -19.7 if surface != "_felt" else -21, wet=0)

    # A light spring at takeoff. Second jump adds a short, higher catch in the air.
    for second in (False, True):
        t = grid(0.36)
        y = 0.52 * air(t, 400, 1260) * env(t, 0.045, 0.007)
        y += 0.26 * air(t, 1300, 4200) * bell(t, 0.062, 0.037)
        y += glide((156 + 310 * (1 - np.exp(-t / 0.106))) * (1.36 if second else 1),
                   (1, 0.23, 0.06)) * env(t, 0.062, 0.008)
        if second:
            y += modes(t, [(880, 0.24, 0.088), (1760, 0.09, 0.049)], 0.071)
        else:
            y += modes(t, [(220, 0.7, 0.026), (743, 0.24, 0.014)])
        save("jump_air" if second else "jump", y)


def instruments():
    # Rubber mallet + tuned wooden bars with a fourth harmonic and an inharmonic rim.
    t = grid(1.26)
    for i, midi in enumerate((72, 74, 76, 77, 79, 81, 83, 84)):
        f = 440 * 2 ** ((midi - 69) / 12)
        y = modes(t, [(f, 1.0, 0.232 - 0.007 * i), (f * 1.002, 0.24, 0.27),
                      (f * 4.01, 0.33, 0.052), (f * 7.28, 0.09, 0.017)], attack=0.0017)
        y += modes(t, [(f / 2, 0.42, 0.022), (432, 0.22, 0.037)])
        y += air(t, 880, 5000) * env(t, 0.007) * 0.28
        save(f"xylo_{i}", y, -19.5, wet=0.16)
    t = grid(0.19)
    y = modes(t, [(655, 0.78, 0.024), (1562, 0.56, 0.015), (2803, 0.23, 0.012)])
    y += air(t, 720, 4620) * env(t, 0.012) * 0.31
    y += modes(t, [(394, 0.68, 0.024), (892, 0.33, 0.02)], 0.019)
    save("wood_tap", y, -20, wet=0.047)
    # Membrane impact followed by the spring stretching and free oscillation.
    t = grid(1.03)
    y = glide(114 + 196 * np.exp(-t / 0.019), (1, 0.14)) * env(t, 0.18, 0.001)
    y += modes(t, [(186, 0.44, 0.093), (261, 0.31, 0.102), (471, 0.14, 0.059)])
    y += air(t, 340, 3740) * env(t, 0.018) * 0.34
    y += glide(197 + 280 * (1 - np.exp(-t / 0.2)) + 91 * sine(t, 7) * np.exp(-t / 0.27),
               (1, 0.33, 0.1)) * env(t, 0.195, 0.025, 0.06) * 0.68
    save("drum_boing", y, -17.4, wet=0.12)


def collisions():
    t = grid(0.47)
    for kick in (False, True):
        y = glide(111 + 87 * np.exp(-t / 0.022), (1, 0.21)) * env(t, 0.062)
        y += modes(t, [(221, 0.64, 0.08), (372, 0.37, 0.031), (615, 0.22, 0.021)])
        y += air(t, 540, 3460) * env(t, 0.013) * 0.58
        if kick:
            y += 0.43 * air(t, 240, 900) * env(t, 0.057, 0.006)
            y += 0.34 * glide(480 + 228 * sine(t, 3.4)) * env(t, 0.039, 0.008, 0.021)
        save("ball_kick" if kick else "ball_bounce", y, -17.7)
    # Flexible toy shell striking the furniture, then the axle rattles twice.
    y = glide(83 + 245 * np.exp(-t / 0.019)) * env(t, 0.074)
    y += modes(t, [(194, 0.63, 0.058), (473, 0.45, 0.048), (854, 0.31, 0.033)])
    y += air(t, 230, 4200) * env(t, 0.025) * 0.53
    for d, a in [(0.043, 0.52), (0.089, 0.31)]:
        y += a * modes(t, [(314, 0.88, 0.023), (681, 0.51, 0.025), (1960, 0.44, 0.018)], d)
    save("toy_bump", y, -17.3)


def rails():
    # Short articulated steam whistle pair with a breathing fifth.
    t = grid(1.49)
    y = np.zeros_like(t)
    for at, duration in [(0.007, 0.22), (0.356, 0.63)]:
        s = np.maximum(t - at, 0)
        pressure = (1 - np.exp(-s / 0.021)) * np.exp(-np.maximum(0, s - duration) / 0.044)
        y += air(t, 780, 4120) * pressure * 0.12
        for hz, amp in [(523.25, 0.74), (784, 0.36), (1047, 0.13)]:
            y += amp * glide(hz * (0.93 + 0.07 * pressure + 0.006 * sine(t, 5.1)),
                             (1, 0.16, 0.048)) * pressure ** 1.7
    save("train_whistle", y, -20, wet=0.15)
    t = grid(0.81)
    y = air(t, 400, 4370) * env(t, 0.136, 0.022)
    y += glide(442 + 678 * np.exp(-t / 0.13)) * bell(t, 0.134, 0.075) * 0.31
    for d in (0.32, 0.39):
        y += modes(t, [(143, 0.96, 0.051), (701, 0.35, 0.045), (1420, 0.36, 0.033)], d)
    save("train_brake", y, -19)
    # Staggered wheels and valve exhaust. Use circular time for the last tail.
    t = grid(4)
    y = 0.076 * air(t, 70, 430)
    for i in range(16):
        u = (t - 0.25 * i - rng.uniform(-0.008, 0.008)) % 4
        y += (0.49 if i % 2 else 0.75) * air(t, 106, 860) * env(u, 0.063, 0.009)
        y += 0.11 * air(t, 960, 2850) * env(u, 0.07, 0.004)
        for offset, a in [(0, 1), (0.059, 0.61)]:
            y += a * modes((u - offset) % 4, [(179, 0.55, 0.036), (392, 0.28, 0.023),
                                                 (967, 0.17, 0.015)])
    save("train_chug", y, -20.6, loop=True)


def mechanisms():
    # All mechanical loops use integer cycle counts, even for slow modulations.
    t = grid(3)
    y = air(t, 300, 2840) * (0.34 + 0.08 * sine(t, 2))
    y += air(t, 100, 650) * 0.24
    y += sine(t, 131, 0.54 * sine(t, 4)) + 0.24 * sine(t, 262)
    y += 0.19 * sine(t, 523, 0.33 * sine(t, 8)) + 0.07 * sine(t, 788)
    save("hydraulic", y, -20.8, loop=True)
    y = air(t, 260, 1600) * 0.38 + air(t, 1700, 3400) * 0.14
    roll = 0.61 + 0.15 * sine(t, 12) + 0.19 * sine(t, 23)
    y += (sine(t, 222) * 0.61 + sine(t, 450, sine(t, 3)) * 0.27 + air(t, 415, 980) * 0.28) * roll
    save("zip_whirr", y, -21, loop=True)
    y = (0.62 * sine(t, 147) + 0.19 * sine(t, 294) + 0.11 * sine(t, 735, 0.32 * sine(t, 6)))
    y *= 0.83 + 0.17 * sine(t, 27)
    y += 0.24 * air(t, 340, 1390) * (1 + 0.22 * sine(t, 45))
    save("toy_motor", y, -22, loop=True)
    # Motor mounted in an ABS chassis. Rougher than the hovering board.
    y = 0.39 * air(t, 120, 500) + 0.075 * air(t, 1040, 2430)
    for n, amp in enumerate([0.67, 0.52, 0.37, 0.11, 0.17, 0.07], 1):
        y += amp * sine(t, n * 99, n * 0.35 * sine(t, 3)) * (0.8 + 0.2 * sine(t, 33))
    y += 0.23 * sine(t, 401, 0.24 * sine(t, 11))
    save("car_engine", y, -21, loop=True)
    t = grid(0.51)
    press = (1 - np.exp(-t / 0.009)) * np.exp(-np.maximum(0, t - 0.171) / 0.034)
    y = glide(354 + 42 * press, (1, 0.57, 0.24, 0.14)) * press
    y += glide(457 + 39 * press, (0.62, 0.25, 0.19)) * press
    y += 0.34 * air(t, 900, 2890) * env(t, 0.022)
    save("car_horn", y, -20)
    # Same 2.4 s quadratic acceleration then braking as the slide tween.
    t = grid(2.4)
    v = 1 - np.abs(t / 1.2 - 1)
    y = air(t, 220, 860) * v ** 0.55 + air(t, 1120, 4380) * 0.46 * v ** 1.5
    y *= 0.94 + 0.06 * sine(t, 15)
    y += glide(137 + 318 * v, (1, 0.31)) * v * 0.44
    y += air(t, 260, 2060) * bell(t, 2.171, 0.077) * 0.61
    save("slide_glide", y, -21, wet=0.043)


def board():
    t = grid(4)
    # Paired offset induction coils; phase wobble replaces a static sine drone.
    y = 0.53 * sine(t, 73.5, 0.39 * sine(t, 1.5)) + 0.37 * sine(t, 146.75)
    y += 0.21 * sine(t, 220, 0.47 * sine(t, 4)) + 0.13 * sine(t, 293.5)
    y += air(t, 170, 930) * (0.25 + 0.052 * sine(t, 3.5)) + air(t, 1130, 3870) * 0.046
    save("hover_hum", y, -21.7, loop=True)
    t = grid(1.13)
    open_gate = bell(t, 0.306, 0.144)
    y = glide(79 + 472 * (1 - np.exp(-t / 0.32)), (1, 0.32, 0.08)) * open_gate * 0.48
    y += air(t, 350, 1530) * open_gate * 0.29
    y += air(t, 1540, 6190) * bell(t, 0.411, 0.072) * 0.16
    y += glide(71 + 97 * np.exp(-np.maximum(t - 0.402, 0) / 0.03)) * env(t, 0.127, 0.004, 0.402)
    for f, at in [(293.66, 0.007), (440, 0.101), (880, 0.285), (1174.66, 0.413)]:
        y += modes(t, [(f, 0.39, 0.153), (f * 2.013, 0.12, 0.053)], at, 0.002)
    save("hover_on", y, -19.5, wet=0.137)
    t = grid(0.77)
    y = glide(584 - 503 * np.minimum(t / 0.371, 1), (1, 0.32)) * bell(t, 0.163, 0.083) * 0.44
    y += 0.21 * air(t, 550, 2460) * bell(t, 0.146, 0.08)
    y += modes(t, [(880, 0.3, 0.117), (1770, 0.09, 0.043)])
    y += modes(t, [(293.66, 0.32, 0.122), (119, 0.71, 0.065)], 0.307)
    save("hover_off", y, -19.5, wet=0.116)
    t = grid(0.83)
    y = 0.76 * air(t, 100, 770) * env(t, 0.143, 0.011)
    y += 0.37 * air(t, 1040, 4630) * bell(t, 0.182, 0.085)
    y += glide(87 + 369 * (1 - np.exp(-t / 0.183)), (1, 0.28, 0.12)) * env(t, 0.157, 0.016)
    y += glide(72 + 75 * np.exp(-t / 0.024)) * env(t, 0.077, 0.003)
    save("hover_boost", y, -18.4, wet=0.093)
    t = grid(0.46)
    y = glide(189 + 596 * (1 - np.exp(-t / 0.154)), (1, 0.31)) * env(t, 0.079, 0.008) * 0.76
    y += air(t, 450, 2470) * bell(t, 0.096, 0.045) * 0.31
    y += modes(t, [(147, 0.82, 0.05), (329, 0.31, 0.043)])
    save("hover_jump", y, -18.9)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True, parents=True)
    feet()
    instruments()
    collisions()
    rails()
    mechanisms()
    board()
    duration, rms_values, peaks = np.array(list(levels.values())).T
    print(f"{len(levels)} WAVs, {duration.sum():.2f}s. Active RMS {rms_values.min():.1f} to "
          f"{rms_values.max():.1f} dBFS, maximum peak {peaks.max():.1f} dBFS. Round-trip OK.")
