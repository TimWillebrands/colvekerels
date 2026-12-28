#!/usr/bin/env python3
"""Makes every sound of modules/effecten from nothing but numbers.

    python3 tools/maak_geluid.py            write modules/effecten/geluid/*.wav
    python3 tools/maak_geluid.py --check    also print a measurement of each file
    python3 tools/maak_geluid.py klik duit  only these

This script is the source of the sounds; the .wav files are made from it and
are never edited by hand. Every sound is deterministic: each one seeds its own
random generator from its name, so running the script again gives the same
bytes.

The palette follows the design: wood, bells and wind, never arcade bleeps, and
no melodies: those are the music's. Files are 16-bit mono at 44.1 kHz, peak
at -1 dBFS, high-passed against DC, faded in and out so they never click. How
loud each plays in the game is set in the effect table, not here.

Needs numpy and nothing else.
"""

from __future__ import annotations

import sys
import wave
import zlib
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "modules" / "effecten" / "geluid"
PEAK = 10 ** (-1.0 / 20.0)

# --- building blocks ---------------------------------------------------------


def rng_for(name: str) -> np.random.Generator:
	return np.random.default_rng(zlib.crc32(name.encode()))


def count(seconds: float) -> int:
	return int(round(seconds * SR))


def times(seconds: float) -> np.ndarray:
	return np.arange(count(seconds)) / SR


def silence(seconds: float) -> np.ndarray:
	return np.zeros(count(seconds))


def place(into: np.ndarray, sound: np.ndarray, at: float, gain: float = 1.0) -> np.ndarray:
	"""Adds a sound into a buffer at a time in seconds, growing it when needed."""
	start = count(at)
	sound = taper(sound)
	end = start + len(sound)
	if end > len(into):
		into = np.concatenate([into, np.zeros(end - len(into))])
	into[start:end] += sound * gain
	return into


def taper(sound: np.ndarray, seconds: float = 0.025) -> np.ndarray:
	"""Fades the last moments of a sound to zero, so cutting it off never clicks."""
	n = min(count(seconds), len(sound) // 3)
	if n < 2:
		return sound
	sound = sound.copy()
	sound[-n:] *= 0.5 + 0.5 * np.cos(np.linspace(0.0, np.pi, n))
	return sound


def note(semitones: float, root: float = 392.0) -> float:
	"""Frequency of a note counted in semitones from the root (G4)."""
	return root * 2.0 ** (semitones / 12.0)


def envelope(n: int, attack: float, tau: float) -> np.ndarray:
	"""A short linear rise, then an exponential fall with time constant tau."""
	t = np.arange(n) / SR
	env = np.exp(-t / max(tau, 1e-4))
	rise = max(count(attack), 1)
	env[:rise] *= np.linspace(0.0, 1.0, rise)
	return env


def butter(kind: str, freq, order: int = 2) -> list[tuple[float, ...]]:
	"""A Butterworth filter as second-order sections (b0, b1, b2, a1, a2).
	`order` is even; a bandpass has twice as many poles, as is usual."""
	warp = 4.0 * np.tan(np.pi * np.atleast_1d(np.asarray(freq, dtype=float)) / SR)
	k = np.arange(order // 2)
	poles = np.exp(1j * np.pi * (2 * k + order + 1) / (2 * order))  # the upper half
	if kind == "lowpass":
		poles, zeros = poles * warp[0], (-1.0, -1.0)
	elif kind == "highpass":
		poles, zeros = warp[0] / poles, (1.0, 1.0)
	else:
		half, centre = poles * (warp[1] - warp[0]) / 2.0, warp[0] * warp[1]
		root = np.sqrt(half ** 2 - centre)
		poles, zeros = np.concatenate([half + root, half - root]), (1.0, -1.0)
	poles = (4.0 + poles) / (4.0 - poles)
	at = {"lowpass": 1.0, "highpass": -1.0}.get(kind)
	if at is None:
		at = np.exp(2j * np.arctan(np.sqrt(warp[0] * warp[1]) / 4.0))
	sections = []
	for p in poles:
		b = np.array([1.0, -(zeros[0] + zeros[1]), zeros[0] * zeros[1]])
		a1, a2 = -2.0 * p.real, abs(p) ** 2
		z = at
		b = b / abs((b[0] * z * z + b[1] * z + b[2]) / (z * z + a1 * z + a2))
		sections.append((b[0], b[1], b[2], a1, a2))
	return sections


def run_filter(sections: list[tuple[float, ...]], x: np.ndarray, settled: bool = False) -> np.ndarray:
	"""The sections one after the other. `settled`: as if the first sample had
	been there forever, so the filter does not ring at the start."""
	y = [float(v) for v in x]
	for b0, b1, b2, a1, a2 in sections:
		s0 = s1 = 0.0
		if settled:
			level = y[0] * (b0 + b1 + b2) / (1.0 + a1 + a2)
			s1 = b2 * y[0] - a2 * level
			s0 = b1 * y[0] - a1 * level + s1
		for i, v in enumerate(y):
			out = b0 * v + s0
			s0 = b1 * v - a1 * out + s1
			s1 = b2 * v - a2 * out
			y[i] = out
	return np.array(y)


def run_both_ways(sections: list[tuple[float, ...]], x: np.ndarray) -> np.ndarray:
	"""Forward and back, so nothing shifts in time; the ends are mirrored."""
	edge = 3 * (2 * len(sections) + 1)
	x = np.concatenate([2 * x[0] - x[edge:0:-1], x, 2 * x[-1] - x[-2:-edge - 2:-1]])
	x = run_filter(sections, x, True)
	return run_filter(sections, x[::-1], True)[::-1][edge:-edge]


def lowpass(x: np.ndarray, freq: float, order: int = 2) -> np.ndarray:
	return run_filter(butter("lowpass", freq, order), x)


def highpass(x: np.ndarray, freq: float, order: int = 2) -> np.ndarray:
	return run_filter(butter("highpass", freq, order), x)


def bandpass(x: np.ndarray, low: float, high: float, order: int = 2) -> np.ndarray:
	return run_filter(butter("bandpass", [low, high], order), x)


def convolve(a: np.ndarray, b: np.ndarray) -> np.ndarray:
	n = len(a) + len(b) - 1
	return np.fft.irfft(np.fft.rfft(a, n) * np.fft.rfft(b, n), n)


def sawtooth(phase: np.ndarray) -> np.ndarray:
	return np.mod(phase, 2 * np.pi) / np.pi - 1.0


def noise(rng: np.random.Generator, seconds: float) -> np.ndarray:
	return rng.standard_normal(count(seconds))


def swept_noise(rng: np.random.Generator, seconds: float, centre, width_octaves: float = 1.0) -> np.ndarray:
	"""Noise through a band whose centre moves: centre(t) gives Hz for an
	array of times. Shaped frame by frame in the frequency domain."""
	x = noise(rng, seconds)
	size, step = 1024, 512
	window = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(size) / size)
	padded = np.concatenate([np.zeros(step), x, np.zeros(step)])
	padded = np.concatenate([padded, np.zeros(-(len(padded) - size) % step)])
	frames = 1 + (len(padded) - size) // step
	f = np.fft.rfftfreq(size, 1 / SR)
	centres = np.maximum(np.asarray(centre(np.arange(frames) * step / SR), dtype=float), 20.0)
	centres = np.broadcast_to(centres, (frames,))
	logf = np.log2(np.maximum(f, 1.0))
	y, weight = np.zeros(len(padded)), np.zeros(len(padded))
	for i in range(frames):
		cut = slice(i * step, i * step + size)
		gain = np.exp(-0.5 * ((logf - np.log2(centres[i])) / (width_octaves / 2.0)) ** 2)
		y[cut] += window * np.fft.irfft(np.fft.rfft(padded[cut] * window) * gain, size)
		weight[cut] += window ** 2
	return (y / np.where(weight > 1e-10, weight, 1.0))[step: step + len(x)]


def room(x: np.ndarray, rng: np.random.Generator, seconds: float = 0.35, mix: float = 0.18, tone: float = 4000.0) -> np.ndarray:
	"""A small wooden room: convolution with decaying, darkened noise."""
	n = count(seconds)
	ir = rng.standard_normal(n) * np.exp(-np.arange(n) / SR / (seconds / 5.0))
	ir = lowpass(ir, tone)
	ir[: count(0.004)] = 0.0
	ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
	wet = convolve(np.concatenate([x, np.zeros(n)]), ir)[: len(x) + n]
	dry = np.concatenate([x, np.zeros(n)])
	return dry * (1.0 - mix) + wet * mix * 3.0


def sine_sweep(f0: float, f1: float, seconds: float, curve: float = 6.0) -> np.ndarray:
	"""A sine that glides from f0 to f1, quickly at first."""
	t = times(seconds)
	freq = f1 + (f0 - f1) * np.exp(-t * curve / seconds)
	return np.sin(2 * np.pi * np.cumsum(freq) / SR)


# --- instruments -------------------------------------------------------------

# A tuned carillon bell: hum, prime, minor-third tierce, quint, nominal and up.
# (ratio to the strike note, loudness, how long it rings relative to the hum)
BELL_PARTIALS = [
	(0.5, 0.55, 1.00), (1.0, 0.80, 0.70), (1.19, 0.45, 0.55), (1.5, 0.25, 0.45),
	(2.0, 0.55, 0.35), (2.51, 0.18, 0.22), (2.99, 0.14, 0.16), (4.07, 0.08, 0.10),
	(5.3, 0.05, 0.06),
]


def bell(freq: float, seconds: float, rng: np.random.Generator, bright: float = 1.0) -> np.ndarray:
	t = times(seconds)
	out = np.zeros_like(t)
	for ratio, loud, ring in BELL_PARTIALS:
		f = freq * ratio
		if f > SR * 0.45:
			continue
		amp = loud * (bright if ratio > 2.2 else 1.0)
		beat = 1.0 + 0.004 * rng.uniform(-1, 1)
		tau = seconds * ring * 0.45
		partial = np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28))
		partial += 0.3 * np.sin(2 * np.pi * f * beat * t)
		out += amp * partial * np.exp(-t / tau)
	strike = bandpass(noise(rng, 0.012), 2500, 7000) * envelope(count(0.012), 0.0005, 0.003)
	out[: len(strike)] += 0.4 * strike * bright
	out *= envelope(len(t), 0.002, 1e9)
	return taper(out, seconds * 0.3)


