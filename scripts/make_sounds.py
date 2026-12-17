"""Synthesises the addon's drop sounds into media/.

    coin.mp3     two coins tapped together: one short, dry clink
    chaching.mp3 a cash register: the drawer's clack, then a double bell
    epic.mp3     a rising four-note chime

They are generated, not recorded, so the addon ships no one else's audio.
Needs the `lameenc` package (pip install lameenc). Run from the repo root:

    python scripts/make_sounds.py

The game only plays .mp3 and .ogg. Listen to the result in game with
/mf sound test; nothing here can check that it sounds right.
"""

import math
import os
import random
import struct

import lameenc

RATE = 44100


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def add(track, start, samples, gain=1.0):
    offset = int(RATE * start)
    need = offset + len(samples) - len(track)
    if need > 0:
        track.extend([0.0] * need)
    for i, value in enumerate(samples):
        track[offset + i] += value * gain


def ping(freq, seconds, partials, decay):
    """A struck piece of metal: inharmonic partials, the high ones dying first."""
    out = []
    for i in range(int(RATE * seconds)):
        t = i / RATE
        value = 0.0
        for ratio, level in partials:
            value += level * math.exp(-t * decay * ratio) * math.sin(2 * math.pi * freq * ratio * t)
        out.append(value * min(1.0, t / 0.001))  # 1 ms attack, no click
    return out


def clack(seconds, tone, decay, seed):
    """A short mechanical knock: filtered noise over a low thump."""
    rng = random.Random(seed)
    out, last = [], 0.0
    for i in range(int(RATE * seconds)):
        t = i / RATE
        noise = rng.uniform(-1, 1)
        last = last + 0.35 * (noise - last)  # one-pole low-pass
        envelope = math.exp(-t * decay)
        out.append(envelope * (0.7 * last + 0.5 * math.sin(2 * math.pi * tone * t)))
    return out


# The first versions sat around 2.3-3.3 kHz and the player found them much too
# high. Everything is now pitched about an octave lower, with weaker upper
# partials so the body of the sound carries it, not the shimmer.
COIN = [(1.0, 1.0), (1.52, 0.45), (2.31, 0.25), (2.89, 0.12)]
BELL = [(1.0, 1.0), (2.0, 0.45), (2.76, 0.22), (3.5, 0.1), (0.5, 0.3)]


SOFT = [(1.0, 1.0), (1.5, 0.3), (2.3, 0.12)]


def coin():
    """Two coins tapped together: one short, dry clink. The player chose this
    over a bouncing coin, a pouch and a coin on a table."""
    track = silence(0.02)
    add(track, 0.0, clack(0.02, 400, 160, 12), 0.5)
    add(track, 0.0, ping(980, 0.22, SOFT, 22), 1.0)
    add(track, 0.045, ping(1180, 0.18, SOFT, 26), 0.55)
    return track


def chaching():
    track = silence(0.02)
    # "ka": the lever going down, three ratchet teeth and the heavy thunk of it.
    add(track, 0.0, clack(0.05, 150, 70, 1), 0.8)
    add(track, 0.05, clack(0.04, 170, 90, 2), 0.6)
    add(track, 0.10, clack(0.04, 190, 90, 4), 0.6)
    add(track, 0.15, clack(0.12, 95, 28, 5), 1.0)
    # "ching": one register bell, struck once and left to ring.
    add(track, 0.22, ping(1175, 1.3, BELL, 2.4), 1.0)
    # The drawer sliding out and stopping, and the coins in it shifting.
    add(track, 0.34, clack(0.16, 80, 18, 6), 0.55)
    for start, gain, freq in [(0.44, 0.16, 1500), (0.50, 0.11, 1650), (0.55, 0.08, 1400)]:
        add(track, start, ping(freq, 0.2, COIN, 16), gain)
    return track


def epic():
    """A rising four-note chime, so an epic never sounds like a plain cha-ching."""
    track = silence(0.02)
    for start, freq, gain in [(0.0, 523, 0.8), (0.12, 659, 0.85), (0.24, 784, 0.9), (0.38, 1047, 1.0)]:
        add(track, start, ping(freq, 1.2, BELL, 2.0), gain)
    return track


def write(name, track):
    peak = max(abs(value) for value in track) or 1.0
    fade = int(RATE * 0.03)
    count = len(track)
    pcm = bytearray()
    for i, value in enumerate(track):
        tail = min(1.0, (count - i) / fade)  # fade the last 30 ms out
        pcm += struct.pack("<h", int(max(-1.0, min(1.0, value / peak * 0.85 * tail)) * 32767))
    encoder = lameenc.Encoder()
    encoder.set_bit_rate(128)
    encoder.set_in_sample_rate(RATE)
    encoder.set_channels(1)
    encoder.set_quality(2)
    data = encoder.encode(bytes(pcm)) + encoder.flush()
    os.makedirs("media", exist_ok=True)
    path = os.path.join("media", name)
    with open(path, "wb") as handle:
        handle.write(data)
    print(f"{path}: {count / RATE:.2f}s, {len(data)} bytes")


if __name__ == "__main__":
    write("coin.mp3", coin())
    write("chaching.mp3", chaching())
    write("epic.mp3", epic())
