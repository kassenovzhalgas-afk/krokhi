"""Toy workbench Foley and Krokhi OS / TV cues. Run with numpy, scipy and soundfile.

All sounds are synthesized here. No recordings, sound fonts or external samples.
Only the TV plays in a loop. Its wrap is handled by Sfx in the game.
"""
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

OUT = Path(__file__).resolve().parents[2] / 'game/assets/audio'
SR = 44100
TAU = 2 * np.pi
rng = np.random.default_rng(1857)


def time(duration):
    return np.arange(round(SR * duration)) / SR


def envelope(t, attack, decay, hold=0):
    return -np.expm1(-t / attack) * np.exp(-np.maximum(t - hold, 0) / decay)


def noise(t, lo, hi):
    filtered = sosfilt(butter(2, [lo, hi], 'bandpass', fs=SR, output='sos'), rng.normal(size=len(t)))
    return filtered / filtered.std()


def osc(freq):
    return np.sin((TAU / SR) * np.cumsum(freq))


def note(n):
    return 440 * 2 ** ((n - 69) / 12)


def strike(t, freq, decay=.04, softness=.0008, glass=False):
    # Three flexural modes of a composite shell or glass tube, plus contact.
    modes = ((1, 1), (2.72, .38), (4.21, .22)) if glass else ((1, 1), (1.71, .54), (3.18, .28))
    x = sum(g * np.sin(TAU * freq * f * t) * envelope(t, softness, decay / f ** .67)
            for f, g in modes)
    return x + .28 * noise(t, 750, 7400) * envelope(t, .00014, .0032)


def add(dst, at, wave, gain=1):
    i = round(SR * at)
    n = min(len(dst) - i, len(wave))
    dst[i:i + n] += gain * wave[:n]


def bell(n, d, attack=.005, tint=.25):
    t = time(d)
    ph = TAU * note(n) * t
    return (np.sin(ph + tint * np.sin(2.004 * ph) * np.exp(-t * 12))
            + .35 * np.sin(1.003 * ph) + tint * np.sin(3.07 * ph) * np.exp(-t * 10)
            ) * envelope(t, attack, d / 5)


def shine(d, notes, step):
    x = np.zeros_like(time(d))
    for i, n in enumerate(notes):
        add(x, step * i, bell(n, d - step * i, .008), 1 - i * .08)
    return x


def save(name, x, db=-18.5, width=0, loop=False):
    # Quiet early reflections. A narrow stereo field keeps the centre intact on small speakers.
    if not loop:
        x = sosfilt(butter(2, [72, 11800], 'bandpass', fs=SR, output='sos'), x)
    x = np.stack([x, x], axis=1) if width else x
    direct = x.copy()
    for ms, level, side in [(8, .099, 1), (17, .084, -1), (29, .054, -.6), (43, .038, 1), (63, .021, -.4)]:
        n = round(ms * SR / 1000)
        gain = level * (1 + np.array([1., -1.]) * side * width) if width else level
        if loop:
            x += gain * np.roll(direct, n, axis=0)
        else:
            x[n:] += gain * direct[:-n]
    if not loop:
        for side, ms in [(x, .24), (x[::-1], min(23., len(x) / SR * 220))]:
            n = round(ms * SR / 1000)
            fade = np.sin(np.linspace(0, .5 * np.pi, n)) ** 2
            side[:n] *= fade[:, None] if width else fade
    # Exclude silent decays when matching one-shots. Gentle knee for sharp plastic impacts.
    blocks = [np.mean(block ** 2) for block in np.array_split(x, max(1, round(len(x) / (SR * .025))))]
    active = np.array(blocks) > max(blocks) * .006
    rms = np.sqrt(np.mean(np.array(blocks)[active]))
    x = .75 * np.tanh(x * (10 ** (db / 20) / rms) / .75)
    assert np.isfinite(x).all() and np.max(np.abs(x)) < .78
    sf.write(OUT / (name + '.wav'), x, SR, subtype='PCM_16')