def wood(freq: float, seconds: float, rng: np.random.Generator, hard: float = 0.5) -> np.ndarray:
	"""A struck piece of timber: a few inharmonic modes that die fast, plus a
	click whose brightness follows how hard it was hit."""
	t = times(seconds)
	out = np.zeros_like(t)
	for i, (ratio, loud) in enumerate([(1.0, 1.0), (2.57, 0.5), (4.9, 0.28), (7.6, 0.12)]):
		f = freq * ratio * (1.0 + 0.01 * rng.uniform(-1, 1))
		if f > SR * 0.45:
			continue
		tau = (0.05 + 0.04 * (1.0 - hard)) / (1.0 + i * 0.8) * (220.0 / freq) ** 0.3
		out += loud * np.sin(2 * np.pi * f * t) * np.exp(-t / tau)
	click_n = count(0.006)
	click = noise(rng, 0.006) * envelope(click_n, 0.0003, 0.0015)
	click = bandpass(click, 800 + 1500 * hard, 3000 + 5000 * hard)
	out[:click_n] += click * (0.4 + 0.8 * hard)
	return out * envelope(len(t), 0.0008, 1e9)


def metal(freq: float, seconds: float, rng: np.random.Generator) -> np.ndarray:
	"""A small brass coin or plate."""
	t = times(seconds)
	out = np.zeros_like(t)
	for ratio, loud, tau in [(1.0, 1.0, 0.18), (2.32, 0.55, 0.12), (4.25, 0.3, 0.07), (6.63, 0.15, 0.05)]:
		f = freq * ratio
		if f > SR * 0.45:
			continue
		out += loud * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / (tau * seconds / 0.35))
	tick = bandpass(noise(rng, 0.004), 4000, 12000) * envelope(count(0.004), 0.0002, 0.001)
	out[: len(tick)] += 0.5 * tick
	return taper(out * envelope(len(t), 0.0005, 1e9), seconds * 0.3)


def pluck(freq: float, seconds: float, rng: np.random.Generator, damping: float = 0.996) -> np.ndarray:
	"""A plucked string (Karplus-Strong): the crossbow."""
	period = int(SR / freq)
	n = count(seconds)
	buf = rng.uniform(-1, 1, period)
	out = np.zeros(n)
	for i in range(n):
		j = i % period
		out[i] = buf[j]
		buf[j] = damping * 0.5 * (buf[j] + buf[(j + 1) % period])
	return out


# --- the sounds --------------------------------------------------------------


def slag_zacht(rng):
	# A club meeting a clay ball gently: a round wooden tock.
	x = wood(380, 0.25, rng, hard=0.3)
	x += 0.5 * lowpass(noise(rng, 0.25), 400) * envelope(count(0.25), 0.001, 0.02)
	return room(x, rng, 0.25, 0.12)


def slag_hard(rng):
	# A full drive: a sharp crack, a heavier body and the ball tearing away.
	x = wood(520, 0.35, rng, hard=0.95)
	x += 0.8 * sine_sweep(160, 70, 0.35) * envelope(count(0.35), 0.001, 0.04)
	x = place(x, 0.35 * swept_noise(rng, 0.3, lambda t: 2500 - 3000 * t, 1.2) * envelope(count(0.3), 0.03, 0.08), 0.02)
	return room(x, rng, 0.3, 0.14)


def bal_raak(rng):
	# Clay through a spirit: a soft thwump and a breath of cold air.
	x = 1.0 * sine_sweep(150, 65, 0.22) * envelope(count(0.22), 0.001, 0.05)
	x += 0.6 * lowpass(noise(rng, 0.22), 700) * envelope(count(0.22), 0.0005, 0.015)
	x = place(x, 0.25 * swept_noise(rng, 0.3, lambda t: 1800 + 4000 * t, 1.0) * envelope(count(0.3), 0.02, 0.08), 0.015)
	return room(x, rng, 0.2, 0.1)


