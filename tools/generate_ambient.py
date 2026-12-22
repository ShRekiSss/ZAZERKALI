"""Генерирует бесшовный эмбиент-дрон (24 с) в WAV; далее кодируется в OGG.

Использование:
    python tools/generate_ambient.py assets/audio/ambient.wav
"""
import math
import struct
import sys
import wave

RATE = 22050
SECONDS = 24.0
n = int(RATE * SECONDS)
frames = bytearray()
for i in range(n):
    t = i / RATE
    v = (
        math.sin(math.tau * 55.0 * t)
        + 0.7 * math.sin(math.tau * 56.0 * t)
        + 0.5 * math.sin(math.tau * 82.0 * t)
        + 0.35 * math.sin(math.tau * 41.0 * t)
    )
    swell = 0.6 + 0.4 * math.sin(math.tau * t / SECONDS)
    tremble = 1.0 + 0.15 * math.sin(math.tau * 3.0 * t)
    v *= 0.22 * swell * tremble
    s = int(max(-1.0, min(1.0, v)) * 32000)
    frames += struct.pack("<h", s)

out = sys.argv[1] if len(sys.argv) > 1 else "ambient.wav"
with wave.open(out, "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(bytes(frames))
print("saved", out, n, "frames")
