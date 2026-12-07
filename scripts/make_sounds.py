#!/usr/bin/env python3
"""Generates the four UI sounds (SPEC §14): correct, wrong, unit complete, chest.

Soft bell-like tones built from sine partials with a gentle attack and an exponential decay.
Deterministic: running it again writes the same files. Standard library only.

Usage: python3 -I scripts/make_sounds.py
"""

import math
import pathlib
import struct
import wave

RATE = 44100
OUT = pathlib.Path(__file__).resolve().parent.parent / "Wordwalk" / "Resources" / "Sounds"

# A soft bell: the fundamental plus a few quiet partials.
PARTIALS = [(1.0, 1.0), (2.0, 0.28), (3.0, 0.08), (4.2, 0.04)]


def note(freq, start, length, decay, gain=1.0):
    """One note as (start sample, samples)."""
    count = int(length * RATE)
    attack = int(0.008 * RATE)
    samples = []
    for i in range(count):
        t = i / RATE
        value = sum(amp * math.sin(2 * math.pi * freq * ratio * t) for ratio, amp in PARTIALS)
        envelope = math.exp(-t / decay)
        if i < attack:
            envelope *= i / attack
        samples.append(value * envelope * gain)
    return int(start * RATE), samples


def render(notes, length, peak=0.5):
    total = int(length * RATE)
    mix = [0.0] * total
    for start, samples in notes:
        for i, value in enumerate(samples):
            if start + i < total:
                mix[start + i] += value
    # Fade out the last 30 ms so nothing clicks.
    fade = int(0.03 * RATE)
    for i in range(fade):
        mix[total - fade + i] *= 1 - i / fade
    top = max(abs(v) for v in mix) or 1.0
    return [v / top * peak for v in mix]


def write(name, samples):
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / f"{name}.wav"
    with wave.open(str(path), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in samples))
    print(f"{path.relative_to(OUT.parent.parent.parent)}: {len(samples) / RATE:.2f} s")


def main():
    # Correct: a light rising fifth (E6 → B6).
    write("correct", render([note(1318.5, 0, 0.35, 0.12), note(1975.5, 0.07, 0.4, 0.14, 0.8)], 0.5, 0.42))
    # Wrong: a soft, low falling step (G4 → E4), short and not harsh.
    write("wrong", render([note(392.0, 0, 0.3, 0.09), note(329.6, 0.09, 0.35, 0.1, 0.9)], 0.45, 0.38))
    # Unit complete: a warm major arpeggio (C5 E5 G5 C6).
    arpeggio = [note(f, i * 0.09, 0.9, 0.3, 0.9 if i < 3 else 1.0) for i, f in enumerate([523.3, 659.3, 784.0, 1046.5])]
    write("unit", render(arpeggio, 1.2, 0.5))
    # Chest: a quick sparkle up two octaves, then a held top note.
    sparkle = [note(f, i * 0.045, 0.6, 0.18, 0.7) for i, f in enumerate([784.0, 987.8, 1174.7, 1568.0, 1975.5])]
    sparkle.append(note(2349.3, 0.26, 1.0, 0.35, 0.9))
    write("chest", render(sparkle, 1.3, 0.45))


if __name__ == "__main__":
    main()