def geest_weg(rng):
	# A spirit comes apart: a small bubble pop, an airy puff, a faint shimmer.
	x = 0.7 * sine_sweep(500, 1300, 0.08, curve=-3.0) * envelope(count(0.08), 0.001, 0.025)
	x = place(x, 0.5 * swept_noise(rng, 0.4, lambda t: 700 + 6000 * t, 1.2) * envelope(count(0.4), 0.005, 0.09), 0.0)
	t = times(0.7)
	shimmer = (np.sin(2 * np.pi * 1568 * t) + 0.6 * np.sin(2 * np.pi * 2349 * t + 1)) * np.exp(-t / 0.18)
	x = place(x, 0.12 * shimmer * envelope(len(t), 0.02, 1e9), 0.03)
	return room(x, rng, 0.3, 0.15)


def bullebak_weg(rng):
	# The bogeyman deflates: a deep bloop, a long sigh of air, a thud.
	x = 0.9 * sine_sweep(110, 320, 0.35, curve=-2.0) * envelope(count(0.35), 0.003, 0.12)
	x += 0.7 * sine_sweep(90, 40, 0.35) * envelope(count(0.35), 0.001, 0.1)
	x = place(x, 0.7 * swept_noise(rng, 1.6, lambda t: 2200 * np.exp(-t * 1.6) + 250, 1.3) * envelope(count(1.6), 0.05, 0.45), 0.05)
	t = times(1.4)
	shimmer = sum(np.sin(2 * np.pi * f * t + i) * 0.5 ** i for i, f in enumerate([784, 1175, 1568])) * np.exp(-t / 0.4)
	x = place(x, 0.1 * shimmer * envelope(len(t), 0.05, 1e9), 0.15)
	return room(x, rng, 0.5, 0.2)


def pijl(rng):
	# The crossbow: a trigger click, a dull twang, a dart hissing off.
	x = wood(1400, 0.03, rng, hard=0.8) * 0.4
	string = pluck(165, 0.3, rng, damping=0.985)
	string = lowpass(string, 2500) * envelope(len(string), 0.001, 0.07)
	x = place(x, string, 0.008)
	x = place(x, 0.3 * swept_noise(rng, 0.18, lambda t: 3000 - 8000 * t, 1.0) * envelope(count(0.18), 0.01, 0.05), 0.01)
	return room(x, rng, 0.2, 0.1)


def windvlaag(rng):
	# The windmill's gust: a swell of air with a creak of timber in it.
	d = 1.5
	x = swept_noise(rng, d, lambda t: 300 + 700 * np.sin(np.pi * np.clip(t / d, 0, 1)) ** 1.5, 1.3)
	env = np.sin(np.pi * np.clip(times(d) / d, 0, 1)) ** 1.6
	x = x[: len(env)] * env
	t = times(0.35)
	saw = sawtooth(2 * np.pi * (85 + 10 * np.sin(2 * np.pi * 3 * t)) * t)
	creak = bandpass(saw * (0.5 + 0.5 * rng.uniform(0, 1, len(t)) ** 4), 400, 1400) * np.sin(np.pi * t / 0.35)
	x = place(x, 0.15 * creak, 0.1)
	return x


def ijspegel_schot(rng):
	# An icicle let go: a quick high whoosh and a glassy ring.
	x = 0.6 * swept_noise(rng, 0.35, lambda t: 900 + 8000 * t, 1.0) * envelope(count(0.35), 0.01, 0.08)
	t = times(0.6)
	glass = sum(np.sin(2 * np.pi * f * t + i) * a * np.exp(-t / d) for i, (f, a, d) in enumerate([(3136, 1.0, 0.18), (4410, 0.6, 0.12), (5920, 0.4, 0.08)]))
	x = place(x, 0.22 * glass * envelope(len(t), 0.003, 1e9), 0.0)
	return room(x, rng, 0.3, 0.15)


def ijs_raak(rng):
	# Ice on a spirit: a crack and a scatter of tiny crystal pings.
	x = 0.8 * highpass(noise(rng, 0.03), 2000) * envelope(count(0.03), 0.0003, 0.006)
	x += 0.0
	x = place(x, 0.4 * sine_sweep(220, 90, 0.12) * envelope(count(0.12), 0.001, 0.03), 0.0)
	for _ in range(14):
		f = rng.uniform(2600, 7500)
		dur = rng.uniform(0.06, 0.25)
		t = times(dur)
		ping = np.sin(2 * np.pi * f * t) * np.exp(-t / (dur / 4)) * envelope(len(t), 0.0005, 1e9)
		x = place(x, rng.uniform(0.05, 0.18) * ping, rng.uniform(0.0, 0.09))
	return room(x, rng, 0.3, 0.18)


def toren_bouw(rng):
	# A tower set down: two mallet knocks on timber and a settle of dust.
	x = wood(190, 0.3, rng, hard=0.7)
	x = place(x, 0.8 * wood(215, 0.3, rng, hard=0.6), 0.14)
	x = place(x, 0.3 * lowpass(noise(rng, 0.5), 600) * envelope(count(0.5), 0.03, 0.12), 0.18)
	return room(x, rng, 0.35, 0.18)


def toren_klaar(rng):
	# A tower ready for work: two strikes of a little hand bell.
	x = bell(1318.5, 1.1, rng, bright=0.8)
	x = place(x, 0.7 * bell(1318.5, 1.1, rng, bright=0.8), 0.16)
	return x


def toren_verkocht(rng):
	# A tower sold: a wooden knock and coins falling into a purse.
	x = 0.6 * wood(240, 0.25, rng, hard=0.5)
	for i, f in enumerate([2600, 2300, 2450]):
		x = place(x, 0.5 * metal(f, 0.25, rng), 0.08 + 0.07 * i + rng.uniform(0, 0.01))
	return room(x, rng, 0.3, 0.12)


def duit(rng):
	# One coin picked up: a bright clink.
	x = metal(2350, 0.35, rng)
	x = place(x, 0.35 * metal(3520, 0.2, rng), 0.035)
	return x


def knal(rng):
	# The blast: a deep boom with a hiss of steam after it.
	x = 1.0 * sine_sweep(75, 32, 0.8, curve=4.0) * envelope(count(0.8), 0.002, 0.22)
	x += 0.9 * lowpass(noise(rng, 0.8), 500, order=4) * envelope(count(0.8), 0.001, 0.09)
	x[: count(0.01)] += 0.4 * bandpass(noise(rng, 0.01), 1000, 5000)
	steam = bandpass(noise(rng, 1.0), 3000, 9000) * envelope(count(1.0), 0.04, 0.3)
	x = place(x, 0.1 * steam, 0.06)
	return room(x, rng, 0.5, 0.2, tone=2500)


def inslag(rng):
	# A struck ball into the bog: air drawn in for as long as the spirits are
	# pulled, then a deep wet thump and a slap of mud.
	pull = count(0.3)
	x = 0.45 * swept_noise(rng, 0.3, lambda t: 250 + 2600 * (t / 0.3) ** 2, 0.8) * np.linspace(0.05, 1.0, pull) ** 2
	thump = sine_sweep(105, 38, 0.6, curve=5.0) * envelope(count(0.6), 0.002, 0.15)
	thump += 0.7 * lowpass(noise(rng, 0.6), 350, order=4) * envelope(count(0.6), 0.001, 0.06)
	x = place(x, thump, 0.3)
	mud = bandpass(noise(rng, 0.45), 600, 2800) * envelope(count(0.45), 0.008, 0.1)
	x = place(x, 0.3 * mud, 0.31)
	return room(x, rng, 0.4, 0.15, tone=3000)


