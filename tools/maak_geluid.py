#!/usr/bin/env python3
"""Makes every sound of modules/effecten from nothing but numbers.

    python3 tools/maak_geluid.py            write modules/effecten/geluid/*.wav
    python3 tools/maak_geluid.py --check    also print a measurement of each file
    python3 tools/maak_geluid.py klik duit  only these

This script is the source of the sounds; the .wav files are made from it and
are never edited by hand. Every sound is deterministic: each one seeds its own
random generator from its name, so running the script again gives the same
bytes.

The palette follows the design: wood, bells (a carillon), wind and a little
reed organ, never arcade bleeps. Files are 16-bit mono at 44.1 kHz, peak at
-1 dBFS, high-passed against DC, faded in and out so they never click. How
loud each plays in the game is set in the effect table, not here.
"""

from __future__ import annotations

import sys
import zlib
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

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


def butter(kind: str, freq, order: int = 2):
	return signal.butter(order, freq, btype=kind, fs=SR, output="sos")


def lowpass(x: np.ndarray, freq: float, order: int = 2) -> np.ndarray:
	return signal.sosfilt(butter("lowpass", freq, order), x)


def highpass(x: np.ndarray, freq: float, order: int = 2) -> np.ndarray:
	return signal.sosfilt(butter("highpass", freq, order), x)


def bandpass(x: np.ndarray, low: float, high: float, order: int = 2) -> np.ndarray:
	return signal.sosfilt(butter("bandpass", [low, high], order), x)


def noise(rng: np.random.Generator, seconds: float) -> np.ndarray:
	return rng.standard_normal(count(seconds))


def swept_noise(rng: np.random.Generator, seconds: float, centre, width_octaves: float = 1.0) -> np.ndarray:
	"""Noise through a band whose centre moves: centre(t) gives Hz for an
	array of times. Shaped frame by frame in the frequency domain."""
	x = noise(rng, seconds)
	nper = 1024
	f, t, spec = signal.stft(x, fs=SR, nperseg=nper)
	centres = np.maximum(np.asarray(centre(t), dtype=float), 20.0)
	logf = np.log2(np.maximum(f, 1.0))[:, None]
	gain = np.exp(-0.5 * ((logf - np.log2(centres)[None, :]) / (width_octaves / 2.0)) ** 2)
	_, y = signal.istft(spec * gain, fs=SR, nperseg=nper)
	return y[: len(x)]


def room(x: np.ndarray, rng: np.random.Generator, seconds: float = 0.35, mix: float = 0.18, tone: float = 4000.0) -> np.ndarray:
	"""A small wooden room: convolution with decaying, darkened noise."""
	n = count(seconds)
	ir = rng.standard_normal(n) * np.exp(-np.arange(n) / SR / (seconds / 5.0))
	ir = lowpass(ir, tone)
	ir[: count(0.004)] = 0.0
	ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
	wet = signal.fftconvolve(np.concatenate([x, np.zeros(n)]), ir)[: len(x) + n]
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


def organ(freq: float, seconds: float, rng: np.random.Generator, release: float = 0.08) -> np.ndarray:
	"""A reedy street-organ pipe, slightly out of tune with itself."""
	t = times(seconds + release)
	vib = 1.0 + 0.003 * np.sin(2 * np.pi * 5.5 * t)
	phase = 2 * np.pi * np.cumsum(freq * vib) / SR
	out = np.zeros_like(t)
	for h, loud in enumerate([1.0, 0.45, 0.6, 0.22, 0.32, 0.1, 0.15, 0.06], start=1):
		out += loud * (np.sin(h * phase) + 0.5 * np.sin(h * phase * 1.004 + 1.0))
	env = np.ones_like(t)
	a = count(0.03)
	env[:a] = np.linspace(0, 1, a)
	r = count(release)
	env[-r:] *= np.linspace(1, 0, r) ** 2
	out = lowpass(out * env, 3200)
	breath = bandpass(noise(rng, len(t) / SR), 1000, 4000) * env * 0.04
	return out + breath


