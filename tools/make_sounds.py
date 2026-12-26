#!/usr/bin/env python3
"""Every sound of the cars, made from scratch (numpy only): no recordings, so nobody's rights. Writes assets/sounds/*.wav.

An engine is a row of exhaust pulses, one per cylinder, sent through the pipes (resonances at fixed pitches). What sets
engines apart is how many pulses there are, how evenly they come and what the pipes do with them. Loops are built in the
frequency domain over a whole number of engine cycles, so they join without a click. `src/effects/car_voice.gd` plays them.
"""
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "assets" / "sounds"
LAYERS = {"low": 2400, "mid": 4400, "high": 7000}   # rpm; CarVoice.LAYER_RPM

# fire: when each pulse leaves the exhaust, in shares of one cycle (two turns); uneven: how different the cylinders are;
# pulse: length in ms; pipes: (Hz, width, gain); air: intake roar under load; bright: how much of the top gets out
ENGINES = {
    # 4A-GE: high, dry, all intake noise
    "twincam": dict(fire=[0, .25, .5, .75], uneven=.16, pulse=.75, pipes=[(170, 90, 1.6), (430, 160, 1.5), (980, 300, 1.3), (2300, 700, .9)], air=.30, bright=4200, drive=1.7),
    # B16/B18: hollow below, screams when the big cam comes in (the high layer)
    "vtec": dict(fire=[0, .25, .5, .75], uneven=.10, pulse=.60, pipes=[(210, 90, 1.3), (560, 180, 1.4), (1350, 350, 1.7), (3000, 800, 1.3)], air=.34, bright=5600, drive=2.0),
    # RB26: six even pulses, a deep, smooth howl
    "six": dict(fire=[i / 6 for i in range(6)], uneven=.09, pulse=.95, pipes=[(110, 60, 2.2), (260, 110, 1.7), (620, 200, 1.1), (1500, 500, .5)], air=.18, bright=2600, drive=1.6),
    # 13B: short hard pulses, no valves in the way: a buzz
    "rotary": dict(fire=[0, .25, .5, .75], uneven=.05, pulse=.34, pipes=[(150, 70, 1.3), (380, 120, 1.7), (840, 220, 1.9), (1900, 500, 1.5)], air=.14, bright=5000, drive=2.8),
    # SR20 and 3S: gruff turbo fours
    "turbofour": dict(fire=[0, .25, .5, .75], uneven=.20, pulse=1.0, pipes=[(130, 70, 2.0), (330, 130, 1.6), (760, 260, 1.0), (1700, 500, .5)], air=.20, bright=2800, drive=1.9),
    # 4G63: the same, harder and louder
    "rallyfour": dict(fire=[0, .25, .5, .75], uneven=.26, pulse=.90, pipes=[(120, 60, 2.1), (290, 100, 1.9), (680, 200, 1.5), (1500, 450, .9)], air=.24, bright=3300, drive=2.6),
    # EJ20: pipes of different length, so the pulses come in pairs: the boxer burble
    "boxer": dict(fire=[0, .185, .5, .685], uneven=.34, pulse=1.15, pipes=[(95, 55, 2.4), (230, 90, 1.8), (520, 170, 1.1), (1300, 450, .5)], air=.18, bright=2500, drive=2.0),
}


def save(name, x, peak=0.8, rms=None):
    x = x / np.abs(x).max() * peak if rms is None else np.clip(x / x.std() * rms, -.95, .95)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setparams((1, 2, RATE, 0, "NONE", ""))
        w.writeframes((x * 32767).astype("<i2").tobytes())