def tokkel_grijp(rng):
	# Hands on the zipline: the trolley's iron clanks onto the rope and its
	# wheel starts to hum along it.
	x = 0.8 * metal(1150, 0.3, rng)
	x = place(x, 0.5 * wood(320, 0.15, rng, hard=0.8), 0.0)
	hum = swept_noise(rng, 0.55, lambda t: 420 + 900 * (t / 0.55), 0.5) * envelope(count(0.55), 0.06, 0.2)
	x = place(x, 0.35 * hum, 0.03)
	return room(x, rng, 0.3, 0.12)


def tokkel_los(rng):
	# Letting go of the zipline: the rope twangs back and the trolley ticks.
	x = 0.7 * pluck(146.8, 0.6, rng, damping=0.993)
	x = place(x, 0.4 * wood(900, 0.06, rng, hard=0.7), 0.01)
	return room(x, rng, 0.3, 0.12)


def springplank(rng):
	# A launcher fires: a thump of the board and the spring's boing under it.
	d = 0.55
	t = times(d)
	pitch = 95 + 140 * (1 - np.exp(-t / 0.06)) * (1 + 0.12 * np.sin(2 * np.pi * 11 * t) * np.exp(-t / 0.2))
	boing = np.sin(2 * np.pi * np.cumsum(pitch) / SR) * envelope(len(t), 0.004, 0.16)
	x = 0.9 * wood(150, 0.25, rng, hard=0.9)
	x = place(x, 0.7 * boing, 0.01)
	x = place(x, 0.25 * lowpass(noise(rng, 0.3), 900) * envelope(count(0.3), 0.002, 0.04), 0.0)
	return room(x, rng, 0.35, 0.15)


def klik(rng):
	# A small dry tick of a wooden button.
	return wood(1700, 0.05, rng, hard=0.6) * 0.8


def open_(rng):
	# A page turned open, ending on a light tick.
	d = 0.2
	paper = bandpass(noise(rng, d), 1800, 7000) * (0.6 + 0.4 * np.sin(2 * np.pi * 31 * times(d)) ** 2)
	paper *= np.sin(np.pi * times(d) / d) ** 2
	x = 0.4 * paper
	return place(x, 0.5 * wood(1250, 0.06, rng, hard=0.5), 0.15)


open_.__name__ = "open"


def dicht(rng):
	# A page laid down, ending on a lower tick.
	d = 0.13
	paper = bandpass(noise(rng, d), 1200, 5000) * np.sin(np.pi * times(d) / d) ** 2
	x = 0.35 * paper
	return place(x, 0.6 * wood(820, 0.07, rng, hard=0.45), 0.09)


def fout(rng):
	# Not allowed: two dull knocks on a table.
	x = lowpass(wood(150, 0.18, rng, hard=0.3), 1500)
	return place(x, 0.8 * lowpass(wood(140, 0.18, rng, hard=0.3), 1500), 0.11)


def sfeer(rng):
	"""A seamless 24 s loop: wind over the polder, a few birds and one
	distant bell. Everything is built circularly, so the end runs into the
	start without a seam."""
	seconds = 24.0
	n = count(seconds)
	t = np.arange(n) / SR

	def band(low, high):
		# Filtering white noise in the frequency domain of the whole loop
		# makes noise that is periodic in the loop length.
		spec = np.fft.rfft(rng.standard_normal(n))
		f = np.fft.rfftfreq(n, 1 / SR)
		shape = 1.0 / (1.0 + ((f - (low + high) / 2) / ((high - low) / 2)) ** 4)
		shape /= np.sqrt(np.maximum(f, 20.0) / 100.0)
		return np.fft.irfft(spec * shape, n)

	def lfo(cycles, phase=0.0):
		return 0.5 + 0.5 * np.sin(2 * np.pi * cycles * t / seconds + phase)

	low = band(80, 500)
	mid = band(400, 1500)
	high = band(1800, 5000)
	x = low / np.std(low) * (0.5 + 0.5 * lfo(2, 0.3) * lfo(5, 1.1))
	x += 0.4 * mid / np.std(mid) * lfo(3, 2.0) ** 2
	x += 0.08 * high / np.std(high) * lfo(4, 0.7) ** 3
	x *= 0.25

	def add_circular(sound, at):
		start = count(at)
		idx = (start + np.arange(len(sound))) % n
		np.add.at(x, idx, sound)

	for at, f in [(3.1, 3800), (3.35, 4200), (9.7, 3300), (17.2, 4600), (17.4, 4100), (17.55, 4400)]:
		d = 0.09
		tt = times(d)
		chirp = np.sin(2 * np.pi * np.cumsum(f + 900 * np.sin(2 * np.pi * tt / d)) / SR) * np.sin(np.pi * tt / d) ** 2
		add_circular(0.05 * chirp, at)
	distant = lowpass(bell(note(-5), 4.0, rng, bright=0.4), 1800)
	add_circular(0.12 * distant, 13.0)
	# High-pass circularly too: run the filter over two loops and keep the second.
	twice = run_filter(butter("highpass", 40), np.concatenate([x, x]))
	return twice[n:]


# Feeding a tower. One body for each stof, always the same hopper around it.


def hopper(rng, hard: float) -> np.ndarray:
	"""The iron-bound box on the side of a tower, when something drops in."""
	x = wood(135, 0.3, rng, hard=hard)
	x = place(x, 0.45 * wood(118, 0.2, rng, hard=0.4), 0.085)
	return place(x, 0.22 * wood(142, 0.15, rng, hard=0.3), 0.15)


def voer_ijzer(rng):
	# An iron ball in the hopper: a clonk that rings.
	x = hopper(rng, 0.8)
	x = place(x, 0.75 * metal(410, 0.7, rng), 0.0)
	return room(place(x, 0.3 * metal(388, 0.4, rng), 0.085), rng, 0.3, 0.14)


def voer_turf(rng):
	# A sod of peat: a thud with crumbs after it, nothing that rings.
	x = lowpass(hopper(rng, 0.3), 900)
	x = place(x, 0.9 * sine_sweep(120, 62, 0.2) * envelope(count(0.2), 0.001, 0.05), 0.0)
	for _ in range(7):
		crumb = bandpass(noise(rng, 0.03), 500, 1900) * envelope(count(0.03), 0.001, 0.007)
		x = place(x, rng.uniform(0.1, 0.3) * crumb, rng.uniform(0.05, 0.22))
	return room(x, rng, 0.25, 0.12, tone=2000)


def voer_barnsteen(rng):
	# Amber: light, and it chimes against the iron like a glass bead.
	x = 0.7 * hopper(rng, 0.6)
	t = times(0.6)
	for i, (f, loud, ring) in enumerate([(1174.7, 1.0, 0.16), (1761, 0.5, 0.11), (2960, 0.25, 0.06)]):
		x = place(x, 0.42 * loud * np.sin(2 * np.pi * f * t + i) * np.exp(-t / ring) * envelope(len(t), 0.001, 1e9), 0.004)
		x = place(x, 0.2 * loud * np.sin(2 * np.pi * f * t) * np.exp(-t / ring) * envelope(len(t), 0.001, 1e9), 0.09)
	return room(x, rng, 0.3, 0.16)


