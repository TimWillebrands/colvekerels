#!/usr/bin/env python3
"""Makes the instrument samples of the adaptive music: modules/muziek/klanken/monsters.

    python3 tools/maak_klanken.py                   make everything
    python3 tools/maak_klanken.py --check           make, unpack and measure every sample, exit 1 on a failure
    python3 tools/maak_klanken.py --pers            make no .wav, press those in build/klanken again
    python3 tools/maak_klanken.py --pers --zoek     and look again how finely each has to be pressed
    python3 tools/maak_klanken.py strijkers stamp   only these instruments
    python3 tools/maak_klanken.py synthese          only the ones that need no soundfont
    python3 tools/maak_klanken.py --proef           break the samples on purpose, in a temporary
                                                    folder, and see that the checks catch it
    --soundfont PATH    default $SOUNDFONT, else /usr/share/soundfonts/FluidR3_GM.sf2

This script is the source of the samples. It works in two steps. The masters are
.wav files in build/klanken, outside the game. Then tools/pers.py presses those of
one instrument into one bank, monsters/ID.klk, which the game unpacks itself
(slarp/pers/). Without the soundfont the masters cannot be made again, but they
can be fetched and pressed: git archive 8efbaad modules/muziek/klanken/monsters
has them all.

The table INSTRUMENTEN is what a person edits. Most
of the instruments are notes of FluidR3_GM played by the `fluidsynth` program,
cut and looped here; the rest is synthesised from nothing but numbers, each
seeded from its name, so running the script again gives the same bytes. Three
things can happen to a note of the soundfont on its way: a lute gets two
strings for one (`course`), a lead guitar its vibrato, and the heavy guitars
are whole chords played through an amplifier that is written out below
(`amp`), because a chord only growls when its notes distort together.

Two kinds of sample, because the engine plays them in two ways:

lus     The engine loops the whole sample, from its end straight to its
        beginning. Only steady tone, no attack, every one at -20 dBFS RMS.
slag    Played once from the first sample: the attack and the decay of the
        instrument itself, peak at -3 dBFS.
"""

from __future__ import annotations

import os

# One thread per process: the work is spread over processes instead.
for _name in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"):
	os.environ.setdefault(_name, "1")

import argparse
import json
import shutil
import struct
import subprocess
import sys
import tempfile
import warnings
import zlib
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from scipy import fft, signal
from scipy.io import wavfile

import pers

OUT = Path(__file__).resolve().parent.parent / "modules" / "muziek" / "klanken" / "monsters"
MASTERS = OUT.parents[3] / "build" / "klanken"
SOUNDFONT = "/usr/share/soundfonts/FluidR3_GM.sf2"
SR = 44100
LUS_RMS_DB = -20.0
SLAG_PEAK_DB = -3.0
BAR = 4 * 60.0 / 105.0


@dataclass(frozen=True)
class Versterker:
	"""A setting of the guitar amplifier, and what is played into it."""
	chord: tuple[int, ...]  # semitones over the note that sound with it: (0, 7, 12) is a power chord
	drive: float  # how hard the valves are driven
	scoop: float  # dB taken out of the middle afterwards
	take: int = 0  # the soundfont plays this many semitones lower and is tuned up:
	# a second take of the same notes, for the other ear


@dataclass(frozen=True)
class Instrument:
	id: str
	source: int | str  # a GM program number (0-based), or "synthese": the function klank_<id>;
	# with `keys`, the number of the drum kit
	kind: str  # "lus" or "slag"
	roots: tuple[int, ...]  # MIDI notes
	hz: int
	seconds: tuple[float, float]  # lus: shortest and longest loop; slag: (0, longest)
	pitch: str | None = "kam"  # how to measure the tuning: "kam" (the first six harmonics),
	# "deeltoon" (the partial at the note itself, for bars and drums), None (unpitched)
	channel: int = 0  # which side of the stereo recording; mixing the sides cancels tone
	settled: float = 0.03  # slag: seconds after its start from which the pitch is measured;
	# a drum falls to its note first
	name: str = ""  # the General MIDI name
	keys: tuple[int, ...] = ()  # a drum kit: the General MIDI drum key struck for each root
	course: float = 0.0  # cents between the two strings of a course, as a lute has; 0 is one string
	vibrato: float = 0.0  # cents either way, from a third of a second into the note
	tone: tuple[tuple[float, float], ...] = ()  # (Hz, dB): bands lifted or cut after playing
	amp: Versterker | None = None  # played through the guitar amplifier
	period: int = 0  # semitones from a root to the note its wave repeats at: a fifth
	# over the root makes that an octave lower, and there the tuning is measured
	cents: float = 8.0  # how far from its note --check lets it measure