def bench():
    t = time(.51)
    x = strike(t, 365, .025)
    add(x, .013, strike(t, 690, .018), .6)
    add(x, .045, osc(451 + 282 * (1 - np.exp(-t * 30))) * envelope(t, .008, .062), .67)
    add(x, .094, bell(86, .35), .22)
    save('pickup', x)

    t = time(.39)
    arc = np.sin(np.pi * t / .39)
    air = noise(t, 270, 1350) + .49 * arc * noise(t, 1450, 5100)
    save('throw', arc ** 2 * (air + .9 * osc(470 - 375 * t / .39)), -19.5)

    t = time(.8)
    arc = np.sin(np.pi * t / .8)
    field = 217 + 153 * arc + 1.7 * np.sin(TAU * 8 * t)
    x = .53 * osc(field) + .32 * osc(field * 2.011) + .17 * osc(field * 3)
    x += .21 * noise(t, 530, 2300) * (.75 + .25 * np.cos(TAU * 14 * t))
    save('fix_arc', x * arc ** 1.4, -19.0, .85)

    t = time(.58)
    x = .95 * strike(t, 305, .035) + .35 * strike(t, 1607, .111, glass=True)
    add(x, .026, strike(t, 694, .041), .48)
    add(x, .047, strike(t, 2105, .068, glass=True), .18)
    save('clink', x)

    t = time(.6)
    x = strike(t, 168, .078) + .2 * strike(t, 1280, .078, glass=True)
    for dt, f, a in [(.052, 771, .58), (.113, 339, .56), (.192, 754, .29), (.248, 732, .13)]:
        add(x, dt, strike(t, f, .039), a)
    save('fix_bin', x, -18)

    t = time(.35)
    spring = osc(445 + 116 * np.exp(-16 * t) * np.sin(TAU * 33 * t)) * envelope(t, .001, .049)
    x = strike(t, 232, .031) + .36 * spring
    add(x, .024, strike(t, 582, .027), .83)
    save('fix_battery', x)
    save('fix_release', strike(t, 606, .015) + .4 * spring + .48 * noise(t, 590, 1630) * envelope(t, .023, .059))
    save('desolder', strike(t, 931, .045, glass=True) + .48 * noise(t, 440, 2980) * envelope(t, .01, .048)
         + .64 * osc(310 + 610 * t) * envelope(t, .021, .071))

    # The visible button bottoms out after 80 ms and pops back after 280 ms.
    t = time(.46)
    x = .32 * strike(t, 551, .033) + .16 * noise(t, 180, 2100) * envelope(t, .011, .026)
    add(x, .064, strike(t, 196, .036) + .4 * strike(t, 621, .021))
    add(x, .079, strike(t, 892, .02), .41)
    add(x, .287, strike(t, 438, .023), .44)
    save('power_click', x)
    t = time(.155)
    x = strike(t, 373, .021) + .41 * strike(t, 698, .012)
    add(x, .012, strike(t, 281, .022), .37)
    add(x, .073, strike(t, 567, .013), .56)
    save('key_click', x, -20)


def crackle(t, count):
    x = np.zeros_like(t)
    u = time(.024)
    for _ in range(count):
        grain = noise(u, 1600, 8100) * envelope(u, .0002, rng.uniform(.0006, .0033))
        add(x, rng.uniform(0, t[-1]), grain, rng.uniform(.4, 1))
    return x