def verre(rng):
	# From far away: the iron band of the hopper sings, twice, the second higher.
	x = bell(587.3, 0.9, rng, bright=0.7)
	return room(place(x, 0.9 * bell(880, 1.1, rng, bright=0.7), 0.11), rng, 0.3, 0.12)


def kanjer_klap(rng):
	# From very far: a cannonball into a gate. The whole tower shakes.
	x = 1.0 * sine_sweep(120, 40, 0.7, curve=5.0) * envelope(count(0.7), 0.001, 0.16)
	x = place(x, 0.9 * wood(92, 0.4, rng, hard=1.0), 0.0)
	x = place(x, 0.45 * metal(233, 0.35, rng), 0.0)
	for _ in range(12):
		chip = wood(rng.uniform(300, 900), 0.06, rng, hard=0.6)
		x = place(x, rng.uniform(0.04, 0.14) * chip, rng.uniform(0.08, 0.5) ** 1.3)
	return room(x, rng, 0.5, 0.2, tone=3000)


def kanjer_klok(rng):
	# And the church bell it might as well have hit.
	x = bell(196, 3.2, rng, bright=1.3)
	x = place(x, 0.5 * lowpass(noise(rng, 0.05), 900) * envelope(count(0.05), 0.0005, 0.01), 0.0)
	return room(x, rng, 0.6, 0.16)


def honger(rng):
	# A hammer falls on nothing, and the timber groans for food.
	x = 0.8 * wood(620, 0.06, rng, hard=0.7)
	x = place(x, 0.5 * wood(210, 0.12, rng, hard=0.2), 0.05)
	d = 0.75
	t = times(d)
	pitch = 92 - 26 * t / d + 3 * np.sin(2 * np.pi * 5.3 * t)
	groan = sawtooth(2 * np.pi * np.cumsum(pitch) / SR)
	groan = bandpass(groan, 180, 720) * np.sin(np.pi * t / d) ** 1.5
	return room(place(x, 0.55 * groan, 0.13), rng, 0.3, 0.15, tone=2500)


def slaap(rng):
	# A tower put to sleep: three sighing notes down, and its breath goes out.
	x = silence(1.4)
	for i, f in enumerate([523.3, 440, 311.1]):
		d = 0.7
		t = times(d)
		tone = np.sin(2 * np.pi * f * t * (1 - 0.02 * t / d)) + 0.25 * np.sin(4 * np.pi * f * t)
		x = place(x, 0.4 * tone * np.sin(np.pi * t / d) ** 2, 0.24 * i)
	breath = swept_noise(rng, 1.3, lambda t: 1300 * np.exp(-1.5 * t) + 160, 1.1)
	x = place(x, 0.8 * breath * np.sin(np.pi * times(1.3) / 1.3) ** 2, 0.1)
	return room(x, rng, 0.5, 0.25, tone=2600)


# The new towers.


def vuurbaak(rng):
	# The basket flares: a whoomp of flame and a few snaps.
	x = swept_noise(rng, 0.75, lambda t: 190 + 520 * np.exp(-5 * t), 1.5) * envelope(count(0.75), 0.05, 0.17)
	x = place(x, 0.5 * sine_sweep(85, 48, 0.35) * envelope(count(0.35), 0.02, 0.09), 0.0)
	for _ in range(6):
		snap = bandpass(noise(rng, 0.012), 1800, 6500) * envelope(count(0.012), 0.0003, 0.002)
		x = place(x, rng.uniform(0.15, 0.4) * snap, rng.uniform(0.04, 0.5))
	return x


def donderbus(rng):
	# A blunderbuss: a flat bark, and the scrap iron rattles out after it.
	x = 1.0 * lowpass(noise(rng, 0.4), 1500, order=4) * envelope(count(0.4), 0.0005, 0.045)
	x += 0.9 * sine_sweep(150, 48, 0.4) * envelope(count(0.4), 0.001, 0.07)
	for _ in range(9):
		x = place(x, rng.uniform(0.04, 0.1) * metal(rng.uniform(900, 2600), 0.08, rng), rng.uniform(0.01, 0.13))
	return room(x, rng, 0.45, 0.22, tone=3000)


def blijde(rng):
	# A trebuchet lets go: the beam groans, the sling whips over, the frame lands.
	t = times(0.4)
	groan = bandpass(sawtooth(2 * np.pi * np.cumsum(60 + 70 * t / 0.4) / SR), 220, 1100) * (t / 0.4) ** 1.5
	x = place(silence(0.4), 0.5 * groan, 0.0)
	whip = swept_noise(rng, 0.45, lambda t: 350 + 2600 * np.sin(np.pi * np.clip(t / 0.45, 0, 1)), 1.0)
	x = place(x, 0.7 * whip * np.sin(np.pi * times(0.45) / 0.45) ** 2, 0.2)
	x = place(x, 1.0 * wood(84, 0.4, rng, hard=0.6), 0.42)
	return room(place(x, 0.35 * wood(97, 0.3, rng, hard=0.4), 0.6), rng, 0.4, 0.18)


def steen_raak(rng):
	# Its stone comes down: earth, a crack, and rubble that settles.
	x = 1.0 * sine_sweep(110, 36, 0.6, curve=5.0) * envelope(count(0.6), 0.001, 0.13)
	x += 0.8 * lowpass(noise(rng, 0.6), 700, order=4) * envelope(count(0.6), 0.001, 0.05)
	for _ in range(10):
		x = place(x, rng.uniform(0.06, 0.2) * wood(rng.uniform(240, 620), 0.07, rng, hard=0.7), 0.05 + rng.uniform(0, 0.4) ** 1.2)
	return room(x, rng, 0.35, 0.16, tone=2500)


def crackle(rng, seconds: float, snaps: int) -> np.ndarray:
	"""Electric snapping: short bright ticks, thick at first, then thin."""
	x = silence(seconds)
	for _ in range(snaps):
		d = rng.uniform(0.003, 0.012)
		tick = bandpass(noise(rng, d), 1500, 9000) * envelope(count(d), 0.0002, d / 3)
		x = place(x, rng.uniform(0.2, 1.0) * tick, (seconds - 0.03) * rng.uniform(0, 1) ** 2.5)
	return x


def weerlicht(rng):
	# Lightning close by: a tearing crack and a short roll of thunder.
	x = 0.9 * crackle(rng, 0.28, 46)
	x = place(x, 0.8 * highpass(noise(rng, 0.05), 1200) * envelope(count(0.05), 0.0003, 0.01), 0.0)
	roll = lowpass(noise(rng, 0.9), 210, order=4) * envelope(count(0.9), 0.02, 0.22)
	return room(place(x, 2.2 * roll, 0.03), rng, 0.5, 0.2)


def vonk_over(rng):
	# Lightning that jumps from one spirit to the next: only the snap.
	x = 0.8 * crackle(rng, 0.13, 20)
	t = times(0.13)
	buzz = highpass(sawtooth(2 * np.pi * 116 * t), 900) * np.exp(-t / 0.035)
	return place(x, 0.35 * buzz, 0.0)


# The supply.


