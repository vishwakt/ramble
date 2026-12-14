"""Writes Ramble's two short, soft tones: listening.wav rises when Ramble starts listening (key pressed),
stopped.wav falls when it stops (key released), so the two are easy to tell apart.

Run from the repository root: python3 design/sounds/make_sounds.py
"""
import math, struct, wave

RATE = 44_100
LENGTH = 0.11  # seconds


def tone(start_hz, end_hz, path):
    samples = []
    phase = 0.0
    for i in range(int(RATE * LENGTH)):
        t = i / RATE
        freq = start_hz + (end_hz - start_hz) * min(1, t / 0.06)  # glides a fifth, then holds
        phase += 2 * math.pi * freq / RATE
        attack = min(1, t / 0.006)  # no click at the start
        decay = math.exp(-t / 0.035)
        wave_ = math.sin(phase) + 0.25 * math.sin(2 * phase)  # a little warmth from the octave
        samples.append(0.35 * attack * decay * wave_)
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))


tone(740, 1110, "Ramble/Sounds/listening.wav")  # up a fifth, F#5 to C#6
tone(1110, 740, "Ramble/Sounds/stopped.wav")    # back down