# The upper bounds of hoorn and orgel are long because some of their recordings
# only come back to the same wave after 3.5 and 2.4 seconds.
INSTRUMENTEN = [
	Instrument("strijkers", 48, "lus", (36, 43, 50, 57, 64, 71, 78), 32000, (1.7, 2.7), channel=1, name="String Ensemble 1"),
	Instrument("tremolo", 44, "lus", (43, 50, 57, 64, 71), 32000, (1.4, 2.7), channel=1, name="Tremolo Strings"),
	Instrument("cello", 42, "lus", (36, 43, 50, 57), 32000, (1.2, 2.1), name="Cello"),
	Instrument("viool", 40, "lus", (55, 62, 69, 76, 83), 32000, (1.2, 2.1), name="Violin"),
	Instrument("contrabas", 43, "lus", (28, 35, 42), 22050, (1.2, 2.1), name="Contrabass"),
	Instrument("fluit", 73, "lus", (60, 67, 74, 81, 88), 32000, (1.2, 2.1), name="Flute"),
	Instrument("hobo", 68, "lus", (58, 65, 72, 79), 32000, (1.2, 2.1), name="Oboe"),
	Instrument("fagot", 70, "lus", (34, 41, 48, 55), 22050, (1.2, 2.1), name="Bassoon"),
	Instrument("hoorn", 60, "lus", (41, 48, 55, 62), 22050, (1.4, 3.6), name="French Horn"),
	Instrument("koor", 53, "lus", (48, 55, 62, 69, 76), 32000, (1.7, 3.0), name="Voice Oohs"),
	Instrument("orgel", 19, "lus", (36, 48, 60, 72, 84), 32000, (1.2, 2.5), name="Church Organ"),
	Instrument("klokkenspel", 9, "slag", (72, 79, 86, 93, 100), 44100, (0, 1.5), "deeltoon", name="Glockenspiel"),
	Instrument("speeldoos", 10, "slag", (60, 67, 74, 81, 88), 32000, (0, 2.0), "deeltoon", name="Music Box"),
	Instrument("klavecimbel", 6, "slag", (36, 43, 50, 57, 64, 71, 78), 32000, (0, 2.0), name="Harpsichord"),
	Instrument("harp", 46, "slag", (36, 43, 50, 57, 64, 71, 78, 85), 32000, (0, 2.5), name="Orchestral Harp"),
	Instrument("pizzicato", 45, "slag", (36, 43, 50, 57, 64, 71), 32000, (0, 0.8), name="Pizzicato Strings"),
	Instrument("buisklokken", 14, "slag", (55, 60, 65, 70, 75), 32000, (0, 3.5), name="Tubular Bells"),
	Instrument("pauken", 47, "slag", (36, 41, 46), 22050, (0, 2.5), "deeltoon", channel=1, name="Timpani"),
	# The lutes: a nylon guitar with two strings to a course and less body, and
	# a steel one for the cittern.
	Instrument("luit", 24, "slag", (38, 44, 50, 56, 62, 68, 74, 80), 32000, (0, 2.2), course=5.0,
		tone=((180.0, -4.0), (3000.0, 4.0)), name="Nylon String Guitar"),
	Instrument("cister", 25, "slag", (48, 54, 60, 66, 72, 78), 32000, (0, 1.8), course=8.0,
		tone=((200.0, -5.0), (4200.0, 3.0)), name="Steel String Guitar"),
	Instrument("blokfluit", 74, "lus", (60, 67, 74, 81, 88), 32000, (1.2, 2.1), name="Recorder"),
	# The band. The heavy guitars are power chords (root, fifth, octave) of a
	# clean guitar through the amplifier, in two takes for left and right.
	Instrument("scheurgitaar_links", 27, "slag", (38, 42, 46, 50, 54, 58), 22050, (0, 2.4), period=-12,
		amp=Versterker((0, 7, 12), 14.0, 5.0), name="Clean Guitar"),
	Instrument("scheurgitaar_rechts", 27, "slag", (38, 42, 46, 50, 54, 58), 22050, (0, 2.4), period=-12,
		amp=Versterker((0, 7, 12), 17.0, 4.0, take=1), name="Clean Guitar"),
	Instrument("hakgitaar_links", 28, "slag", (38, 42, 46, 50), 22050, (0, 0.5), period=-12,
		amp=Versterker((0, 7), 18.0, 6.0), name="Palm Muted Guitar"),
	Instrument("hakgitaar_rechts", 28, "slag", (38, 42, 46, 50), 22050, (0, 0.5), period=-12,
		amp=Versterker((0, 7), 21.0, 5.0, take=1), name="Palm Muted Guitar"),
	Instrument("sologitaar", 30, "slag", (50, 55, 60, 65, 70, 75, 80, 85), 22050, (0, 2.0), vibrato=14.0,
		name="Distortion Guitar"),
	Instrument("basgitaar", 34, "slag", (26, 31, 36, 41, 46), 22050, (0, 1.6), name="Picked Bass"),
	# Its drums: the toms each at the note they ring at, so a fill is in tune.
	Instrument("snaartrom", 16, "slag", (60,), 32000, (0, 0.6), None, keys=(38,), name="Power kit, Acoustic Snare"),
	Instrument("tom", 16, "slag", (37, 39, 43, 46, 48, 51), 32000, (0, 1.0), "deeltoon", settled=0.12,
		keys=(41, 43, 45, 47, 48, 50), name="Power kit, the six toms"),
	Instrument("hihat", 0, "slag", (60,), 32000, (0, 0.3), None, keys=(42,), name="Standard kit, Closed Hi-Hat"),
	Instrument("hihat_open", 0, "slag", (60,), 32000, (0, 0.9), None, keys=(46,), name="Standard kit, Open Hi-Hat"),
	Instrument("bekken", 0, "slag", (60,), 32000, (0, 2.4), None, keys=(49,), name="Standard kit, Crash Cymbal 1"),
	Instrument("china", 0, "slag", (60,), 32000, (0, 1.5), None, keys=(52,), name="Standard kit, Chinese Cymbal"),
	Instrument("ride", 0, "slag", (60,), 32000, (0, 1.4), None, keys=(51,), name="Standard kit, Ride Cymbal 1"),
	Instrument("tamboerijn", 0, "slag", (60,), 32000, (0, 0.35), None, keys=(54,), name="Standard kit, Tambourine"),
	# The drums with a pitch are made at an E and say so: the music moves each
	# hit to the key of its act (follow_key on the part), which only works when
	# the root named here is the note that sounds.
	Instrument("stamp", "synthese", "slag", (28,), SR, (0, 0.45), "deeltoon", settled=0.18),
	Instrument("stamp_hard", "synthese", "slag", (28,), SR, (0, 0.5), "deeltoon", settled=0.18),
	Instrument("klap", "synthese", "slag", (52,), SR, (0, 0.35), "deeltoon", settled=0.07),
	Instrument("tik", "synthese", "slag", (60,), SR, (0, 0.06), None),
	Instrument("sis", "synthese", "slag", (60,), SR, (0, 0.4), None),
	Instrument("ketel", "synthese", "slag", (52,), SR, (0, 1.1), "deeltoon"),
	Instrument("zuiger", "synthese", "slag", (40,), SR, (0, 0.3), "deeltoon", settled=0.07),
	Instrument("dreun", "synthese", "slag", (28,), SR, (0, 2.5), "deeltoon", settled=0.7),
	# A bass drum for fast feet. Four of it, three semitones apart: it follows
	# the key of the music, and a drum moved further than that changes its beater.
	# It ends on its note by construction, but rings there for a few periods
	# only, and so short a tone cannot be measured (or heard) to 8 cents.
	Instrument("bastrom", "synthese", "slag", (32, 35, 38, 41), SR, (0, 0.2), "deeltoon", settled=0.05, cents=15.0),
	Instrument("ruis_op", "synthese", "slag", (60,), SR, (0, 2 * BAR), None),
	Instrument("ruis_neer", "synthese", "slag", (60,), SR, (0, BAR), None),
	Instrument("zaagstapel", "synthese", "lus", (36, 48, 60), 32000, (2.0, 2.0)),
]
BY_ID = {i.id: i for i in INSTRUMENTEN}

# The riser ends in a hard stop, so it only gets enough fade not to click.
FADE_OUT = {"ruis_op": 0.003}

# What --check accepts.
MAX_SEAM = 1.5
MAX_SILENCE_MS = 2.0
ONSET_DB = -46.0  # relative to the peak: below this counts as silence
MAX_MEGABYTES = 1.0
MAX_RATE_OFF = 0.02  # a loop may be pressed a little longer or shorter, at a rate that makes up for it

# Pressed as noise: only how loud each band is, moment by moment. For what is made
# of nothing but noise, where another throw of the dice is the same sound.
NOISES = {"ruis_op", "ruis_neer"}

# How fine a sample is pressed: no worse than Ogg Vorbis at quality 2 would make it by
# the measures of tools/pers.py, but never coarser than MUST and never finer than MAY
# because of Vorbis alone.
MUST = {"nmr": -20.0, "worst": -13.0, "nmr_short": -13.0, "worst_short": -5.0, "off": 0.6, "off_99": 3.0}
MAY = {"nmr": -99.0, "worst": -14.0, "nmr_short": -99.0, "worst_short": -6.0, "off": 0.4, "off_99": 2.0}


def db(value: float) -> float:
	return 20.0 * np.log10(max(float(value), 1e-9))


def rms(x: np.ndarray) -> float:
	return float(np.sqrt(np.mean(np.square(x))))


def pitch_of(midi: int) -> float:
	return 440.0 * 2.0 ** ((midi - 69) / 12.0)


# --- playing the soundfont ---------------------------------------------------


def midi_file(program: int, midi: int, hold: float, drums: bool = False) -> bytes:
	"""One note at velocity 100, no reverb and no chorus, 480 ticks to 0.5 s. With
	`drums` on the percussion channel, where the program is the kit and the note
	a drum."""
	channel = 9 if drums else 0

	def length(ticks: int) -> bytes:
		out = [ticks & 127]
		while ticks := ticks >> 7:
			out.insert(0, (ticks & 127) | 128)
		return bytes(out)

	track = b"\x00\xff\x51\x03\x07\xa1\x20" + b"\x00" + bytes([0xC0 | channel, program])
	track += b"\x00" + bytes([0xB0 | channel, 0x5B, 0]) + b"\x00" + bytes([0xB0 | channel, 0x5D, 0])
	track += b"\x00" + bytes([0x90 | channel, midi, 100])
	track += length(int(hold * 960)) + bytes([0x80 | channel, midi, 0]) + length(480) + b"\xff\x2f\x00"
	return b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480) + b"MTrk" + struct.pack(">I", len(track)) + track


def play(instrument: Instrument, midi: int, hold: float, soundfont: str) -> np.ndarray:
	"""The note as fluidsynth plays it, one side, 44100 Hz float. For a drum kit
	`midi` is the root, and the drum of that root is struck."""
	key = instrument.keys[instrument.roots.index(midi)] if instrument.keys else midi
	with tempfile.TemporaryDirectory(prefix="klanken-") as folder:
		song, wav = Path(folder, "noot.mid"), Path(folder, "noot.wav")
		song.write_bytes(midi_file(int(instrument.source), key, hold, bool(instrument.keys)))
		run = subprocess.run(
			["fluidsynth", "-ni", "-q", "-g", "1.0", "-R", "0", "-C", "0", "-r", str(SR), "-O", "float", "-F", str(wav), soundfont, str(song)],
			capture_output=True, text=True)
		if run.returncode != 0 or not wav.exists():
			raise RuntimeError("fluidsynth could not play %s %d: %s" % (instrument.id, midi, run.stderr.strip()[-400:]))
		with warnings.catch_warnings():
			warnings.simplefilter("ignore", wavfile.WavFileWarning)
			_, data = wavfile.read(wav)
	# A kit has every drum somewhere else between the ears: the louder side.
	side = int(np.argmax(np.max(np.abs(data), axis=0))) if instrument.keys else instrument.channel
	x = data[:, side].astype(float)
	if np.max(np.abs(x)) < 1e-3:
		raise RuntimeError("%s (program %s) is silent at note %d: move that root" % (instrument.id, instrument.source, midi))
	return x