def ader(rng):
	# A vein gives a ball: earth lets go with a plop, and it rolls to a stop.
	x = 0.9 * sine_sweep(170, 330, 0.09, curve=-2.0) * envelope(count(0.09), 0.002, 0.035)
	x = place(x, 0.5 * lowpass(noise(rng, 0.14), 900) * envelope(count(0.14), 0.004, 0.03), 0.0)
	for at in [0.13, 0.2, 0.25]:
		x = place(x, 0.22 * lowpass(wood(260, 0.06, rng, hard=0.2), 1200), at)
	return x


def molen_vangt(rng):
	# The mill takes a ball in its cup.
	x = 0.7 * lowpass(wood(300, 0.12, rng, hard=0.15), 1300)
	return place(x, 0.3 * wood(455, 0.05, rng, hard=0.3), 0.045)


def mill_stroke(rng, freq: float) -> np.ndarray:
	"""A mill strikes. Soft wood on a note, for there may be ten of them: the
	three notes are a fifth and an octave of each other and never quarrel."""
	x = lowpass(wood(freq, 0.18, rng, hard=0.35), 2600)
	t = times(0.3)
	x = place(x, 0.4 * np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.06) * envelope(len(t), 0.002, 1e9), 0.0)
	return place(x, 0.12 * swept_noise(rng, 0.16, lambda t: 900 + 0 * t, 1.0) * envelope(count(0.16), 0.02, 0.04), 0.01)


def molen_slaat_1(rng):
	return mill_stroke(rng, 196.0)


def molen_slaat_2(rng):
	return mill_stroke(rng, 293.7)


def molen_slaat_3(rng):
	return mill_stroke(rng, 392.0)


# The attack.


def nest_breekt(rng):
	# A nest comes down: it bursts, what lived in it screams away upward, and
	# the timber falls for a second and a half.
	x = 1.0 * sine_sweep(95, 28, 1.3, curve=5.0) * envelope(count(1.3), 0.001, 0.34)
	x += 0.9 * lowpass(noise(rng, 1.3), 900, order=4) * envelope(count(1.3), 0.001, 0.1)
	d = 1.3
	t = times(d)
	flight = 330 * 2 ** (1.6 * t / d) * (1 + 0.03 * np.sin(2 * np.pi * 9 * t))
	voices = sum(np.sin(2 * np.pi * ratio * np.cumsum(flight) / SR + i) for i, ratio in enumerate([1.0, 1.189, 1.498]))
	x = place(x, 0.16 * voices * np.sin(np.pi * t / d) ** 2, 0.12)
	x = place(x, 0.45 * swept_noise(rng, d, lambda t: 500 + 2600 * t, 1.2) * np.sin(np.pi * t / d) ** 2, 0.1)
	for _ in range(26):
		beam = wood(rng.uniform(90, 420), 0.18, rng, hard=rng.uniform(0.4, 0.9))
		x = place(x, rng.uniform(0.08, 0.35) * beam, 0.08 + 1.5 * rng.uniform(0, 1) ** 1.4)
	return room(x, rng, 0.7, 0.24, tone=3200)


def verlies(rng):
	# Something of ours is gone: a flame pinched out, and a hollow step down.
	x = 0.5 * bandpass(noise(rng, 0.22), 2500, 7500) * envelope(count(0.22), 0.004, 0.05)
	for at, f in [(0.03, 174.6), (0.2, 130.8)]:
		t = times(0.55)
		tone = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2.76 * f * t) * np.exp(-t / 0.05)
		x = place(x, 0.7 * tone * np.exp(-t / 0.14) * envelope(len(t), 0.002, 1e9), at)
	return room(x, rng, 0.4, 0.2, tone=2200)


# The warnings. Each has a shape of its own, for the player acts on the sound
# alone: the howl rises and falls, the stare stands still and shivers, the
# stamp and the anchor grow until they hit, the call is a horn blown twice.


def voice(pitch: np.ndarray, tones: list[tuple[float, float]]) -> np.ndarray:
	"""A throat: a buzzing tone through the bands that make a vowel."""
	buzz = sawtooth(2 * np.pi * np.cumsum(pitch) / SR)
	out = 0.4 * lowpass(buzz, float(np.max(pitch)) * 1.6)
	for centre, loud in tones:
		out += loud * bandpass(buzz, centre * 0.8, centre * 1.25)
	return out


def huil(rng):
	# The weerwolf, a second before it leaps: up, held, and off the end.
	d = 1.0
	t = times(d)
	pitch = 300 + 330 * np.clip(t / 0.28, 0, 1) ** 0.6 - 190 * np.clip((t - 0.7) / 0.3, 0, 1) ** 1.5
	pitch *= 1 + 0.012 * np.sin(2 * np.pi * 6 * t) * np.clip(t / 0.4, 0, 1)
	shape = np.clip(t / 0.06, 0, 1) * np.clip((d - t) / 0.18, 0, 1)
	x = (voice(pitch, [(650, 0.9), (1150, 0.4)]) + 0.6 * np.sin(2 * np.pi * np.cumsum(pitch) / SR)) * shape
	x += 0.06 * swept_noise(rng, d, lambda t: 1500 + 0 * t, 1.0) * shape
	return room(x, rng, 0.7, 0.25, tone=3000)


def staar(rng):
	# The mare stares for as long as this lasts: two glasses that do not agree.
	d = 2.4
	t = times(d)
	x = silence(d)
	for f, loud in [(1318.5, 0.6), (1329, 0.6), (1975, 0.35), (1990.5, 0.35), (2637, 0.12)]:
		x += loud * np.sin(2 * np.pi * f * t * (1 + 0.012 * t / d))
	x *= (0.55 + 0.45 * np.sin(2 * np.pi * (5 + 4 * t / d) * t)) * np.clip(t / 0.15, 0, 1) * (0.45 + 0.55 * t / d) * np.clip((d - t) / 0.08, 0, 1)
	x += 0.05 * bandpass(noise(rng, d), 3000, 7000) * (t / d)
	return x


def draad_knapt(rng):
	# Its thread snaps before it was done.
	x = 0.8 * highpass(noise(rng, 0.02), 2500) * envelope(count(0.02), 0.0003, 0.004)
	t = times(0.35)
	fall = 1650 * np.exp(-t / 0.2)
	return room(place(x, 0.4 * np.sin(2 * np.pi * np.cumsum(fall) / SR) * np.exp(-t / 0.08), 0.0), rng, 0.25, 0.15)


def stamp_op(rng):
	# The bullebak rears up, for 1.1 seconds: a growl that climbs and swells.
	d = 1.1
	t = times(d)
	pitch = 52 + 75 * (t / d) ** 1.6
	growl = voice(pitch, [(280, 0.8), (620, 0.4)]) * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t))
	x = growl * (0.25 + 0.75 * (t / d) ** 1.5) * np.clip(t / 0.05, 0, 1)
	x += 0.35 * swept_noise(rng, d, lambda t: 200 + 900 * (t / d) ** 2, 1.0) * (t / d) ** 2
	return taper(x, 0.05)


def stamp_neer(rng):
	# And its foot comes down.
	x = 1.0 * sine_sweep(92, 30, 0.7, curve=5.0) * envelope(count(0.7), 0.001, 0.18)
	x += 0.8 * lowpass(noise(rng, 0.7), 420, order=4) * envelope(count(0.7), 0.001, 0.07)
	x = place(x, 0.3 * bandpass(noise(rng, 0.4), 400, 2200) * envelope(count(0.4), 0.01, 0.09), 0.03)
	return room(x, rng, 0.45, 0.18, tone=2200)


