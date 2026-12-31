#!/usr/bin/env python3
"""Makes the four sounds of the islands from nothing but arithmetic: make.py [folder].
Short, soft, no recording of anybody. Run again only to change them."""
import math, os, random, struct, sys, wave

RATE = 48000
PEAK = 0.25  # about -12 dB


def blank(seconds):
    return [0.0] * int(RATE * seconds)


def tone(out, at, freq, long, loud, partials=((1, 1.0), (2, 0.22), (3, 0.06)), rise=0.006):
    """A struck note: quick to come, slow to go, its high parts first."""
    n0 = int(at * RATE)
    for i in range(min(int(long * RATE), len(out) - n0)):
        t = i / RATE
        come = 0.5 - 0.5 * math.cos(math.pi * min(1, t / rise))
        for k, a in partials:
            out[n0 + i] += loud * a * come * math.exp(-t * 6.2 * (1 + 0.5 * (k - 1)) / long) * math.sin(2 * math.pi * freq * k * t)


def grain(out, at, low, high, long, loud, seed, rise=0.0015):
    """A breath of noise between two pitches."""
    r = random.Random(seed)
    n0, a, b, c = int(at * RATE), 0.0, 0.0, 0.0
    ka, kb = 1 - math.exp(-2 * math.pi * high / RATE), 1 - math.exp(-2 * math.pi * low / RATE)
    for i in range(min(int(long * RATE), len(out) - n0)):
        t = i / RATE
        a += ka * (r.uniform(-1, 1) - a)
        c += ka * (a - c)
        b += kb * (c - b)
        out[n0 + i] += loud * (c - b) * (0.5 - 0.5 * math.cos(math.pi * min(1, t / rise))) * math.exp(-t * 6 / long)


def notice():
    s = blank(0.42)
    tone(s, 0, 880, 0.4, 1)
    tone(s, 0.07, 1318.5, 0.34, 0.55)
    return s


def device():
    s = blank(0.4)
    tone(s, 0, 587.33, 0.24, 0.9)
    tone(s, 0.1, 880, 0.3, 1)
    return s


def camera():
    s = blank(0.2)
    for at, low, high, long, loud, seed in ((0, 900, 5200, 0.03, 1, 3), (0.012, 300, 1500, 0.04, 0.8, 5), (0.085, 1100, 6000, 0.026, 0.75, 7), (0.092, 240, 1200, 0.07, 0.8, 9)):
        grain(s, at, low, high, long, loud, seed)
    return s


def trash():
    s, r = blank(0.55), random.Random(11)
    at = 0.0
    while at < 0.36:
        left = 1 - at / 0.42
        grain(s, at, 350 + 500 * left, 1800 + 3200 * left, 0.02 + 0.05 * r.random(), (0.35 + 0.65 * r.random()) * (0.35 + 0.65 * left), r.random())
        at += 0.008 + 0.026 * r.random()
    grain(s, 0.36, 90, 420, 0.17, 1.5, 13, rise=0.004)
    return s


def write(path, s):
    top = max(abs(v) for v in s)
    tail = int(0.012 * RATE)
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", round(32767 * PEAK * v / top * min(1, (len(s) - 1 - i) / tail))) for i, v in enumerate(s)))


if __name__ == "__main__":
    here = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    for name, make in (("notice", notice), ("device", device), ("shot", camera), ("trash", trash)):
        write(os.path.join(here, name + ".wav"), make())