def phrase(rng: np.random.Generator, notes, step: float, ring: float = 2.2, root: float = 392.0, accents=None) -> np.ndarray:
	"""A carillon phrase: notes in semitones from the root; None is a rest.
	A note given as a tuple is a chord."""
	out = silence(0.01)
	for i, n in enumerate(notes):
		if n is None:
			continue
		chord = n if isinstance(n, tuple) else (n,)
		gain = 1.0 if accents is None else accents[i]
		for c in chord:
			out = place(out, bell(note(c, root), ring, rng), i * step, gain / len(chord) ** 0.5)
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
	saw = signal.sawtooth(2 * np.pi * (85 + 10 * np.sin(2 * np.pi * 3 * t)) * t)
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


def kaas_weg(rng):
	# A cheese stolen: two sour notes from the street organ, falling a semitone.
	x = organ(note(2), 0.18, rng)
	x = place(x, organ(note(1) * 0.993, 0.42, rng, release=0.15), 0.22)
	return room(x, rng, 0.4, 0.2)


GOLF_PHRASES = [
	[0, 4, 7, 12],
	[7, 4, 0, 4, 7],
	[0, 2, 4, 7, None, 4],
	[12, 7, 9, 4, 7],
	[0, 7, 5, 4, 2, 0],
	[0, 4, 7, 12, 7, (12, 16)],
]


def golf(i):
	def make(rng):
		return phrase(rng, GOLF_PHRASES[i], 0.27, ring=2.0)
	make.__name__ = "golf_%d" % (i + 1)
	return make


def golf_klaar(rng):
	# A wave beaten: a bright run up and a ringing chord.
	return phrase(rng, [0, 4, 7, 12, 16, None, (12, 16, 19)], 0.09, ring=1.8, root=523.25)


def niveau(rng):
	# A level gained: three rising bells and a sparkle above them.
	x = phrase(rng, [7, 12, 16], 0.11, ring=1.6)
	t = times(0.8)
	sparkle = sum(np.sin(2 * np.pi * f * t) * np.exp(-t / 0.15) for f in [2093, 2637, 3136])
	return place(x, 0.06 * sparkle * envelope(len(t), 0.01, 1e9), 0.3)


def ontgrendeld(rng):
	# A tower unlocked for the team: a deep bell under a rising fifth.
	x = bell(note(-12), 2.8, rng)
	x = place(x, 0.7 * phrase(rng, [0, 7, (12, 16)], 0.16, ring=2.0), 0.12)
	return x


def gewonnen(rng):
	# Won: the carillon plays out over a held organ chord.
	x = phrase(rng, [0, 4, 7, 12, None, 7, 12, (16, 19, 24)], 0.2, ring=2.4)
	pad = sum(organ(note(n - 12), 1.8, rng, release=0.6) for n in [0, 4, 7])
	return place(x, 0.12 * pad, 0.8)


def verloren(rng):
	# Lost: a slow fall in minor and one low bell. Deadpan, not tragic.
	x = phrase(rng, [7, 3, 0, None, -5], 0.42, ring=2.4)
	x = place(x, 1.1 * bell(note(-17), 3.0, rng, bright=0.5), 1.68)
	pad = sum(organ(note(n - 12), 1.6, rng, release=0.5) for n in [0, 3, 7])
	return place(x, 0.08 * pad, 0.0)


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
	twice = signal.sosfilt(butter("highpass", 40), np.concatenate([x, x]))
	return twice[n:]


SOUNDS = [
	slag_zacht, slag_hard, bal_raak, geest_weg, bullebak_weg, pijl, windvlaag,
	ijspegel_schot, ijs_raak, toren_bouw, toren_klaar, toren_verkocht, duit,
	kaas_weg, *[golf(i) for i in range(len(GOLF_PHRASES))], golf_klaar, niveau,
	ontgrendeld, gewonnen, verloren, knal, inslag, tokkel_grijp, tokkel_los, springplank, klik, open_, dicht, fout, sfeer,
]
LOOPS = {"sfeer"}


# --- finishing and checking --------------------------------------------------


def finish(name: str, x: np.ndarray) -> np.ndarray:
	x = np.asarray(x, dtype=float)
	if name in LOOPS:
		x = x - np.mean(x)
		return x / np.max(np.abs(x)) * PEAK
	x = signal.sosfiltfilt(butter("highpass", 30), x)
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
	rate, data = wavfile.read(path)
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
		wavfile.write(path, SR, np.round(x * 32767).astype(np.int16))
		print(measure(name, path) if check else "%s %.2fs" % (path.name, len(x) / SR))


if __name__ == "__main__":
	main()