def electricity():
    # Sparks at each half-second. Remote board holds the iron 1.5 s.
    t = time(1.58)
    plume = np.sin(np.pi * (t / 1.54).clip(0, 1)) ** .48
    bursts = .66 + .34 * np.cos(TAU * 2 * t)
    x = .38 * strike(t, 1070, .046, glass=True)
    x += (.21 * noise(t, 800, 4200) + .09 * noise(t, 4000, 8800) + .59 * crackle(t, 101)) * (.39 + bursts) * plume
    for dt in (0, .5, 1):
        add(x, dt, noise(t, 670, 4100) * envelope(t, .002, .052), .51)
    save('solder', x, -19.5, .75)

    t = time(1.03)
    x = osc(80 + 221 * np.exp(-t * 51)) * envelope(t, .0008, .086)
    x += .6 * noise(t, 260, 2900) * envelope(t, .0005, .084)
    x += .75 * strike(t, 537, .047, glass=True) + .49 * crackle(t, 106) * np.exp(-3.1 * t)
    x += .19 * noise(t, 600, 5900) * envelope(t, .036, .24)
    save('burn', x, -18.2, .9)

    t = time(.51)
    x = .31 * noise(t, 340, 2600) + .49 * crackle(t, 81)
    x += np.tanh(2.7 * osc(136 + 60 * np.sin(TAU * 5 * t))) * .51
    save('fix_short', x * envelope(t, .002, .087, .088), -19)

    t = time(.87)
    x = osc(99 + 365 * np.exp(-3.9 * t))
    x += .33 * osc(197 + 730 * np.exp(-3.9 * t)) + .15 * noise(t, 350, 2200)
    x *= (.61 + .39 * np.cos(TAU * (13 - 6 * t) * t)) * envelope(t, .012, .24, .096)
    save('dim', x, -20)
    t = time(.19)
    x = osc(880 + 441 * np.exp(-t * 51)) + .24 * osc(1760 + 882 * np.exp(-t * 51))
    save('ir_pulse', x * envelope(t, .003, .032) + .31 * strike(t, 411, .013), -20.5)

    t = time(.88)
    up = 220 + 220 * (1 - np.exp(-t * 8))
    x = (.6 * osc(up) + .29 * osc(up * 2) + .24 * noise(t, 800, 3200)) * envelope(t, .047, .176, .23)
    add(x, .133, bell(86, .6), .25)
    save('fix_beam', x, -19)

    t = time(1.37)
    x = shine(1.37, [57, 62, 69, 76], .069)
    x += .35 * noise(t, 480, 1960) * envelope(t, .083, .22)
    save('fix_lamp', x, -18.5, .8)

    t = time(2.21)
    x = shine(2.21, [62, 69, 74, 78, 81, 88], .158)
    x += .18 * noise(t, 1040, 3510) * np.sin(t * np.pi / 2.21) ** 3
    for i, key in enumerate([90, 85, 81, 88, 85, 90]):
        add(x, .97 + i * .133, bell(key, .61, .014), .39)
    save('fix_dome', x, -19, 1.0)
    t = time(.55)
    x = np.zeros_like(t)
    for dt, f in [(0, 587), (.187, 440)]:
        add(x, dt, np.tanh(1.48 * np.sin(TAU * f * t)) * envelope(t, .005, .046, .065))
    save('fix_alarm', x, -20)
    t = time(.198)
    x = np.tanh(1.2 * np.sin(TAU * 1318.5 * t)) * envelope(t, .004, .018, .097)
    save('fix_probe', x + .51 * strike(t, 406, .02), -20)
    t = time(.072)
    save('fix_tick', strike(t, 732, .012) + .51 * strike(t, 308, .009), -19)
    t = time(.295)
    x = osc(90 + 186 * np.exp(-35 * t)) * envelope(t, .001, .062)
    save('fix_beat', x + .17 * noise(t, 1200, 6200) * envelope(t, .001, .022), -17)