def read_at(x: np.ndarray, at: np.ndarray, hz: int) -> np.ndarray:
	"""The wave x (44100 Hz) at fractional sample positions, band-limited for a
	file of hz: a windowed sinc, so moving and retuning costs no treble."""
	half, phases = 64, 1024
	cutoff = 0.92 * min(1.0, hz / SR)
	# The sinc for 1024 places between two samples; in between those, a line.
	steps = np.arange(-half + 1, half + 1)
	away = steps[None, :] - np.arange(phases + 1)[:, None] / phases
	table = cutoff * np.sinc(cutoff * away) * np.i0(9.0 * np.sqrt(np.maximum(1.0 - (away / half) ** 2, 0.0))) / np.i0(9.0)
	padded = np.concatenate([np.zeros(half), x, np.zeros(half + 2)])
	out = np.empty(len(at))
	for start in range(0, len(at), 8192):
		part = at[start: start + 8192]
		whole = np.floor(part).astype(int)
		phase = (part - whole) * phases
		row = np.minimum(phase.astype(int), phases - 1)
		between = (phase - row)[:, None]
		index = np.clip(whole[:, None] + steps[None, :] + half, 0, len(padded) - 1)
		out[start: start + 8192] = np.sum(padded[index] * (table[row] * (1.0 - between) + table[row + 1] * between), axis=1)
	return out


# --- tuning ------------------------------------------------------------------


def periodicity(x: np.ndarray, hz: int, lags: np.ndarray, highest: float) -> np.ndarray:
	"""Autocorrelation (1 = repeats exactly) at any lags in seconds, also between
	samples: it is the power spectrum summed against a cosine comb. Only of what
	lies below `highest` Hz."""
	size = fft.next_fast_len(len(x), real=True)
	power = np.abs(np.fft.rfft(x, size)) ** 2
	freq = np.fft.rfftfreq(size, 1.0 / hz)
	keep = (freq > 20.0) & (freq < highest) & (power > np.max(power) * 1e-8)
	power, freq = power[keep] / np.sum(power[keep]), freq[keep]
	return np.array([np.dot(power, np.cos(2 * np.pi * freq * lag)) for lag in np.atleast_1d(lags)])


def tuning(x: np.ndarray, hz: int, midi: int, method: str) -> tuple[float, float, float]:
	"""Cents away from the note; how well the wave repeats at the note's period
	and at half of it (1 there too means the note is really an octave higher)."""
	period = 1.0 / pitch_of(midi)
	# The ear takes the pitch from the first six harmonics or so. Those above
	# are sharp on a stiff string and would pull the whole measurement with them.
	highest = 6.5 / period
	own, half = periodicity(x, hz, np.array([period, period / 2]), highest)
	if method == "deeltoon":
		size = 1 << 20
		spectrum = np.abs(np.fft.rfft(x, size))
		low, high = (int(pitch_of(midi) * 2 ** (c / 1200) * size / hz) for c in (-90, 90))
		found = low + int(np.argmax(spectrum[low: high + 1])) + parabola(spectrum[low - 1: high + 2])
		return 1200 * np.log2(found * hz / size / pitch_of(midi)), own, half
	cents = np.arange(-100.0, 101.0, 2.0)
	middle = cents[np.argmax(periodicity(x, hz, period * 2 ** (-cents / 1200), highest))]
	cents = np.arange(middle - 3.0, middle + 3.05, 0.1)
	values = periodicity(x, hz, period * 2 ** (-cents / 1200), highest)
	return float(cents[np.argmax(values)]), float(np.max(values)), half


def parabola(around: np.ndarray) -> float:
	"""How far the true top lies from the highest value, in steps. The first and
	last value are only neighbours."""
	i = 1 + int(np.argmax(around[1:-1]))
	a, b, c = around[i - 1: i + 2]
	return 0.0 if a - 2 * b + c == 0 else float(np.clip(0.5 * (a - c) / (a - 2 * b + c), -0.5, 0.5))


def tuned_part(x: np.ndarray, hz: int, kind: str, settled: float = 0.03) -> np.ndarray:
	"""The part of a file to listen to for its tuning, faded at its ends: a lus
	three times round; the first second of a slag from just after its attack
	(from `settled` seconds, for a drum that falls to its note), where the loud
	beginning counts for more than the tail, as it does by ear."""
	if kind == "lus":
		return np.tile(x, 3) * np.hanning(3 * len(x))
	x = x[int(settled * hz): int(max(1.0, settled + 1.0) * hz)]
	rising = int(0.005 * hz)
	window = np.cos(np.linspace(0.0, np.pi / 2, len(x))) ** 2
	window[:rising] *= np.sin(np.linspace(0.0, np.pi / 2, rising)) ** 2
	return x * window


# --- loops -------------------------------------------------------------------


def matches(x: np.ndarray, hz: float, at: int, shortest: int, longest: int, window: int) -> np.ndarray:
	"""How well the wave at `at` comes back after each lag (1 = exactly)."""
	head = x[at: at + window]
	rest = x[at + shortest: at + longest + window]
	product = signal.fftconvolve(rest, head[::-1], "valid")
	energy = np.concatenate([[0.0], np.cumsum(rest ** 2)])
	energy = energy[window:] - energy[:-window]
	return product / np.sqrt(np.maximum(energy * np.dot(head, head), 1e-18))


def find_loop(x: np.ndarray, seconds: tuple[float, float], fade: float) -> tuple[int, float, float]:
	"""Where in a held note to cut: start, length (44100 Hz samples, fractional)
	and how alike the two ends are.

	After its attack a soundfont note repeats a recorded loop, under a vibrato or
	tremolo of its own. The lag at which a third of a second comes back the same
	is therefore a whole number of periods of all of them at once. Looks at a
	quarter of the rate first, then exactly. Skips the first three seconds.
	"""
	slow = signal.resample_poly(x, 1, 4)
	rate = SR / 4
	window = int(fade * rate)
	shortest, longest = int(seconds[0] * rate), int(seconds[1] * rate)
	found = []
	for at in range(int(3.0 * rate), len(slow) - longest - window - int(1.2 * rate), int(0.23 * rate)):
		value = matches(slow, rate, at, shortest, longest, window)
		tops, _ = signal.find_peaks(value)
		# The top between samples, so a short period is not judged by its luck.
		a, b, c = value[tops - 1], value[tops], value[tops + 1]
		height = b - 0.125 * (a - c) ** 2 / np.minimum(a - 2 * b + c, -1e-12)
		score = np.minimum(height, 0.997) - 0.002 * (tops + shortest) / rate
		best = int(np.argmax(score))
		found.append((score[best], at, tops[best] + shortest))
	found.sort(key=lambda f: (-f[0], f[1]))
	exact = []
	for _, at, lag in found[:6]:
		value = matches(x, SR, at * 4, lag * 4 - 8, lag * 4 + 8, int(fade * SR))
		top = int(np.argmax(value))
		between = parabola(value[top - 1: top + 2]) if 0 < top < len(value) - 1 else 0.0
		exact.append((round(float(value[top]), 4), -at * 4, lag * 4 - 8 + top + between))
	alike, start, length = max(exact)
	return -start, length, alike


def rising_zero(x: np.ndarray, near: float) -> float:
	"""The first place at or after `near` where the wave crosses zero upwards."""
	i = int(np.ceil(near))
	while not (x[i] < 0.0 <= x[i + 1]):
		i += 1
	return i + x[i] / (x[i] - x[i + 1])


