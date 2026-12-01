#!/usr/bin/env python3
"""Procedural SFX generator for Taylor Simulator.

Synthesizes every sound effect with numpy (no downloads, no recordings) and
writes 16-bit mono WAVs to Sounds/sfx/. Each sound is built from simple
oscillators + filtered noise with amplitude envelopes, so every file is
recognizably the thing it names.

Regenerate: python3 tools/make_sfx.py
"""
import math
import os
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "Sounds", "sfx")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def env(n, attack=0.005, decay=1.0):
    """Attack/decay envelope: quick rise, exponential fall."""
    t = np.arange(n) / SR
    a = np.minimum(1.0, t / max(attack, 1e-4))
    return a * np.exp(-t * decay)


def sine(freq, dur, decay=8.0, phase=0.0):
    n = int(SR * dur)
    t = np.arange(n) / SR
    return np.sin(2 * np.pi * freq * t + phase) * env(n, decay=decay)


def sweep(f0, f1, dur, decay=6.0, harmonics=(1.0,)):
    """Sine sweep from f0 to f1 with a few harmonics."""
    n = int(SR * dur)
    t = np.arange(n) / SR
    phase = 2 * np.pi * (f0 * t + (f1 - f0) * t * t / (2 * dur))
    out = np.zeros(n)
    for i, h in enumerate(harmonics, start=1):
        out += h * np.sin(phase * i)
    out /= max(1.0, sum(harmonics))
    return out * env(n, decay=decay)


def noise_burst(dur, decay=25.0, lowpass=1200.0):
    """White noise through a one-pole lowpass, decaying."""
    n = int(SR * dur)
    x = rng.standard_normal(n)
    alpha = 1.0 - math.exp(-2 * math.pi * lowpass / SR)
    y = np.zeros(n)
    for i in range(1, n):
        y[i] = y[i - 1] + alpha * (x[i] - y[i - 1])
    y /= max(1e-9, np.abs(y).max())
    return y * env(n, attack=0.001, decay=decay)


def tone_seq(notes, note_dur=0.12, gap=0.02, decay=6.0):
    """Sequence of sine notes: [(freq, dur), ...]."""
    parts = []
    for freq, dur in notes:
        parts.append(sine(freq, dur, decay=decay))
        parts.append(np.zeros(int(SR * gap)))
    return np.concatenate(parts) if parts else np.zeros(0)


def write(name, data):
    data = np.clip(data, -1.0, 1.0)
    pcm = (data * 32767).astype(np.int16)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"{name}.wav  {len(pcm) / SR:.2f}s  peak {np.abs(data).max():.2f}")


def footstep(base_freq, noise_cutoff, dur, thump=0.5):
    """One footstep: low thump + short noise scuff."""
    n = int(SR * dur)
    th = sine(base_freq, dur, decay=30.0) * thump
    nz = noise_burst(dur, decay=35.0, lowpass=noise_cutoff) * 0.6
    return th + nz


# --- Footsteps: wood / road / grass, two variants each ----------------------
write("step_wood_1", footstep(120, 900, 0.09))
write("step_wood_2", footstep(100, 800, 0.10))
write("step_road_1", footstep(85, 2200, 0.07, thump=0.35))
write("step_road_2", footstep(75, 1800, 0.08, thump=0.35))
# Grass: softer, longer rustle, almost no thump.
g1 = noise_burst(0.13, decay=14.0, lowpass=600) * 0.8
g1 += sine(70, 0.13, decay=25.0) * 0.15
write("step_grass_1", g1)
g2 = noise_burst(0.14, decay=12.0, lowpass=500) * 0.8
g2 += sine(65, 0.14, decay=25.0) * 0.15
write("step_grass_2", g2)

# --- Baby --------------------------------------------------------------------
# Cry: two descending wails (saw-ish harmonics + vibrato).
def wail(f0, f1, dur):
    n = int(SR * dur)
    t = np.arange(n) / SR
    vib = 1.0 + 0.04 * np.sin(2 * np.pi * 6.0 * t)
    freq = (f0 + (f1 - f0) * t / dur) * vib
    phase = 2 * np.pi * np.cumsum(freq) / SR
    out = np.sin(phase) + 0.4 * np.sin(2 * phase) + 0.2 * np.sin(3 * phase)
    out /= 1.6
    # Two "wah" pulses in the amplitude.
    amp = 0.55 + 0.45 * np.sin(np.pi * np.minimum(1.0, t / dur) * 2) ** 2
    return out * amp * env(n, attack=0.08, decay=1.2)