def devices():
    t = time(2.05)
    rpm = 1 - np.exp(-t * 6)
    air = noise(t, 160, 2070) * (.75 + .15 * osc(94 * rpm))
    x = (.28 * air + .43 * osc(157 * rpm) + .15 * osc(466 * rpm)) * rpm
    save('fix_fan', x * np.minimum(1, (2.05 - t) / .44), -21)
    save('fix_boot', shine(.41, [74, 81], .064), -20)
    t = time(.22)
    x = noise(t, 710, 3610) * envelope(t, .001, .029)
    add(x, .011, bell(79, .138), .95)
    add(x, .052, bell(81, .147), .59)
    save('radio', x, -21)
    save('fix_tap', strike(t, 449, .013) + .38 * bell(78, .22), -20)
    save('fix_result', shine(.424, [74, 81], .059), -20)
    save('fix_clear', shine(.32, [76, 69], .052), -20)

    # Krokhi OS. Logo emerges at .3s, bar fills from .6s to 2.4s, desk appears at 2.6s.
    t = time(3.24)
    x = (.25 * noise(t, 220, 1830) + .22 * osc(114 + 179 * (1 - np.exp(-5 * t)))) * envelope(t, .13, .5)
    add(x, .32, shine(1.2, [50, 57, 64], .115), .64)
    for i, n in enumerate([69, 74, 76, 78, 81]):
        add(x, .62 + .36 * i, bell(n, .66, .021), .42)
    add(x, 2.38, shine(.83, [62, 69, 78, 86], .071), .56)
    save('pc_boot', x, -19.5, .85)
    save('fix_pc_off', shine(.72, [69, 64, 57], .097), -20, .66)

    t = time(.97)
    x = .62 * strike(t, 286, .051) + .4 * noise(t, 401, 5450) * envelope(t, .012, .093)
    add(x, .16, shine(.79, [57, 66, 74], .078), .52)
    save('tv_on', x, -19, .65)


def cartoon():
    # Pizzicato, toy clarinet and brushed kit. 16 bars of 2/4 at 144 bpm.
    # D6 / G6 / Bm7 / A7. Bass anticipates the repeat, and tails wrap to bar one.
    q = 60 / 144
    score = [
        [74, 78, 81, 83], [81, 78, 76, 0], [79, 83, 86, 83], [81, 0, 78, 0],
        [78, 81, 83, 86], [85, 81, 76, 0], [78, 76, 74, 71], [69, 0, 73, 0],
        [74, 78, 81, 83], [86, 85, 81, 0], [83, 86, 88, 86], [81, 0, 78, 81],
        [79, 76, 74, 71], [73, 76, 79, 81], [78, 76, 74, 0], [0, 69, 71, 73]]
    roots = [50, 54, 55, 50, 47, 45, 50, 45, 50, 54, 55, 50, 52, 45, 50, 45]
    pairs = {50: (66, 69), 54: (62, 69), 55: (59, 64), 47: (62, 69), 45: (61, 67), 52: (64, 67)}
    count = round(len(score) * 2 * q * SR)
    x = np.zeros(count + SR)
    for i, (notes, root) in enumerate(zip(score, roots)):
        beat = 2 * i * q
        for j, n in enumerate(notes):
            if not n:
                continue
            at = beat + q * (j // 2 + .55 * (j % 2))
            t = time(.29)
            ph = TAU * note(n) * (t - .00043 * (1 - np.exp(-t * 59)))
            reed = (np.sin(ph) + .24 * np.sin(3 * ph) + .072 * np.sin(5 * ph)) * envelope(t, .013, .032, .094)
            add(x, at, .6 * reed + .4 * bell(n, .29, .002, .35), 1 - .2 * (j % 2))
        for j in range(2):
            at = beat + j * q
            t = time(.45)
            ph = TAU * note(root + 7 * j) * t
            bass = np.sin(ph) + .46 * np.sin(2 * ph) + .2 * np.sin(3 * ph)
            add(x, at, bass * envelope(t, .003, .086), .96)
            for n in pairs[root]:
                add(x, at + .53 * q, bell(n, .32), .26)
            if j:
                add(x, at, noise(t, 610, 4410) * envelope(t, .003, .036), .22)
            else:
                add(x, at, strike(t, 151, .037), .37)
    x[:SR] += x[count:]
    save('cartoon', x[:count], -18, width=.9, loop=True)


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    bench()
    electricity()
    devices()
    cartoon()