def shape(x, gain):
    """Multiplies the spectrum of a loop by gain(Hz): a filter that knows no beginning."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(np.fft.rfft(x) * gain(f), len(x))


def peak_at(f, hz, width):
    return 1 / np.sqrt(1 + ((f - hz) / (width * .5)) ** 2)


def band(lo, hi, steep=4):
    return lambda f: 1 / np.sqrt(1 + (lo / np.maximum(f, 1)) ** (2 * steep)) / np.sqrt(1 + (f / hi) ** (2 * steep))


def engine(e, rpm, load, layer, rng):
    cycles = round(rpm / 120)                      # about a second
    n = round(RATE * cycles * 120 / rpm)
    t = np.arange(n) / RATE
    length = n / RATE
    cycle = length / cycles
    each = 1 + e["uneven"] * rng.standard_normal(len(e["fire"]))
    x, loud = np.zeros(n), np.zeros(n)
    tau = e["pulse"] * 1e-3 * (2400 / rpm) ** .35 * (1.0 if load else 1.5)
    for c in range(cycles):
        for k, at in enumerate(e["fire"]):
            strength = each[k] * (1 + (.05 if load else .16) * rng.standard_normal())
            since = (t - (c + at) * cycle - rng.normal(0, .004) * cycle) % length
            p = since / tau * np.exp(1 - np.minimum(since / tau, 60))
            back = (since - tau * 3.2) % length      # the wave that comes back up the pipe
            x += strength * (p - .55 * back / (tau * 1.6) * np.exp(1 - np.minimum(back / (tau * 1.6), 60)))
            loud += strength * np.exp(-np.minimum(since / (tau * 4), 60))
    top = e["bright"] * (1.35 if layer == "high" else 1.0) * (1.0 if load else .5)
    x = shape(x - x.mean(), lambda f: (.35 + sum(g * peak_at(f, hz, w) for hz, w, g in e["pipes"])) * (1 + (f / 260) ** 1.15) / (1 + (f / top) ** 2) / (1 + (110 / np.maximum(f, 1)) ** 3))   # the open end lets the overtones out best
    x /= x.std()
    # Air rushes in with every pulse
    hiss = shape(rng.standard_normal(n), band(350, top * 1.1, 2))
    x += hiss / hiss.std() * (e["air"] if load else .10) * loud / loud.mean()
    drive = e["drive"] if load else .7
    x = np.tanh(x * drive * .55 + .12) - np.tanh(.12)
    return shape(x, lambda f: (f > 25) / (1 + (f / (top * 2.2)) ** 4))


def loop_noise(seconds, gain, rng):
    x = shape(rng.standard_normal(int(RATE * seconds)), gain)
    return x / x.std()


def wobble(n, turns, depth, rng):
    """A slow, random, looping swell."""
    t = np.arange(n) / n
    return 1 + depth * sum(np.sin(2 * np.pi * (k * t + rng.random())) / np.sqrt(turns) for k in rng.integers(2, turns * 3, turns))


def squeal(rng):
    n = RATE * 2
    x = np.zeros(n)
    # Rubber that sticks and lets go: a few pitches that waver, each with its overtones, and the hiss of the tread
    for hz, loud in [(690, 1.0), (845, .8), (1010, .5)]:
        t = np.arange(n) / RATE
        drift = shape(rng.standard_normal(n), band(.6, 7, 2))
        phase = 2 * np.pi * (round(hz * 2) / 2 * t + 2.6 * drift / drift.std() * .5)
        for h, g in [(1, 1.0), (2, .45), (3, .28), (4, .12)]:
            x += loud * g * np.sin(h * phase + rng.random() * 6) * np.clip(wobble(n, 9, .5, rng), 0, None)
    return x / x.std() * .75 + loop_noise(2, band(500, 3200, 2), rng) * .5 * np.clip(wobble(n, 12, .5, rng), 0, None)


def one_shot(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def blow_off(rng):
    t = one_shot(.55)
    x = loop_noise(.55, band(900, 6500, 2), rng)[:len(t)] + .5 * loop_noise(.55, lambda f: peak_at(f, 2100, 500), rng)[:len(t)]
    return x * np.minimum(t / .012, 1) * np.exp(-t * 8)


def flutter(rng):
    t = one_shot(.6)
    beat = 27 - 14 * t
    chop = np.clip(np.sin(2 * np.pi * np.cumsum(beat) / RATE), 0, 1) ** .7
    x = loop_noise(.6, band(700, 4200, 2), rng)[:len(t)]
    return x * chop * np.minimum(t / .01, 1) * np.exp(-t * 4.2)


def bang(rng):
    t = one_shot(.28)
    x = loop_noise(.28, band(90, 2600, 1), rng)[:len(t)] * np.exp(-t * 34)
    return np.tanh(2.5 * (x + 1.6 * np.sin(2 * np.pi * (95 * t + 1.1 * (1 - np.exp(-t * 40)))) * np.exp(-t * 26)))


def crash(rng):
    t = one_shot(.9)
    thump = np.sin(2 * np.pi * (58 * t + 1.6 * (1 - np.exp(-t * 28)))) * np.exp(-t * 11)
    crunch = loop_noise(.9, band(250, 5000, 1), rng)[:len(t)] * (np.exp(-t * 16) + .25 * np.exp(-t * 5))
    ring = sum(np.sin(2 * np.pi * hz * t + rng.random() * 6) * np.exp(-t * d) for hz, d in [(412, 7), (655, 9), (1130, 11), (1710, 13), (2480, 16)])
    return np.tanh(1.3 * (1.7 * thump + .7 * crunch + .22 * ring))


def scrape(rng):
    n = int(RATE * 1.5)
    x = loop_noise(1.5, lambda f: band(300, 6000, 1)(f) * (.4 + 2.2 * peak_at(f, 1450, 160) + 1.8 * peak_at(f, 2650, 260) + 1.2 * peak_at(f, 640, 90)), rng)
    return x * np.clip(wobble(n, 30, .9, rng), .1, None)


def grate(rng):
    """Wheels over the bars of a drain, 26 a second at 16 m/s."""
    n = RATE
    x = np.zeros(n)
    t = np.arange(n) / RATE
    for k in range(26):
        since = (t - k / 26 - rng.normal(0, .0015)) % 1
        loud = 1 + .35 * rng.standard_normal()
        for hz, g, d in [(118, 1.0, 60), (530, .5, 90), (1270, .45, 110), (2350, .35, 140)]:
            x += loud * g * np.sin(2 * np.pi * hz * since) * np.exp(-since * d)
    return x


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for i, (name, e) in enumerate(ENGINES.items()):
        for layer, rpm in LAYERS.items():
            for load in (True, False):
                x = engine(e, rpm, load, layer, np.random.default_rng([7, i]))
                save(f"{name}_{layer}_{'on' if load else 'off'}", x, rms=.2 if load else .17)
    rng = np.random.default_rng(86)
    save("squeal", squeal(rng))
    save("wind", loop_noise(2.5, lambda f: band(60, 900, 1)(f) / (1 + f / 300), rng))
    t = np.arange(RATE) / RATE
    save("whistle", np.sin(2 * np.pi * 3000 * t) + .3 * loop_noise(1, lambda f: peak_at(f, 3000, 260), rng), .5)
    save("scrape", scrape(rng))
    save("grate", grate(np.random.default_rng(5)))
    for name, make in {"blow_off": blow_off, "flutter": flutter, "bang": bang, "crash": crash}.items():
        save(name, make(rng))
    print(f"{len(list(OUT.glob('*.wav')))} sounds in {OUT}")


if __name__ == "__main__":
    sys.exit(main())
