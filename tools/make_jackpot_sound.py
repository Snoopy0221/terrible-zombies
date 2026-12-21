"""Makes assets/audio/jackpot.wav: the slot machine's jackpot, a seamless loop.

An alarm bell, a cheap electronic fanfare and coins hitting the tray. Plain
Python, no packages:  python tools/make_jackpot_sound.py
"""
import array
import math
import os
import random
import wave

RATE = 32000
LENGTH = 3.2  # s; everything wraps round the end, so the loop has no seam
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "jackpot.wav")
N = int(RATE * LENGTH)
mix = [0.0] * N
random.seed(7)


def ring(at, partials, decay, gain):
    """A struck note: partials are (frequency, level)."""
    start = int(at * RATE)
    for i in range(int(min(decay * 5.0, LENGTH) * RATE)):
        t = i / RATE
        env = math.exp(-t / decay) * min(1.0, t / 0.002)
        s = sum(a * math.sin(math.tau * f * t) for f, a in partials)
        mix[(start + i) % N] += s * env * gain


# The bell: a clapper going 16 times a second.
for k in range(int(LENGTH * 16)):
    ring(k / 16, [(1870, 1.0), (2954, 0.6), (4420, 0.35)], 0.05, 0.16)

# The fanfare: a rising arpeggio, one voice slightly flat (it's an old machine).
NOTES = [523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5, 1318.5, 1568.0]
for k in range(int(LENGTH * 10)):
    f = NOTES[k % len(NOTES)]
    ring(k / 10, [(f, 1.0), (f * 0.985, 0.6), (f * 3, 0.3), (f * 5, 0.12)], 0.07, 0.17)

# Coins into the tray.
for _ in range(60):
    f = random.uniform(3800, 6800)
    ring(random.uniform(0, LENGTH), [(f, 1.0), (f * 1.47, 0.7), (f * 2.09, 0.3)],
         random.uniform(0.015, 0.05), random.uniform(0.05, 0.16))

peak = max(abs(s) for s in mix)
data = array.array("h", (int(math.tanh(1.3 * s / peak) * 30000) for s in mix))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
with wave.open(OUT, "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(data.tobytes())
print("wrote", os.path.normpath(OUT))