def anker_op(rng):
	# The Schipper swings his anchor: chain, round and round, ever faster.
	d = 1.1
	x = silence(d)
	at, gap = 0.0, 0.2
	while at < d - 0.05:
		for i in range(3):
			link = metal(rng.uniform(620, 980), 0.09, rng)
			x = place(x, (0.25 + 0.5 * at / d) * link, min(at + 0.014 * i, d - 0.09))
		turn = swept_noise(rng, 0.2, lambda t: 420 + 500 * np.sin(np.pi * np.clip(t / 0.2, 0, 1)), 0.9)
		x = place(x, (0.3 + 0.7 * at / d) * turn * np.sin(np.pi * times(0.2) / 0.2) ** 2, at)
		at += gap
		gap = max(gap * 0.82, 0.07)
	return x


def anker_neer(rng):
	# The anchor sweeps by.
	x = 0.9 * metal(150, 1.1, rng)
	x = place(x, 0.9 * sine_sweep(100, 38, 0.5) * envelope(count(0.5), 0.001, 0.11), 0.0)
	x = place(x, 0.5 * swept_noise(rng, 0.4, lambda t: 1500 - 2800 * t, 1.1) * envelope(count(0.4), 0.02, 0.1), 0.0)
	return room(x, rng, 0.5, 0.2)


def roep(rng):
	# He calls his crew by name, and it is a horn in the mist: short, then long.
	x = silence(1.9)
	for at, d in [(0.0, 0.4), (0.52, 1.3)]:
		t = times(d)
		shape = np.clip(t / 0.07, 0, 1) * np.clip((d - t) / 0.2, 0, 1)
		for f in (110.0, 164.8):
			pitch = f * (1 - 0.05 * np.exp(-t / 0.05)) * np.ones_like(t)
			x = place(x, 0.5 * lowpass(voice(pitch, [(420, 0.7), (760, 0.3)]), 1500) * shape, at)
	return room(x, rng, 0.9, 0.3, tone=1600)


def schipper_kentert(rng):
	# The Schipper enters another phase: a ship's bell, cracked, and planks that give.
	x = 0.8 * bell(277.2, 1.6, rng, bright=1.2)
	x = place(x, 0.5 * bell(290, 1.4, rng, bright=1.0), 0.02)
	t = times(0.8)
	strain = bandpass(sawtooth(2 * np.pi * np.cumsum(44 + 60 * t) / SR), 200, 900) * np.sin(np.pi * t / 0.8)
	x = place(x, 0.6 * strain, 0.1)
	return room(x, rng, 0.6, 0.24, tone=2600)


def sprong(rng):
	# The leap itself: a snarl that goes by.
	d = 0.5
	t = times(d)
	pitch = 210 - 120 * t / d
	x = voice(pitch, [(700, 0.6), (1500, 0.4)]) * (0.55 + 0.45 * np.sin(2 * np.pi * 38 * t)) * np.sin(np.pi * t / d) ** 0.8
	return x + 0.6 * swept_noise(rng, d, lambda t: 700 + 2400 * t, 1.1) * np.sin(np.pi * t / d) ** 2


def verijdeld(rng):
	# Broken off by a good stroke: a knock, a yelp, and it is over.
	x = 0.8 * wood(440, 0.12, rng, hard=0.9)
	t = times(0.28)
	yelp = 520 + 500 * np.sin(np.pi * np.clip(t / 0.28, 0, 1)) ** 2 - 260 * t / 0.28
	x = place(x, 0.6 * np.sin(2 * np.pi * np.cumsum(yelp) / SR) * np.sin(np.pi * t / 0.28) ** 1.5, 0.03)
	return room(x, rng, 0.3, 0.15)


def suf(rng):
	# Struck silly: a blow on the skull and a head that hums and turns.
	x = 0.9 * wood(170, 0.2, rng, hard=0.5)
	d = 1.0
	t = times(d)
	hum = sum(np.sin(2 * np.pi * f * t + 1.6 * np.sin(2 * np.pi * 3.1 * t + i)) for i, f in enumerate([554, 740]))
	return room(place(x, 0.28 * hum * np.exp(-t / 0.3) * envelope(len(t), 0.03, 1e9), 0.04), rng, 0.3, 0.18)


# Thieves and shields.


def graai(rng):
	# An aardman grabs a ball: two quick scrapes and a mean little chuckle.
	x = silence(0.55)
	for at in (0.0, 0.09):
		scrape = bandpass(noise(rng, 0.07), 900, 3200) * np.sin(np.pi * times(0.07) / 0.07)
		x = place(x, 0.6 * scrape, at)
	for i, at in enumerate((0.2, 0.31, 0.42)):
		t = times(0.075)
		pitch = np.full(len(t), 235.0 - 22 * i)
		x = place(x, 0.7 * voice(pitch, [(820, 0.8), (1500, 0.4)]) * np.sin(np.pi * t / 0.075) ** 1.2, at)
	return room(x, rng, 0.25, 0.14)


def laat_vallen(rng):
	# It drops what it stole: a ball on the ground, twice.
	x = 0.9 * lowpass(wood(205, 0.15, rng, hard=0.4), 1800)
	return place(x, 0.4 * lowpass(wood(215, 0.12, rng, hard=0.3), 1800), 0.17)


def meegenomen(rng):
	# It got away with it: the chuckle, going down a hole.
	x = silence(0.8)
	for i in range(5):
		t = times(0.08)
		pitch = np.full(len(t), 220.0 * 0.86 ** i)
		x = place(x, 0.7 * 0.75 ** i * voice(pitch, [(700 * 0.88 ** i, 0.8)]) * np.sin(np.pi * t / 0.08) ** 1.2, 0.13 * i)
	return room(x, rng, 0.6, 0.35, tone=1800)


def schild(rng):
	# A ball on a drowned man's shield: wet planks, dull.
	x = lowpass(wood(255, 0.2, rng, hard=0.7), 1900)
	x += 0.5 * lowpass(noise(rng, 0.2), 650) * envelope(count(0.2), 0.0005, 0.02)
	return place(x, 0.16 * metal(740, 0.12, rng), 0.004)


# What a player puts on the ball.


def vlam(rng):
	# A spirit catches fire: a hiss and a lick of flame.
	x = 0.6 * bandpass(noise(rng, 0.4), 2200, 8000) * envelope(count(0.4), 0.008, 0.07)
	return place(x, 0.9 * swept_noise(rng, 0.4, lambda t: 300 + 900 * t, 1.2) * envelope(count(0.4), 0.05, 0.1), 0.0)


def jacht(rng):
	# The Wilde Jacht: a spirit bursts and takes others along.
	x = 0.9 * sine_sweep(135, 50, 0.4) * envelope(count(0.4), 0.001, 0.09)
	x += 0.8 * lowpass(noise(rng, 0.4), 1400) * envelope(count(0.4), 0.0005, 0.04)
	return room(place(x, 0.3 * swept_noise(rng, 0.35, lambda t: 1500 + 3500 * t, 1.0) * envelope(count(0.35), 0.02, 0.09), 0.02), rng, 0.3, 0.16)