write("baby_cry", np.concatenate([wail(760, 560, 0.45), wail(720, 520, 0.45)]))

# Giggle: five quick ascending blips.
gig = []
for i, f in enumerate([880, 990, 1040, 1170, 1320]):
    gig.append(sweep(f, f * 1.25, 0.07, decay=18.0))
    gig.append(np.zeros(int(SR * 0.05)))
write("baby_giggle", np.concatenate(gig))

# --- Game events ---------------------------------------------------------------
write("task_proc", tone_seq([(660, 0.09), (880, 0.12)]))
write("task_complete", tone_seq([(523, 0.10), (659, 0.10), (784, 0.16)]))
write("minigame_win", tone_seq([(523, 0.09), (659, 0.09), (784, 0.09),
                                (1046, 0.22)], note_dur=0.09))
# Lose: descending square-ish buzz.
write("minigame_lose", sweep(380, 170, 0.5, decay=4.0,
                             harmonics=(1.0, 0.5, 0.25)))
# Cha-ching: two metallic pings + a coin tick.
ching = sine(2093, 0.10, decay=22.0) * 0.7 + sine(2637, 0.10, decay=22.0) * 0.4
ching = np.concatenate([ching, np.zeros(int(SR * 0.05)),
                        sine(1568, 0.18, decay=14.0) * 0.8])
write("purchase", ching)
# Deny: short low buzz.
write("deny", sweep(160, 110, 0.16, decay=10.0, harmonics=(1.0, 0.6)))
# UI click: one tiny blip.
write("ui_click", sine(1050, 0.05, decay=45.0) * 0.8)
# Bird: flutter (noise ticks) + a chirp.
flutter = np.concatenate([noise_burst(0.05, decay=40.0, lowpass=3000) * 0.5,
                          np.zeros(int(SR * 0.03)),
                          noise_burst(0.05, decay=40.0, lowpass=3000) * 0.5])
chirp = sweep(2400, 3300, 0.16, decay=10.0)
write("bird_touch", np.concatenate([flutter, chirp]))
# Luke talk: two low mumble blips.
write("luke_talk", np.concatenate([sweep(230, 180, 0.10, decay=16.0),
                                   np.zeros(int(SR * 0.04)),
                                   sweep(200, 160, 0.12, decay=16.0)]))
# Meter warning: two soft beeps.
write("meter_warning", np.concatenate([sine(880, 0.10, decay=12.0),
                                       np.zeros(int(SR * 0.08)),
                                       sine(880, 0.10, decay=12.0)]))
# Day start: gentle morning chime. Day end: soft descending lullaby.
write("day_start", tone_seq([(392, 0.14), (523, 0.14), (659, 0.22)], decay=5.0))
write("day_end", tone_seq([(659, 0.16), (523, 0.16), (392, 0.28)], decay=5.0))

# --- Car -----------------------------------------------------------------------
# Start: crank (sputtering rumble) settling into idle.
crank = []
for i in range(4):
    crank.append(sweep(55 + i * 6, 75 + i * 6, 0.09, decay=8.0,
                       harmonics=(1.0, 0.5)))
    crank.append(np.zeros(int(SR * 0.03)))
crank.append(sweep(85, 70, 0.25, decay=5.0, harmonics=(1.0, 0.5)))
write("car_start", np.concatenate(crank))

# Drive loop: exactly 1.0 s of a 55 Hz + 110 Hz hum + soft road noise, with
# an integer number of cycles so it loops seamlessly.
n = SR
t = np.arange(n) / SR
hum = (0.55 * np.sin(2 * np.pi * 55 * t)
       + 0.3 * np.sin(2 * np.pi * 110 * t)
       + 0.15 * np.sin(2 * np.pi * 165 * t))
nz = rng.standard_normal(n)
alpha = 1.0 - math.exp(-2 * math.pi * 300.0 / SR)
yn = np.zeros(n)
for i in range(1, n):
    yn[i] = yn[i - 1] + alpha * (nz[i] - yn[i - 1])
yn /= max(1e-9, np.abs(yn).max())
drive = hum * 0.5 + yn * 0.12
# Short crossfade at the seam so the loop is click-free.
fade = int(SR * 0.01)
drive[:fade] *= np.linspace(0.0, 1.0, fade)
drive[-fade:] *= np.linspace(1.0, 0.0, fade)
write("car_drive", drive)

print("done:", OUT)