def cut_loop(x: np.ndarray, start: float, length: float, alike: float, hz: int, cents: float, fade: float) -> np.ndarray:
	"""Cuts the loop, retuned by -cents. The end runs on into its own future,
	which fades out under the beginning. The gains keep the power equal for two
	waves that are `alike`: cosine and sine for strangers, less for twins."""
	count = int(round(length * hz / SR * 2 ** (cents / 1200)))
	step = length / count
	mixed = min(int(fade * hz), count // 3)
	wave = read_at(x, start + np.arange(count + mixed) * step, hz)
	angle = np.linspace(0.0, np.pi / 2, mixed, endpoint=False)
	new, old = np.sin(angle), np.cos(angle)
	loop = wave[:count].copy()
	loop[:mixed] = (new * wave[:mixed] + old * wave[count:]) / np.sqrt(1.0 + 2.0 * max(alike, 0.0) * new * old)
	return loop


def level_out(x: np.ndarray, hz: int, seconds: float = 0.1) -> np.ndarray:
	"""Takes the slow swell out of a loop, so holding it does not pump. Measures
	round the loop, and slower than any vibrato or tremolo. Twice, because a
	smoothed measurement sees only part of a quick swell."""
	freq = np.fft.rfftfreq(len(x), 1.0 / hz)
	for _ in range(2):
		smooth = np.fft.irfft(np.fft.rfft(x ** 2) * np.exp(-2.0 * (np.pi * freq * seconds) ** 2), len(x))
		x = x * np.clip(np.sqrt(np.mean(x ** 2) / np.maximum(smooth, 1e-12)), 0.5, 2.0)
	return x


def held_note(instrument: Instrument, midi: int, soundfont: str) -> np.ndarray:
	fade = 0.3
	x = play(instrument, midi, 20.0, soundfont)
	x = signal.sosfiltfilt(signal.butter(2, 15, "highpass", fs=SR, output="sos"), x)
	start, length, alike = find_loop(x, instrument.seconds, fade)
	start = rising_zero(x, start + length) - length
	loop = cut_loop(x, start, length, alike, instrument.hz, 0.0, fade)
	cents = tuning(tuned_part(loop, instrument.hz, "lus"), instrument.hz, midi, "kam")[0]
	loop = cut_loop(x, start, length, alike, instrument.hz, cents, fade)
	print("  %s %d: loop %.3f s from %.2f s, ends alike %.3f, retuned %+.1f cents" % (
		instrument.id, midi, length / SR, start / SR, alike, -cents))
	return level_out(loop, instrument.hz)


# --- one-shots ---------------------------------------------------------------


def onset(x: np.ndarray) -> int:
	return int(np.argmax(np.abs(x) > np.max(np.abs(x)) * 10 ** (ONSET_DB / 20)))


def struck_note(instrument: Instrument, midi: int, soundfont: str) -> np.ndarray:
	hz, longest = instrument.hz, instrument.seconds[1]
	x = play(instrument, midi, longest + 0.5, soundfont)
	x = signal.sosfilt(signal.butter(1, 15, "highpass", fs=SR, output="sos"), x)
	start = max(onset(x) - 0.001 * SR, 0.0)
	at = np.arange(int(longest * hz)) * SR / hz
	cents = 0.0
	if instrument.pitch:
		first = read_at(x, start + at, hz)
		cents = tuning(tuned_part(first, hz, "slag", instrument.settled), hz, midi, instrument.pitch)[0]
		print("  %s %d: retuned %+.1f cents" % (instrument.id, midi, -cents))
	speed = np.full(len(at), 2 ** (-cents / 1200))
	if instrument.vibrato:
		# A hand that starts to shake a note once it is held; a run stays straight.
		seconds = np.arange(len(at)) / hz
		depth = instrument.vibrato * np.clip((seconds - 0.33) / 0.25, 0.0, 1.0)
		speed *= 2 ** (depth * np.sin(2 * np.pi * 5.6 * (seconds - 0.33)) / 1200)
	at = (np.cumsum(speed) - speed[0]) * SR / hz
	if instrument.course:
		# The second string of the course: a little apart, a little later.
		apart = 2 ** (instrument.course / 2400)
		y = 0.5 * (read_at(x, start + at * apart, hz) + read_at(x, np.maximum(start - 0.006 * SR + at / apart, 0.0), hz))
	else:
		y = read_at(x, start + at, hz)
	for centre, gain in instrument.tone:
		y = peak(y, hz, centre, gain)
	if instrument.course:
		# One string alone is under the level a start is found at: begin where the two do.
		y = y[max(onset(y) - int(0.001 * hz), 0):]
	return damp(y, hz)


def amplified_note(instrument: Instrument, midi: int, soundfont: str) -> np.ndarray:
	"""The notes of the chord, each tuned and struck a moment after the one
	below it, together through the amplifier."""
	amp, hz, longest = instrument.amp, instrument.hz, instrument.seconds[1]
	at = np.arange(int(longest * SR), dtype=float)
	strings = []
	for step in amp.chord:
		played = midi + step - amp.take
		x = play(instrument, played, longest + 0.5, soundfont)
		x = signal.sosfilt(signal.butter(1, 15, "highpass", fs=SR, output="sos"), x)
		start = max(onset(x) - 0.001 * SR, 0.0)
		cents = tuning(tuned_part(read_at(x, start + at, SR), SR, "slag"), SR, played, "kam")[0]
		# To its own note, and from there up to the one it stands for.
		strings.append((x, start, 100 * amp.take - cents))

	def amplified(more: float) -> np.ndarray:
		chord = np.zeros(len(at))
		for string, (x, start, cents) in enumerate(strings):
			chord += unit(read_at(x, np.maximum(start - string * 0.003 * SR + at * 2 ** ((cents + more) / 1200), 0.0), SR))
		y = amplifier(signal.resample_poly(chord, OVER, 1), amp)
		return damp(signal.resample_poly(y, 1, FAST // hz), hz)

	# A string is sharp while it is loud, and the amplifier keeps its quiet end
	# as loud as its start: what comes out is flatter than what went in.
	y = amplified(0.0)
	flat = tuning(tuned_part(y, hz, "slag"), hz, midi + instrument.period, "kam")[0]
	print("  %s %d: strings retuned %s cents, and %+.1f after the amplifier" % (
		instrument.id, midi, ", ".join("%+.1f" % cents for _, _, cents in strings), -flat))
	return amplified(-flat)


def damp(x: np.ndarray, hz: int) -> np.ndarray:
	"""Ends a note sooner: cuts it where it has become inaudible, or lets a
	string that would still ring at the cut die over its last 40 percent."""
	block = int(0.02 * hz)
	level = np.array([db(rms(x[i: i + block])) for i in range(0, len(x) - block, block)])
	loud = np.nonzero(level > np.max(level) - 50.0)[0]
	x = x[: min((loud[-1] + 3) * block, len(x))].copy()
	left = level[min(loud[-1], len(level) - 1)] - np.max(level)
	if left > -45.0:
		tail = int(0.4 * len(x))
		x[-tail:] *= 10 ** ((-45.0 - left) / 20 * np.linspace(0.0, 1.0, tail) ** 1.5)
	return x


# --- synthesis: building blocks ----------------------------------------------
# Everything that distorts runs at four times the rate, so what the distortion
# adds above hearing is filtered out instead of folding back down.

OVER = 4
FAST = SR * OVER


def times(seconds: float) -> np.ndarray:
	return np.arange(int(round(seconds * FAST))) / FAST


def band(x: np.ndarray, low: float | None, high: float | None, order: int = 2) -> np.ndarray:
	kind = "highpass" if high is None else "lowpass" if low is None else "bandpass"
	edge = low if high is None else high if low is None else [low, high]
	return signal.sosfilt(signal.butter(order, edge, kind, fs=FAST, output="sos"), x)


def peak(x: np.ndarray, hz: int, centre: float, gain: float, q: float = 0.8) -> np.ndarray:
	"""`gain` dB more or less of the band round `centre` Hz, as on a mixing desk."""
	a = 10 ** (gain / 40)
	w = 2 * np.pi * centre / hz
	alpha = np.sin(w) / (2 * q)
	up = np.array([1 + alpha * a, -2 * np.cos(w), 1 - alpha * a])
	down = np.array([1 + alpha / a, -2 * np.cos(w), 1 - alpha / a])
	return signal.lfilter(up / down[0], down / down[0], x)


def amplifier(x: np.ndarray, amp: Versterker) -> np.ndarray:
	"""A guitar amplifier and its cabinet, for a wave at four times the rate. In
	front a pedal that keeps the lows out of the valves and pushes the middle;
	two valves, the first a little lopsided; the middle taken out again; and a
	cabinet, which has nothing above 5 kHz."""
	x = peak(band(unit(x), 150, None, 1), FAST, 850, 8.0, 0.7)
	x = np.tanh(amp.drive * x + 0.2) - np.tanh(0.2)
	x = np.tanh(0.6 * amp.drive * band(x, 70, 6500, 1))
	x = peak(peak(peak(x, FAST, 110, 3.0, 0.9), FAST, 600, -amp.scoop), FAST, 2800, 4.0, 1.0)
	return band(band(x, 85, None, 2), None, 5000, 4)


def noise(rng: np.random.Generator, t: np.ndarray) -> np.ndarray:
	"""White up to 22 kHz at about unit level."""
	return signal.resample_poly(rng.standard_normal(len(t) // OVER + 1), OVER, 1)[: len(t)]


def glide(t: np.ndarray, *drops: tuple[float, float], end: float) -> np.ndarray:
	"""A sine that falls to `end` Hz: each drop is (Hz above it, time constant)."""
	freq = end + sum(height * np.exp(-t / tau) for height, tau in drops)
	return np.sin(2 * np.pi * np.cumsum(freq) / FAST)


def rise(t: np.ndarray, seconds: float) -> np.ndarray:
	return np.clip(t / seconds, 0.0, 1.0)


def gate(t: np.ndarray, closes: float, seconds: float) -> np.ndarray:
	"""Open, then shut within `seconds` from `closes` on."""
	return 0.5 + 0.5 * np.cos(np.pi * np.clip((t - closes) / seconds, 0.0, 1.0))


def unit(x: np.ndarray) -> np.ndarray:
	return x / np.max(np.abs(x))


def swept(rng: np.random.Generator, seconds: float, centre, octaves) -> np.ndarray:
	"""Noise in a band that moves: centre(p) in Hz and octaves(p) wide, p from 0
	to 1. At the plain rate; nothing here distorts afterwards."""
	count = int(round(seconds * SR))
	size = 2048
	freq, at, spectrum = signal.stft(rng.standard_normal(count + size), fs=SR, nperseg=size, noverlap=size * 3 // 4)
	p = np.clip(at / seconds, 0.0, 1.0)
	distance = np.log2(np.maximum(freq, 1.0))[:, None] - np.log2(centre(p))[None, :]
	shape = np.exp(-0.5 * (distance / (octaves(p)[None, :] / 2)) ** 2)
	_, y = signal.istft(spectrum * shape / np.sqrt(np.sum(shape ** 2, axis=0)), fs=SR, nperseg=size, noverlap=size * 3 // 4)
	return unit(y[:count])


def metal(t: np.ndarray, base: float) -> np.ndarray:
	"""Six square waves that share no harmonics, multiplied in pairs: a cymbal
	from a machine."""
	waves = [np.sign(np.sin(2 * np.pi * base * r * t + r)) for r in (1.0, 1.483, 1.801, 2.546, 2.631, 3.897)]
	return waves[0] * waves[3] + waves[1] * waves[4] + waves[2] * waves[5]


# --- synthesis: the instruments ----------------------------------------------
# Each returns (samples, their rate) for a rng and a MIDI note.


def kick(rng: np.random.Generator, t: np.ndarray, note: float) -> tuple[np.ndarray, np.ndarray]:
	"""The body and the click of both kicks. The body falls to `note` Hz and
	rings there, so that is the pitch of the kick."""
	body = glide(t, (3.0 * note, 0.030), (9.3 * note, 0.0035), end=note)
	body *= rise(t, 0.0006) * np.exp(-np.maximum(t - 0.07, 0.0) / 0.13)
	click = band(noise(rng, t), 1800, 9000) * np.exp(-t / 0.0022)
	click += 0.9 * np.sin(2 * np.pi * 2300 * t) * np.exp(-t / 0.0015)
	return body, unit(click)


def klank_stamp(rng, midi):
	t = times(0.45)
	body, click = kick(rng, t, pitch_of(midi))
	# Part of the click goes round the saturation, which would swallow it.
	return np.tanh(2.2 * body + 0.9 * click) + 0.55 * click, FAST


def klank_stamp_hard(rng, midi):
	t = times(0.5)
	body, click = kick(rng, t, pitch_of(midi))
	# The grit: noise and a buzz an octave and a fifth over the note, both opened by the body.
	grit = band(noise(rng, t), 250, 3200) * (0.35 + 0.65 * np.abs(body)) * np.exp(-t / 0.09)
	buzz = np.sin(6.0 * body + 1.2 * np.sin(2 * np.pi * 3.0 * pitch_of(midi) * t)) * np.exp(-t / 0.14)
	mid = unit(grit + 1.2 * band(buzz, 200, 4000))
	x = np.clip(5.0 * body + 1.6 * click + mid, -1.0, 1.0)
	# The body alone fills the clipper, so the mid is laid over it once more.
	x = np.tanh(1.8 * band(x, None, 9000) + 1.1 * mid + 0.8 * click + 0.15)
	# Clipping flattened the decay too; this gives the kick back its end.
	return (x - np.tanh(0.15)) * np.exp(-np.maximum(t - 0.22, 0.0) / 0.075), FAST


def klank_klap(rng, midi):
	t = times(0.35)
	# The skin rings at the note and at its octave.
	body = glide(t, (120.0, 0.012), end=pitch_of(midi)) * np.exp(-t / 0.055)
	body += 0.5 * glide(t, (150.0, 0.008), end=2.0 * pitch_of(midi)) * np.exp(-t / 0.035)
	hiss = band(noise(rng, t), 700, 7500)
	crack = hiss * np.exp(-t / 0.018)
	room = band(noise(rng, t), 500, 5200) * rise(t, 0.012) * np.exp(-t / 0.30) * gate(t, 0.20, 0.05)
	x = np.tanh(1.9 * (0.9 * body * rise(t, 0.0004) + 0.75 * crack + 0.30 * room))
	return x * gate(t, 0.24, 0.10), FAST


def klank_tik(rng, midi):
	t = times(0.06)
	x = 0.6 * metal(t, 1310.0) + 0.8 * noise(rng, t)
	x = band(x, 6500, None, 4) * np.exp(-t / 0.011)
	x += 0.5 * band(noise(rng, t), 2800, 6000) * np.exp(-t / 0.0018)
	return np.tanh(1.4 * x), FAST


def klank_sis(rng, midi):
	t = times(0.4)
	steam = band(noise(rng, t), 3800, 15000) * (1.0 + 0.35 * band(noise(rng, t), 20, 90) * 12.0)
	x = steam + 0.35 * band(metal(t, 1130.0), 6000, None, 4)
	return np.tanh(1.2 * x * rise(t, 0.002) * (0.55 * np.exp(-t / 0.03) + 0.45 * np.exp(-t / 0.13))), FAST


def klank_ketel(rng, midi):
	t = times(1.1)
	x = np.zeros(len(t))
	ratios = (1.0, 1.58, 2.24, 2.92, 3.46, 4.38, 5.17, 6.29, 7.84, 9.51, 11.73, 14.2)
	for i, ratio in enumerate(ratios):
		ring = 0.34 / (1.0 + 0.32 * i)
		size = (0.7, 1.0, 0.85, 0.95, 0.6, 0.7, 0.5, 0.45, 0.4, 0.3, 0.25, 0.2)[i]
		# A dented boiler: every mode is two, a little apart, and they beat.
		for side in (-1, 1):
			freq = pitch_of(midi) * ratio * (1.0 + side * rng.uniform(0.0008, 0.0035))
			x += 0.5 * size * np.sin(2 * np.pi * freq * t + rng.uniform(0, 2 * np.pi)) * np.exp(-t / ring)
	hammer = band(noise(rng, t), 900, 8000) * np.exp(-t / 0.004)
	thud = glide(t, (90.0, 0.01), end=pitch_of(midi) / 2.0) * np.exp(-t / 0.05)
	return np.tanh(1.5 * (0.35 * x * rise(t, 0.0004) + 0.55 * hammer + 0.5 * thud)), FAST


def klank_zuiger(rng, midi):
	t = times(0.3)
	low = band(noise(rng, t), 350, 1500) * np.exp(-t / 0.075)
	high = band(noise(rng, t), 1500, 6500) * np.exp(-t / 0.035)
	chuff = (low + 0.8 * high) * rise(t, 0.009) * (0.8 + 0.2 * np.sin(2 * np.pi * pitch_of(midi) / 2.0 * t))
	thump = glide(t, (70.0, 0.012), end=pitch_of(midi)) * rise(t, 0.001) * np.exp(-t / 0.075)
	return np.tanh(1.5 * (0.9 * thump + 0.85 * chuff)) * gate(t, 0.2, 0.1), FAST


def klank_dreun(rng, midi):
	t = times(2.5)
	# It falls to the note, and a second voice to the octave over it.
	sub = glide(t, (85.0, 0.10), (160.0, 0.012), end=pitch_of(midi)) * rise(t, 0.0008) * np.exp(-t / 0.75)
	sub += 0.35 * glide(t, (110.0, 0.10), end=2.0 * pitch_of(midi)) * np.exp(-t / 0.35)
	burst = band(noise(rng, t), 60, 9000) * np.exp(-t / 0.055)
	smoke = band(noise(rng, t), 70, 900) * rise(t, 0.02) * np.exp(-t / 0.42)
	rumble = band(noise(rng, t), 28, 140) * rise(t, 0.05) * np.exp(-t / 0.8)
	x = np.tanh(1.8 * (sub + 0.8 * burst + 0.65 * smoke + 1.6 * rumble))
	return x * gate(t, 1.7, 0.8), FAST


def klank_bastrom(rng, midi):
	"""Short enough for sixteenths (a longer one becomes one long hum under
	them), and it has reached its note before it is gone: the body falls fast,
	and a hard beater is heard through the guitars."""
	t = times(0.2)
	note = pitch_of(midi)
	body = glide(t, (1.2 * note, 0.008), (5.0 * note, 0.002), end=note)
	body *= rise(t, 0.0005) * np.exp(-np.maximum(t - 0.02, 0.0) / 0.04)
	click = band(noise(rng, t), 2500, 9000) * np.exp(-t / 0.004)
	click += 0.8 * np.sin(2 * np.pi * 3600 * t) * np.exp(-t / 0.0025)
	return np.tanh(1.8 * body) + 0.8 * unit(click), FAST


def klank_ruis_op(rng, midi):
	seconds = 2 * BAR
	p = np.arange(int(round(seconds * SR))) / (seconds * SR)
	wide = swept(rng, seconds, lambda q: 260.0 * 30.0 ** q, lambda q: 1.9 - 0.6 * q)
	whistle = swept(rng, seconds, lambda q: 330.0 * 20.0 ** q, lambda q: 0.16 + 0.0 * q)
	# Eight, then sixteen, then thirty-two beats of the pump to the bar.
	beat = p * 2 * np.where(p < 0.5, 8, np.where(p < 0.75, 16, 32))
	pump = 1.0 - 0.45 * np.exp(-3.5 * (beat % 1.0)) * rise(p, 0.25)
	loud = 10 ** ((-30.0 + 30.0 * p ** 1.25) / 20)
	return np.tanh(1.6 * (0.8 * wide + 0.6 * whistle)) * loud * pump, SR


def klank_ruis_neer(rng, midi):
	seconds = BAR
	p = np.arange(int(round(seconds * SR))) / (seconds * SR)
	wide = swept(rng, seconds, lambda q: 7800.0 * 0.022 ** (q ** 0.7), lambda q: 1.7 + 0.5 * q)
	whistle = swept(rng, seconds, lambda q: 5200.0 * 0.03 ** (q ** 0.7), lambda q: 0.18 + 0.0 * q)
	return np.tanh(1.6 * (0.8 * wide + 0.6 * whistle)) * rise(p, 0.001) * np.exp(-4.2 * p) * (1.0 - p ** 4), SR


# How many more or fewer periods than the note each of the seven saws makes in
# one loop. They sum to zero, so the pile as a whole is in tune.
SAW_SPREAD = {36: (-3, -2, -1, 0, 1, 2, 3), 48: (-5, -3, -2, 0, 1, 4, 5), 60: (-10, -6, -3, 0, 2, 7, 10)}


def klank_zaagstapel(rng, midi):
	"""Seven saws written straight into the spectrum of one loop: a whole number
	of periods is a whole bin, and nothing exists above the last one."""
	hz, seconds = BY_ID["zaagstapel"].hz, BY_ID["zaagstapel"].seconds[0]
	periods = round(pitch_of(midi) * seconds)
	count = int(round(periods * hz / pitch_of(midi)))
	spectrum = np.zeros(count // 2 + 1, dtype=complex)
	for spread in SAW_SPREAD[midi]:
		own = periods + spread
		k = np.arange(1, int(0.47 * count / own) + 1)
		size = (1.0 if spread == 0 else 0.8) / k * np.cos(0.5 * np.pi * k * own / (0.48 * count)) ** 0.5
		spectrum[own * k] += size * np.exp(1j * (rng.uniform(0, 2 * np.pi) * k - np.pi / 2))
	x = np.fft.irfft(spectrum, count)
	# Turn the loop until it begins at a rising zero.
	return np.roll(x, -int(np.argmax((x < 0) & (np.roll(x, -1) >= 0))) - 1), hz


def synthesise(instrument: Instrument, midi: int) -> np.ndarray:
	rng = np.random.default_rng(zlib.crc32(("%s_%03d" % (instrument.id, midi)).encode()))
	x, rate = globals()["klank_" + instrument.id](rng, midi)
	if instrument.kind == "lus":
		return x
	x = signal.sosfilt(signal.butter(1, 18, "highpass", fs=rate, output="sos"), x)
	if rate != instrument.hz:
		x = signal.resample_poly(x, 1, rate // instrument.hz)
	return x


# --- finishing ---------------------------------------------------------------


def finish(instrument: Instrument, x: np.ndarray) -> np.ndarray:
	"""Level, ends and 16 bits."""
	if instrument.kind == "lus":
		x = x - np.mean(x)
		x *= 10 ** (LUS_RMS_DB / 20) / rms(x)
	else:
		x = x.copy()
		first = int(0.0003 * instrument.hz)
		last = int(FADE_OUT.get(instrument.id, 0.03) * instrument.hz)
		x[:first] *= np.linspace(0.0, 1.0, first, endpoint=False)
		x[-last:] *= 0.5 + 0.5 * np.cos(np.linspace(0.0, np.pi, last))
		x *= 10 ** (SLAG_PEAK_DB / 20) / np.max(np.abs(x))
	if np.max(np.abs(x)) >= 1.0:
		raise RuntimeError("%s would clip" % instrument.id)
	return np.round(x * 32767).astype(np.int16)


def make(job: tuple[str, int, str]) -> tuple[str, int]:
	id_, midi, soundfont = job
	instrument = BY_ID[id_]
	if instrument.source == "synthese":
		x = synthesise(instrument, midi)
	elif instrument.amp:
		x = amplified_note(instrument, midi, soundfont)
	elif instrument.kind == "lus":
		x = held_note(instrument, midi, soundfont)
	else:
		x = struck_note(instrument, midi, soundfont)
	wavfile.write(path_of(instrument, midi), instrument.hz, finish(instrument, x))
	return id_, midi


def path_of(instrument: Instrument, midi: int) -> Path:
	return MASTERS / ("%s_%03d.wav" % (instrument.id, midi))


def unpacked_path(instrument: Instrument, midi: int) -> Path:
	return MASTERS / "uitgepakt" / ("%s_%03d.wav" % (instrument.id, midi))


# --- pressing ----------------------------------------------------------------


def master(instrument: Instrument, midi: int, finer: float) -> pers.Master:
	hz, data = wavfile.read(path_of(instrument, midi))
	kind = (pers.LOOP if instrument.kind == "lus" else 0) | (pers.NOISE if instrument.id in NOISES else 0)
	return pers.Master(data / 32768.0, hz, kind, pitch_of(midi + instrument.period) if instrument.pitch else 0.0, finer)


def vorbis(path: Path, length: int) -> np.ndarray:
	"""The sample through Ogg Vorbis at quality 2."""
	ogg = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", str(path), "-c:a", "libvorbis", "-q:a", "2", "-f", "ogg", "-"], capture_output=True, check=True)
	back = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "-", "-f", "f32le", "-"], input=ogg.stdout, capture_output=True, check=True)
	x = np.frombuffer(back.stdout, np.float32).astype(float)[:length]
	return np.pad(x, (0, length - len(x)))


def seek(job: tuple[str, int]) -> float:
	"""How finely this sample has to be pressed, in dB."""
	instrument = BY_ID[job[0]]
	m = master(instrument, job[1], 0.0)
	other = pers.compare(m.x, vorbis(path_of(instrument, job[1]), len(m.x)), m.hz, instrument.kind == "lus")
	return pers.find_finer(m, {k: min(max(v, MAY[k]), MUST[k]) for k, v in other.items()})


def press(job: tuple[str, tuple[float, ...]]) -> tuple[str, int]:
	"""Presses the masters of an instrument into its bank, and unpacks that for the checks."""
	instrument = BY_ID[job[0]]
	bank, _ = pers.press([master(instrument, midi, finer) for midi, finer in zip(instrument.roots, job[1])])
	(OUT / (instrument.id + ".klk")).write_bytes(bank)
	for midi, (hz, sound) in zip(instrument.roots, pers.unpack(bank)):
		wavfile.write(unpacked_path(instrument, midi), hz, sound)
	return instrument.id, len(bank)


# --- measuring ---------------------------------------------------------------


def seam(x: np.ndarray, hz: int, midi: int) -> tuple[float, float, float, float]:
	"""How much the wrap stands out from the rest of the loop, four ways. About 1
	or less: it does not. Everything is measured round the loop.

	phase   how much the wave changes from the period before the wrap to the one
	        after it: a cut in the wrong place shows even where the wave is
	        full of edges itself, as a saw is
	kink    the bend of the wave at the wrap, against the sharpest elsewhere
	colour  the change of the spectrum in the frame on the wrap, against its
	        neighbours just before and after, compared with the same elsewhere
	level   the step in loudness across the wrap, compared with elsewhere
	"""
	period = hz / pitch_of(midi)
	turn = np.exp(2j * np.pi * np.fft.rfftfreq(len(x)) * period)
	changed = (np.fft.irfft(np.fft.rfft(x) * turn, len(x)) - x) ** 2
	width = int(round(period))
	total = np.concatenate([[0.0], np.cumsum(np.concatenate([changed[-width:], changed]))])
	changed = np.sqrt((total[width:] - total[:-width])[: len(x)] / width) / rms(x)
	phase = changed[0] / max(np.percentile(changed[2 * width: -2 * width], 99), 0.02)

	bend = np.abs(np.roll(x, -1) - 2 * x + np.roll(x, 1))
	kink = max(bend[0], bend[-1]) / (np.percentile(bend[1:-1], 99.9) + 2 / 32768)

	size = int(2 ** np.round(np.log2(0.025 * hz)))
	hop = size // 8
	centres = np.arange(0, len(x) - hop // 2, hop)
	frames = x[(centres[:, None] + np.arange(-size // 2, size // 2)[None, :]) % len(x)] * np.hanning(size)
	power = np.abs(np.fft.rfft(frames, axis=1)) ** 2
	edges = np.unique(np.geomspace(2, size // 2, 17).astype(int))
	bands = np.add.reduceat(power, edges[:-1], axis=1)
	bands = 10 * np.log10(bands + size * 1e-9)
	near = (np.roll(bands, 8, axis=0) + np.roll(bands, -8, axis=0)) / 2
	change = np.sqrt(np.mean(np.maximum(bands - near, 0.0) ** 2, axis=1))
	away = np.minimum(centres, len(x) - centres) > size
	colour = change[0] / max(np.percentile(change[away], 99), 0.5)

	width = int(0.05 * hz)
	total = np.concatenate([[0.0], np.cumsum(np.tile(x, 3) ** 2)])
	at = len(x) + np.arange(0, len(x) - hop // 2, hop)
	step = np.abs(10 * np.log10((total[at + width] - total[at] + 1e-9) / (total[at] - total[at - width] + 1e-9)))
	level = step[0] / max(np.percentile(step[1:], 99), 0.5)
	return float(phase), float(kink), float(colour), float(level)


def measure(instrument: Instrument, midi: int, path: Path) -> dict:
	"""Everything the checks look at, read from the unpacked sample."""
	hz, data = wavfile.read(path)
	x = data.astype(float) / 32768.0
	m = {"path": path, "hz": hz, "seconds": len(x) / hz, "peak": db(np.max(np.abs(x))), "rms": db(rms(x)), "cent": None, "faults": []}
	faults = m["faults"]
	if data.dtype != np.int16 or data.ndim != 1:
		faults.append("not 16-bit mono")
	if abs(hz / instrument.hz - 1) > (MAX_RATE_OFF if instrument.kind == "lus" else 0):
		faults.append("rate")
	if abs(np.mean(x)) > 1e-3:
		faults.append("dc")
	if instrument.pitch:
		m["cent"], own, half = tuning(tuned_part(x, hz, instrument.kind, instrument.settled), hz, midi + instrument.period, instrument.pitch)
		if abs(m["cent"]) > instrument.cents:
			faults.append("tuning")
		if instrument.pitch == "kam" and own < 0.7:
			faults.append("not this note")
		if own > 0.9 and half > own - 0.005:
			faults.append("octave too high")
	if instrument.kind == "lus":
		m["seam"] = seam(x, hz, midi)
		if max(m["seam"]) > MAX_SEAM:
			faults.append("seam")
		if abs(m["rms"] - LUS_RMS_DB) > 0.1 or m["peak"] > -1.0:
			faults.append("level")
	else:
		m["silence"] = onset(x) / hz * 1000
		if m["silence"] > MAX_SILENCE_MS:
			faults.append("late")
		# Pressing keeps the loudness, not the height of one sample: the peak of the
		# master is at its level, that of the unpacked one only has to fit.
		_, made = wavfile.read(path_of(instrument, midi))
		if abs(db(np.max(np.abs(made)) / 32768) - SLAG_PEAK_DB) > 0.1 or abs(m["rms"] - db(rms(made / 32768.0))) > 0.1 or m["peak"] > -0.01:
			faults.append("level")
		if abs(x[-1]) > 1e-3:
			faults.append("end")
	return m


def line(m: dict) -> str:
	text = "%-21s %6.3f s %5d Hz  peak %5.1f rms %5.1f dBFS  " % (m["path"].name, m["seconds"], m["hz"], m["peak"], m["rms"])
	text += "cent %+5.1f  " % m["cent"] if m["cent"] is not None else "unpitched   "
	if "seam" in m:
		text += "seam phase %.2f kink %.2f colour %.2f level %.2f" % m["seam"]
	else:
		text += "silence %.2f ms" % m["silence"]
	return text + ("   FAIL: " + ", ".join(m["faults"]) if m["faults"] else "")


def measure_job(job: tuple[str, int, str]) -> dict:
	return measure(BY_ID[job[0]], job[1], Path(job[2]))


def worst(measured: list[dict]) -> str:
	def top(label: str, of: list[dict], key, form: str) -> str:
		m = max(of, key=key)
		return "  worst %-8s %s %s" % (label, m["path"].name, form % key(m))

	lines = []
	if pitched := [m for m in measured if m["cent"] is not None]:
		lines.append(top("tuning", pitched, lambda m: abs(m["cent"]), "%.1f cents"))
	if loops := [m for m in measured if "seam" in m]:
		lines.append(top("seam", loops, lambda m: max(m["seam"]), "%.2f (limit " + str(MAX_SEAM) + ")"))
		lines.append(top("lus rms", loops, lambda m: abs(m["rms"] - LUS_RMS_DB), "%.3f dB off"))
		lines.append(top("lus peak", loops, lambda m: m["peak"], "%.1f dBFS"))
	if shots := [m for m in measured if "silence" in m]:
		lines.append(top("slag peak", shots, lambda m: m["peak"], "%.1f dBFS"))
		lines.append(top("silence", shots, lambda m: m["silence"], "%.2f ms"))
	return "\n".join(lines)


# --- the list for the game ---------------------------------------------------


def read_list() -> dict:
	path = OUT / "klanken.json"
	return json.loads(path.read_text()) if path.exists() else {}


def write_list(measured: list[dict], finer: dict[tuple[str, int], float], chosen: list[Instrument]) -> None:
	"""klanken.json, in the order of the table, a line for each sample. Instruments
	that were not made this time keep their entry. `fijner` is how finely the sample
	is pressed; --pers uses it again."""
	old = read_list()
	by_name = {m["path"].name: m for m in measured}
	new = {}
	for instrument in INSTRUMENTEN:
		if instrument not in chosen:
			if instrument.id in old:
				new[instrument.id] = old[instrument.id]
			continue
		samples = []
		for midi in instrument.roots:
			m = by_name[path_of(instrument, midi).name]
			samples.append({
				"midi": midi, "hz": m["hz"], "seconden": round(m["seconds"], 4),
				"piek_db": round(m["peak"], 1), "rms_db": round(m["rms"], 1),
				"cent": None if m["cent"] is None else round(m["cent"], 1) + 0.0, "fijner": finer[instrument.id, midi]})
		source = "synthese"
		if instrument.keys:
			source = "FluidR3_GM drum kit %d (%s)" % (instrument.source, instrument.name)
		elif instrument.source != "synthese":
			source = "FluidR3_GM program %d (%s)" % (instrument.source, instrument.name)
			if instrument.amp:
				source += ", as a chord through the amplifier of tools/maak_klanken.py"
		new[instrument.id] = {"soort": instrument.kind, "bron": source, "bank": instrument.id + ".klk", "monsters": samples}
	lines = []
	for id_, entry in new.items():
		head = json.dumps({k: v for k, v in entry.items() if k != "monsters"})[:-1]
		lines.append('"%s": %s, "monsters": [\n\t%s]}' % (id_, head, ",\n\t".join(map(json.dumps, entry["monsters"]))))
	(OUT / "klanken.json").write_text("{\n" + ",\n".join(lines) + "\n}\n")


# --- proof that the checks can fail ------------------------------------------


def broken(job: tuple[str, int, str]) -> tuple[str, bool, dict]:
	"""Breaks one file in a scratch folder, measures it and says if it was caught."""
	how, midi, path = job[0], job[1], Path(job[2])
	instrument = BY_ID[path.stem.rsplit("_", 1)[0]]
	hz, data = wavfile.read(path)
	rng = np.random.default_rng(zlib.crc32((how + path.name).encode()))
	target = Path(path.parent, "stuk") / path.name.replace(".wav", "_%s.wav" % how)
	if how.startswith("cut"):
		# Anywhere, except that a cut can by luck fall on a whole period, which is
		# then no fault: stay at least a fifth of a period away from that.
		period = hz / pitch_of(midi)
		data = data[: int((round(rng.uniform(0.4, 0.9) * len(data) / period) + rng.uniform(0.2, 0.8)) * period)]
	else:
		slower = np.arange(0, len(data) - 1, 2 ** (-30 / 1200))
		data = np.round(np.interp(slower, np.arange(len(data)), data)).astype(np.int16)
	wavfile.write(target, hz, data)
	m = measure(instrument, midi, target)
	return how, ("seam" if how.startswith("cut") else "tuning") in m["faults"], m


def prove(chosen: list[Instrument], pool: ProcessPoolExecutor) -> bool:
	"""Cuts every lus short at three random points and tunes every pitched file 30
	cents flat; all of it has to be caught."""
	with tempfile.TemporaryDirectory(prefix="klanken-proef-") as folder:
		Path(folder, "stuk").mkdir()
		jobs = []
		for instrument in chosen:
			for midi in instrument.roots:
				copy = shutil.copy(unpacked_path(instrument, midi), folder)
				if instrument.kind == "lus":
					jobs += [("cut%d" % n, midi, copy) for n in range(3)]
				if instrument.pitch:
					jobs.append(("flat30", midi, copy))
		results = list(pool.map(broken, jobs, chunksize=4))
	complete = True
	for label, kind in (("cut", "a lus cut at a random point, out of phase"), ("flat", "a file tuned 30 cents flat")):
		of = [(caught, m) for how, caught, m in results if how.startswith(label)]
		if not of:
			continue
		print("%s: %d of %d caught, for example" % (kind, sum(c for c, _ in of), len(of)))
		print("  " + line(of[0][1]))
		for caught, m in of:
			if not caught:
				complete = False
				print("  MISSED " + line(m))
	return complete


# --- the command -------------------------------------------------------------


def main() -> int:
	parser = argparse.ArgumentParser(description="Makes the instrument samples of the adaptive music.")
	parser.add_argument("instruments", nargs="*", help="ids from the table, or 'synthese'; default all")
	parser.add_argument("--check", action="store_true", help="measure every sample as it unpacks; exit 1 on a failure")
	parser.add_argument("--pers", action="store_true", help="make no masters; press those in build/klanken again")
	parser.add_argument("--zoek", action="store_true", help="look again how finely each sample has to be pressed (needs ffmpeg)")
	parser.add_argument("--proef", action="store_true", help="make nothing; prove that the checks catch broken files")
	parser.add_argument("--soundfont", default=os.environ.get("SOUNDFONT") or SOUNDFONT)
	args = parser.parse_args()

	unknown = [a for a in args.instruments if a not in BY_ID and a != "synthese"]
	if unknown:
		parser.error("no such instrument: %s (there are: %s)" % (", ".join(unknown), ", ".join(BY_ID)))
	chosen = [i for i in INSTRUMENTEN if not args.instruments or i.id in args.instruments
		or ("synthese" in args.instruments and i.source == "synthese")]
	notes = [(i.id, m) for i in chosen for m in i.roots]
	files = [(i, m, str(unpacked_path(BY_ID[i], m))) for i, m in notes]

	if args.proef:
		if missing := [f for _, _, f in files if not Path(f).exists()]:
			parser.error("not made yet: %s; run with --pers" % missing[0])
		with ProcessPoolExecutor() as pool:
			return 0 if prove(chosen, pool) else 1

	if args.pers:
		if missing := [p for i, m in notes if not (p := path_of(BY_ID[i], m)).exists()]:
			parser.error("no master %s. Make it with the soundfont, or fetch all: mkdir -p build/klanken && git archive 8efbaad modules/muziek/klanken/monsters "
				"| tar x -C build/klanken --strip-components=4 --wildcards '*.wav'" % missing[0])
	elif any(i.source != "synthese" for i in chosen):
		alone = "\nWithout it only the synthesised instruments can be made: python3 tools/maak_klanken.py synthese"
		if not Path(args.soundfont).is_file():
			parser.error("no soundfont at %s; pass --soundfont PATH or set SOUNDFONT (FluidR3_GM.sf2).%s" % (args.soundfont, alone))
		if not shutil.which("fluidsynth"):
			parser.error("the program fluidsynth is not installed.%s" % alone)

	OUT.mkdir(parents=True, exist_ok=True)
	(MASTERS / "uitgepakt").mkdir(parents=True, exist_ok=True)
	(MASTERS / ".gdignore").touch()  # or Godot imports the masters, and exports them
	with ProcessPoolExecutor() as pool:
		if not args.pers:
			for id_, midi in pool.map(make, [(i, m, args.soundfont) for i, m in notes]):
				if not args.check:
					print("%s_%03d.wav" % (id_, midi))
		known = {(i, m["midi"]): m["fijner"] for i, entry in read_list().items() for m in entry["monsters"] if "fijner" in m}
		unknown = notes if args.zoek else [n for n in notes if n not in known]
		if unknown and not shutil.which("ffmpeg"):
			parser.error("ffmpeg is needed to find how finely %s %d has to be pressed" % unknown[0])
		known.update(zip(unknown, pool.map(seek, unknown)))
		for id_, size in pool.map(press, [(i.id, tuple(known[i.id, m] for m in i.roots)) for i in chosen]):
			print("%s.klk  %d bytes" % (id_, size))
		measured = list(pool.map(measure_job, files))
	# An instrument that left the table leaves no bank behind.
	for path in OUT.glob("*.klk"):
		if path.stem not in BY_ID:
			path.unlink()
	write_list(measured, known, chosen)
	if not args.check:
		return 0

	for m in measured:
		print(line(m))
	every = list(OUT.glob("*.klk"))
	size = sum(p.stat().st_size for p in OUT.iterdir() if p.is_file() and p.suffix not in (".wav", ".import")) / 1e6
	failed = [m for m in measured if m["faults"]]
	print("%d files measured, %d failed; folder: %d banks, %.3f MB (limit %.1f)" % (len(measured), len(failed), len(every), size, MAX_MEGABYTES))
	print(worst(measured))
	return 1 if failed or size > MAX_MEGABYTES else 0


if __name__ == "__main__":
	sys.exit(main())
