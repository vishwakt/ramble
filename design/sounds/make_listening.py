"""Writes Ramble/Sounds/listening.wav: a short, soft rising tone played when Ramble starts listening.

Run from the repository root: python3 design/sounds/make_listening.py
"""
import math, struct, wave

RATE = 44_100
LENGTH = 0.11  # seconds
samples = []
phase = 0.0
for i in range(int(RATE * LENGTH)):
    t = i / RATE
    freq = 740 + 370 * min(1, t / 0.06)  # glides up a fifth (F#5 to C#6), then holds
    phase += 2 * math.pi * freq / RATE
    attack = min(1, t / 0.006)  # no click at the start
    decay = math.exp(-t / 0.035)
    tone = math.sin(phase) + 0.25 * math.sin(2 * phase)  # a little warmth from the octave
    samples.append(0.35 * attack * decay * tone)

with wave.open("Ramble/Sounds/listening.wav", "wb") as f:
    f.setnchannels(1)
    f.setsampwidth(2)
    f.setframerate(RATE)
    f.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))