def ketting(rng):
	# The ball turns to the next one: a bright knock that sings off.
	x = 0.7 * wood(690, 0.1, rng, hard=0.9)
	t = times(0.35)
	return place(x, 0.4 * np.sin(2 * np.pi * np.cumsum(1250 - 700 * t) / SR) * np.exp(-t / 0.07) * envelope(len(t), 0.002, 1e9), 0.0)


# Getting about.


def polsstok(rng):
	# The pole goes in the ground, bends, and swings somebody up.
	x = 0.9 * lowpass(wood(150, 0.18, rng, hard=0.6), 2000)
	t = times(0.3)
	bend = bandpass(sawtooth(2 * np.pi * np.cumsum(70 + 160 * t) / SR), 300, 1200) * np.sin(np.pi * t / 0.3) ** 2
	x = place(x, 0.4 * bend, 0.04)
	return place(x, 0.5 * swept_noise(rng, 0.4, lambda t: 450 + 2600 * t, 1.1) * np.sin(np.pi * times(0.4) / 0.4) ** 2, 0.12)


def balrit(rng):
	# Feet on a ball that is already going: a slap of soles and a rush of air.
	x = 0.7 * wood(330, 0.12, rng, hard=0.6)
	x = place(x, 0.4 * wood(350, 0.1, rng, hard=0.5), 0.07)
	return place(x, 0.8 * swept_noise(rng, 0.7, lambda t: 500 + 1900 * np.sqrt(t), 1.1) * envelope(count(0.7), 0.1, 0.2), 0.04)


def meeslag(rng):
	# A friend struck on their way: a club on a stout behind, and up they go.
	x = 0.9 * wood(210, 0.2, rng, hard=0.6)
	x = place(x, 0.7 * lowpass(noise(rng, 0.1), 1100) * envelope(count(0.1), 0.0005, 0.02), 0.0)
	return room(place(x, 0.8 * swept_noise(rng, 0.8, lambda t: 380 + 2300 * t, 1.0) * envelope(count(0.8), 0.06, 0.24), 0.03), rng, 0.3, 0.12)


def luchtsprong(rng):
	# A jump off nothing: one puff.
	return swept_noise(rng, 0.28, lambda t: 1500 - 3600 * t, 1.1) * envelope(count(0.28), 0.012, 0.06)


def startklok(rng):
	# The clock of a race begins: tick, tock.
	x = 0.8 * wood(980, 0.05, rng, hard=0.7)
	return place(x, 0.9 * wood(740, 0.06, rng, hard=0.6), 0.13)


def doorgang(rng):
	# A point of the race passed: one stroke of a hand bell.
	return bell(784, 0.8, rng, bright=0.7)


def eindklok(rng):
	# The end of a race: the hand bell again, three times and gladly.
	x = bell(1046.5, 1.0, rng, bright=0.8)
	x = place(x, bell(1318.5, 1.0, rng, bright=0.8), 0.13)
	return place(x, bell(1568, 1.4, rng, bright=0.8), 0.26)


def korpsklok(rng):
	# The bell at the top of the house. It was cast cheaply.
	x = bell(330, 2.4, rng, bright=1.2)
	return room(place(x, 0.35 * bell(337, 2.0, rng, bright=1.0), 0.0), rng, 0.5, 0.14)


SOUNDS = [
	slag_zacht, slag_hard, bal_raak, geest_weg, bullebak_weg, pijl, windvlaag,
	ijspegel_schot, ijs_raak, toren_bouw, toren_klaar, toren_verkocht, duit,
	knal, inslag, tokkel_grijp, tokkel_los, springplank, klik, open_, dicht, fout, sfeer,
	voer_ijzer, voer_turf, voer_barnsteen, verre, kanjer_klap, kanjer_klok, honger,
	slaap, vuurbaak, donderbus, blijde, steen_raak, weerlicht, vonk_over, ader,
	molen_vangt, molen_slaat_1, molen_slaat_2, molen_slaat_3, nest_breekt, verlies,
	huil, staar, draad_knapt, stamp_op, stamp_neer, anker_op, anker_neer, roep,
	schipper_kentert, sprong, verijdeld, suf, graai, laat_vallen, meegenomen, schild,
	vlam, jacht, ketting, polsstok, balrit, meeslag, luchtsprong, startklok, doorgang,
	eindklok, korpsklok,
]
LOOPS = {"sfeer"}


# --- finishing and checking --------------------------------------------------


def finish(name: str, x: np.ndarray) -> np.ndarray:
	x = np.asarray(x, dtype=float)
	if name in LOOPS:
		x = x - np.mean(x)
		return x / np.max(np.abs(x)) * PEAK
	x = run_both_ways(butter("highpass", 30), x)
	# Trim the tail once it has fallen 70 dB below the peak.
	peak = np.max(np.abs(x))
	loud = np.nonzero(np.abs(x) > peak * 10 ** (-70 / 20))[0]
	x = x[: loud[-1] + 1]
	fade_in = count(0.0015)
	fade_out = min(count(0.03), len(x) // 4)
	x[:fade_in] *= np.linspace(0, 1, fade_in)
	x[-fade_out:] *= np.linspace(1, 0, fade_out) ** 2
	x -= np.mean(x) * np.hanning(len(x)) / np.mean(np.hanning(len(x)))
	return x / np.max(np.abs(x)) * PEAK


def measure(name: str, path: Path) -> str:
	with wave.open(str(path)) as file:
		rate, data = file.getframerate(), np.frombuffer(file.readframes(file.getnframes()), np.int16)
	x = data.astype(float) / 32768.0
	peak = np.max(np.abs(x))
	rms = np.sqrt(np.mean(x ** 2))
	clipped = int(np.sum(np.abs(data) >= 32767))
	spec = np.abs(np.fft.rfft(x * np.hanning(len(x))))
	f = np.fft.rfftfreq(len(x), 1 / rate)
	centroid = np.sum(f * spec) / np.sum(spec)
	energy = np.cumsum(spec ** 2)
	low = f[np.searchsorted(energy, energy[-1] * 0.1)]
	high = f[np.searchsorted(energy, energy[-1] * 0.9)]
	edge = "seam %.4f vs typical %.4f" % (abs(x[0] - x[-1]), np.median(np.abs(np.diff(x)))) if name in LOOPS else "ends %.0e/%.0e" % (abs(x[0]), abs(x[-1]))
	return "%-16s %5.2fs peak %5.1f dB rms %5.1f dB dc %+.0e clip %d centroid %5.0f Hz energy 10-90%% %4.0f-%5.0f Hz %s" % (
		name, len(x) / rate, 20 * np.log10(peak), 20 * np.log10(rms), np.mean(x), clipped, centroid, low, high, edge)


def main() -> None:
	args = [a for a in sys.argv[1:] if not a.startswith("--")]
	check = "--check" in sys.argv
	OUT.mkdir(parents=True, exist_ok=True)
	for make in SOUNDS:
		name = make.__name__
		if args and name not in args:
			continue
		x = finish(name, make(rng_for(name)))
		path = OUT / (name + ".wav")
		with wave.open(str(path), "wb") as file:
			file.setnchannels(1)
			file.setsampwidth(2)
			file.setframerate(SR)
			file.writeframes(np.round(x * 32767).astype("<i2").tobytes())
		print(measure(name, path) if check else "%s %.2fs" % (path.name, len(x) / SR))


if __name__ == "__main__":
	main()
