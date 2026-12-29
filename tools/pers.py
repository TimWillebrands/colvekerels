"""Presses the instrument samples of the music: a few percent of the .wav files.

tools/maak_klanken.py uses this; slarp/pers/pers.slarp unpacks the same bytes in
the game. Whoever changes the format changes both, and VERSION.

One bank (.klk) holds the samples of one instrument, low to high:

  bytes 0-3   "KLK" and VERSION
  bytes 4-7   the check over everything after it (see `check_of`)
  byte  8     how many samples
  11 a sample rate (2), length N (3), samples to leave off the end (1), kind (1),
              gain (1; g is 1 + (g - 128) / 1024), coefficients from one harmonic to the next in a block of 65536 (2),
              stride of a loop (1); lowest byte first
  the rest    one stream of an adaptive binary range coder over all samples

A loop (kind 1) is a Fourier series over its whole length, so it has no seam. A
struck sound (kind 0) is an MDCT whose blocks run from 128 to 65536 samples,
chosen for each stretch. In both, a band of coefficients is silent or has a step,
in quarters of an octave; the numbers are coded with odds that depend on one
thing: how large the neighbours already known are (`level`). Kind 2 is noise:
only the steps are kept, and seeded noise is played at that level, which fades
out over the last 128 samples.

The coder is all whole numbers, so every system reads the same. What is audible
decides the steps: a model of masking after ITU-R BS.1387 (`Mask`, `compare`).
Faster by far with numba installed; without it the bytes are the same.
"""

from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np
from scipy import fft

try:
	from numba import njit
except ImportError:
	def njit(*args, **_):
		return args[0] if args and callable(args[0]) else (lambda f: f)

VERSION = 1
LOOP, NOISE = 1, 2

# --- what both sides know (the same tables stand in slarp/pers/pers.slarp) -----

# Where each band begins, in Hz: three quarters of a Bark each.
EDGES = np.array([round(650 * np.sinh(z * 0.75 / 7)) for z in range(40)], np.int64)
BANDS = len(EDGES)
STEPS = 112
# The steps, quarters of an octave apart; and those in 64ths, whole numbers.
_TOP = (8589934592, 10215211334, 12148002000, 14446490411)
FIXED = np.array([(_TOP[s % 4] + (1 << 27 - s // 4 >> 1)) >> 27 - s // 4 for s in range(STEPS)], np.int64)
STEP = np.array([(1.0, 1.189207115002721, 1.4142135623730951, 1.681792830507429)[s % 4] * (1 << s // 4) for s in range(STEPS)])
LEVELS, CASES, CLASSES = 44, 6, 18
# How much each known neighbour says about the next number, by what there is: 0 no
# block before this one, 1-3 one as long, longer, shorter; a loop 4 with a stride,
# 5 without. The last weight is there always.
WEIGHTS = np.array([
	[85, 30, 15, 17, 0, 0, 0, 0, 14, 0, 40],
	[54, 26, 9, 3, 36, 22, 7, 10, 11, 5, 2],
	[37, 10, 0, 0, 64, 33, 2, 17, 12, 4, 1],
	[56, 35, 23, 16, 24, 12, 13, 8, 14, 10, 2],
	[21, 2, 0, 0, 118, 20, 0, 93, 2, 0, 3],
	[92, 51, 43, 37, 0, 0, 0, 0, 15, 16, 5]], np.int64)
RATE = np.array([int(65536 / (n + 1.6)) for n in range(256)], np.int64)
SMALLEST, LARGEST = 7, 16
LEARN, LEARN_FAST, LEARN_CUT = 120, 60, 30

BITS = np.array([13.0] + [-np.log2(i / 4096) for i in range(1, 4097)])


@njit(cache=True)
def quarters(v):
	"""4 log2 v, rounded down."""
	b, t = 0, v
	while t > 1:
		t >>= 1
		b += 1
	m = (v >> (b - 8)) if b >= 8 else (v << (8 - b))
	return 4 * b + (3 if m >= 431 else (2 if m >= 363 else (1 if m >= 305 else 0)))


# The coder: a list of its low end, high end, place in the bytes, the bytes being
# read, and whether it writes.


@njit(cache=True)
def bit(st, buf, p, y):
	"""Writes y, or reads it. p is the chance of a 1, in 65536ths."""
	low, high = st[0], st[1]
	r = high - low
	mid = low + (r >> 16) * p + (((r & 65535) * p) >> 16)
	if not st[4]:
		y = 1 if st[3] <= mid else 0
	if y:
		high = mid
	else:
		low = mid + 1
	while ((low ^ high) & 0xFF000000) == 0:
		if st[4]:
			buf[st[2]] = high >> 24
		else:
			st[3] = ((st[3] << 8) & 0xFFFFFFFF) | (buf[st[2]] if st[2] < len(buf) else 0)
		st[2] += 1
		low = (low << 8) & 0xFFFFFFFF
		high = ((high << 8) & 0xFFFFFFFF) | 255
	st[0], st[1] = low, high
	return y


@njit(cache=True)
def learned(st, buf, odds, seen, i, y, most):
	"""A bit whose odds are learned as it goes: quickly at first."""
	y = bit(st, buf, odds[i], y)
	n = seen[i]
	odds[i] = min(max(odds[i] + ((((y << 16) - odds[i]) * RATE[n]) >> 16), 48), 65488)
	if n < most:
		seen[i] = n + 1
	return y


@njit(cache=True)
def spans(size, hz, lo, hi, own):
	"""The bands of a block: from lo to hi, and the last row of EDGES in each. At
	least four coefficients wide, so a short block has fewer."""
	n = a = 0
	for b in range(BANDS):
		e = size if b == BANDS - 1 else min(EDGES[b + 1] * 2 * size // hz, size)
		if e == size and size - a < 4 and n > 0:
			hi[n - 1], own[n - 1] = size, b
			break
		if e - a >= 4 or e == size:
			lo[n], hi[n], own[n] = a, e, b
			n += 1
			a = e
		if e == size:
			break
	return n


@njit(cache=True)
def level(amp, k, pre, mem, case, per, stride, s):
	"""How large the number at k will be, from its neighbours; in quarter octaves over the step s."""
	w = WEIGHTS[case]
	v = w[10] * FIXED[s]
	for i in range(min(k, 4)):
		v += w[i] * amp[k - 1 - i]
	if case == 4:
		i = k - 2 * stride
		if i >= 1:
			v += w[4] * amp[i] + w[5] * (amp[i - 1] + amp[i + 1])
			i -= 2 * stride
			if i >= 0:
				v += w[7] * amp[i]
	elif 0 < case < 4:
		v += w[4] * pre[k + 2] + w[5] * (pre[k + 1] + pre[k + 3]) + w[6] * (pre[k] + pre[k + 4]) + w[7] * mem[k]
	if per > 6 and k > per:
		v += w[8] * amp[k - per] + w[9] * (amp[k - per - 1] + amp[k - per + 1])
	return max(0, min(LEVELS - 1, quarters(v) - s - 34))


@njit(cache=True)
def price(a, odds, at):
	e = 0
	while a >> e:
		e += 1
	c = 0.0
	for u in range(e):
		c += BITS[odds[at + u] >> 4]
	return c + BITS[(65536 - odds[at + e]) >> 4] + e


@njit(cache=True)
def choose(x, q, amp, lo, hi, s, pre, mem, case, per, stride, odds, worth):
	"""Picks the numbers of a band: near the wave, but not where a bit buys nothing.
	False: the band is better left silent."""
	cost = silent = 0.0
	some = False
	for k in range(lo, hi):
		v = abs(x[k]) / STEP[s]
		at = (case * LEVELS + level(amp, k, pre, mem, case, per, stride, s)) * CLASSES
		silent += v * v
		best, pick = v * v + worth * BITS[(65536 - odds[at]) >> 4], 0
		a = int(v + 0.5)
		for c in (a, a - 1):
			if c > 0:
				j = (v - c) ** 2 + worth * price(c, odds, at)
				if j < best:
					best, pick = j, c
		cost += best
		amp[k] = pick * FIXED[s]
		q[k] = pick if x[k] >= 0 else -pick
		some = some or pick > 0
	if some and silent > cost + 1.5 * worth:
		return True
	q[lo:hi] = 0
	amp[lo:hi] = 0
	return False


@njit(cache=True)
def numbers(st, buf, q, amp, lo, hi, s, pre, mem, case, per, stride, odds, seen, fine, fine_seen):
	"""The numbers of a band: how many bits each has, then those bits and its sign."""
	for k in range(lo, hi):
		at = (case * LEVELS + level(amp, k, pre, mem, case, per, stride, s)) * CLASSES
		a = abs(q[k])
		n = 0
		while a >> n:
			n += 1
		e = 0
		while e < CLASSES - 1 and learned(st, buf, odds, seen, at + e, 1 if n > e else 0, LEARN):
			e += 1
		m = 0
		if e:
			m = 1
			for b in range(e - 2, -1, -1):
				y = (a >> b) & 1
				m = m * 2 + (learned(st, buf, fine, fine_seen, e * 4 + m, y, LEARN) if m < 4 else bit(st, buf, 32768, y))
		minus = bit(st, buf, 32768, 1 if q[k] < 0 else 0) if e else 0
		q[k] = -m if minus else m
		amp[k] = m * FIXED[s]


@njit(cache=True)
def difference(st, buf, odds, seen, at, v):
	if not learned(st, buf, odds, seen, at, 1 if v else 0, LEARN_FAST):
		return 0
	minus = learned(st, buf, odds, seen, at + 1, 1 if v < 0 else 0, LEARN_FAST)
	n = 1
	while n < STEPS and learned(st, buf, odds, seen, at + 1 + min(n, 12), 1 if abs(v) > n else 0, LEARN_FAST):
		n += 1
	return -n if minus else n


@njit(cache=True)
def block(st, buf, x, want, q, amp, steps, hz, case, per, stride, pre, mem, was, silent, first, noise,
		odds, seen, fine, fine_seen, step_odds, step_seen, silent_odds, silent_seen, worth, slack):
	"""One block. was and silent hold, for every row of EDGES, the step and the silence there before."""
	size = len(q)
	lo, hi, own = np.zeros(BANDS, np.int64), np.zeros(BANDS, np.int64), np.zeros(BANDS, np.int64)
	writes = st[4] > 0
	off, last, row = 0, 2, 0
	for b in range(spans(size, hz, lo, hi, own)):
		o = own[b]
		before = was[o]
		guess = min(max(before + off, 0), STEPS - 1)
		s = guess
		if writes and abs(want[o] - guess) > slack:
			s = min(max(int(np.floor(want[o] + 0.5)), 0), STEPS - 1)
		if not noise:
			z = 0
			if writes and not choose(x, q, amp, lo[b], hi[b], s, pre, mem, case, per, stride, odds, worth):
				z = 1
			z = learned(st, buf, silent_odds, silent_seen, (last * 3 + silent[o]) * BANDS + b, z, LEARN_FAST)
			last = z
			if z:
				while row <= o:
					silent[row] = 1
					row += 1
				continue
		s = min(max(guess + difference(st, buf, step_odds, step_seen, (first * 3 + min(abs(off), 2)) * 16, s - guess), 0), STEPS - 1)
		off = s - before
		if not noise:
			numbers(st, buf, q, amp, lo[b], hi[b], s, pre, mem, case, per, stride, odds, seen, fine, fine_seen)
		steps[lo[b]:hi[b]] = s
		while row <= o:
			silent[row], was[row] = 0, s
			row += 1


@njit(cache=True)
def carry(amp, size, pre, mem):
	"""Shows the block just coded to the next one, of `size`. Returns its case."""
	now, old = len(amp), pre.copy()
	if now >= size:
		r = now // size
		for k in range(size):
			t = u = 0
			for i in range(r):
				t += amp[k * r + i]
				u += old[k * r + i + 2]
			pre[k + 2], mem[k] = t // r, u // r
	else:
		r = size // now
		for k in range(size):
			pre[k + 2], mem[k] = amp[k // r], old[k // r + 2]
	pre[0] = pre[1] = pre[size + 2] = pre[size + 3] = 0
	return 1 if now == size else (2 if now > size else 3)


class Learned:
	"""All that is learned in the course of a bank."""

	def __init__(self):
		def fresh(n):
			return np.full(n, 32768, np.int64), np.zeros(n, np.int64)
		self.odds = [*fresh(CASES * LEVELS * CLASSES), *fresh(80), *fresh(96), *fresh(9 * BANDS)]
		self.cut = fresh(64)
		self.first = np.full(BANDS, 24, np.int64)


def cuts(st, buf, length: int, sizes, learn: Learned) -> list[int]:
	"""The sizes of the blocks: every stretch of 65536 is halved, and halved again."""
	out: list[int] = []

	def cut(at: int, e: int) -> None:
		size = 1 << e
		if at >= length:
			return
		smaller = e > SMALLEST
		if smaller and at + size <= length:
			y = 1 if sizes is not None and sizes[len(out)] < size else 0
			smaller = learned(st, buf, *learn.cut, e * 2 + (1 if out and out[-1] >= size else 0), y, LEARN_CUT)
		if smaller:
			cut(at, e - 1)
			cut(at + size // 2, e - 1)
		else:
			out.append(size)

	for at in range(0, length, 1 << LARGEST):
		cut(at, LARGEST)
	return out


@dataclass
class Sample:
	"""A sample as the bank describes it, and what the encoder wants of it."""
	hz: int
	length: int
	trim: int = 0
	kind: int = 0
	gain: int = 128
	per16: int = 0
	stride: int = 0
	sizes: list[int] | None = None
	coefficients: list[np.ndarray] | None = None
	want: list[np.ndarray] | None = None
	energy: float = 0.0

	def head(self) -> bytes:
		return b"".join(v.to_bytes(n, "little") for v, n in (
			(self.hz, 2), (self.length, 3), (self.trim, 1), (self.kind, 1), (self.gain, 1), (self.per16, 2), (self.stride, 1)))


def run(st, buf, learn: Learned, s: Sample, worth: float = 0.0, slack: float = 0.0) -> list[tuple[np.ndarray, np.ndarray]]:
	"""Codes one sample, or reads it: the numbers and the steps of every block."""
	loop, noise = s.kind & LOOP, 1 if s.kind & NOISE else 0
	sizes = [s.length] if loop else cuts(st, buf, s.length, s.sizes, learn)
	room = max(max(sizes), 1 << LARGEST) + 4
	pre, mem = np.zeros(room, np.int64), np.zeros(room, np.int64)
	was, silent = learn.first.copy(), np.full(BANDS, 2, np.int64)
	case = (4 if s.stride else 5) if loop else 0
	out = []
	for t, size in enumerate(sizes):
		q, amp, steps = (np.zeros(size, np.int64) for _ in range(3))
		block(st, buf, np.zeros(1) if s.coefficients is None else s.coefficients[t], np.zeros(BANDS) if s.want is None else s.want[t],
			q, amp, steps, s.hz, case, (s.per16 * size + 32768) >> 16, s.stride, pre, mem, was, silent, 1 if t == 0 else 0, noise,
			*learn.odds, worth, slack)
		if t == 0:
			learn.first = was.copy()
		if t + 1 < len(sizes):
			case = carry(amp, sizes[t + 1], pre, mem)
		out.append((q, steps))
	return out


def wave(s: Sample, coded: list[tuple[np.ndarray, np.ndarray]]) -> np.ndarray:
	"""The coded numbers as sound, 16 bits."""
	seed, blocks = 1, []
	for q, steps in coded:
		if s.kind & NOISE:
			u = np.empty(len(q))
			for k in range(len(q)):
				seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
				u[k] = ((seed >> 14) & 65535) / 32768.0 - 1.0
			blocks.append(u * 1.7320508 * STEP[steps])
		else:
			blocks.append(q * STEP[steps])
	x = from_series(blocks[0]) if s.kind & LOOP else unlap(blocks)
	if s.kind & NOISE:
		x[-128:] *= np.arange(127, -1, -1) / 128
	x *= 1 + (s.gain - 128) / 1024
	return np.clip(np.floor(x + 0.5), -32768, 32767).astype(np.int16)[: s.length - s.trim]


def check_of(data: bytes) -> int:
	a, b = 1, 0
	for byte in data:
		a = (a + byte) % 65521
		b = (b + a) % 65521
	return b * 65536 + a


def pack(samples: list[Sample], worth: float, slack: float) -> tuple[bytes, list[np.ndarray]]:
	"""The bank of these samples, and how each will sound."""
	buf = np.zeros(4 * sum(s.length for s in samples) + 1024, np.uint8)
	st = np.array([0, 0xFFFFFFFF, 0, 0, 1], np.int64)
	learn = Learned()
	sound = []
	for s in samples:
		coded = run(st, buf, learn, s, worth, slack)
		# What the coding took off its loudness, but not beyond full scale.
		x = wave(s, coded).astype(float)
		gain = min(np.sqrt(s.energy / np.mean(x * x)), 32700 / np.max(np.abs(x)))
		s.gain = int(np.clip(round((gain - 1) * 1024), -128, 127)) + 128
		sound.append(wave(s, coded))
	stream = buf[: st[2]].tobytes() + bytes([(int(st[0]) >> 24) + (1 if st[0] & 0xFFFFFF else 0)])
	rest = bytes([len(samples)]) + b"".join(s.head() for s in samples) + stream
	return b"KLK" + bytes([VERSION]) + check_of(rest).to_bytes(4, "little") + rest, sound


def unpack(data: bytes) -> list[tuple[int, np.ndarray]]:
	"""Rate and sound of every sample in a bank."""
	if data[:4] != b"KLK" + bytes([VERSION]) or int.from_bytes(data[4:8], "little") != check_of(data[8:]):
		raise ValueError("not a bank of version %d, or a broken one" % VERSION)
	samples, at = [], 9
	for _ in range(data[8]):
		f = []
		for n in (2, 3, 1, 1, 1, 2, 1):
			f.append(int.from_bytes(data[at: at + n], "little"))
			at += n
		samples.append(Sample(*f))
	buf = np.frombuffer(data[at:], np.uint8).copy()
	first = [int(buf[i]) if i < len(buf) else 0 for i in range(4)]
	st = np.array([0, 0xFFFFFFFF, 4, int.from_bytes(bytes(first), "big"), 0], np.int64)
	learn = Learned()
	return [(s.hz, wave(s, run(st, buf, learn, s))) for s in samples]


# --- wave to coefficients and back ----------------------------------------------


def turn(x: np.ndarray, at: int, half: int, back: bool) -> None:
	"""Laps two blocks over each other: turns each pair of samples that lie as far
	before `at` as after it. Turned back it is gone."""
	if half == 0:
		return
	i = np.arange(half)
	big = np.sin(np.pi / 2 * np.sin(np.pi / 2 * (0.5 + (i + 0.5) / (2 * half))) ** 2)
	small = np.sqrt(1.0 - big * big) * (-1.0 if back else 1.0)
	a, c = x[at - 1 - i].copy(), x[at + i].copy()
	x[at - 1 - i], x[at + i] = big * a - small * c, big * c + small * a


def lap(x: np.ndarray, sizes: list[int]) -> list[np.ndarray]:
	x, at = x.copy(), 0
	for one, two in zip(sizes, sizes[1:]):
		at += one
		turn(x, at, min(one, two) // 2, False)
	return [fft.dct(part, type=4, norm="ortho") for part in np.split(x, np.cumsum(sizes)[:-1])]


def unlap(blocks: list[np.ndarray]) -> np.ndarray:
	x, at = np.concatenate([fft.dct(c, type=4, norm="ortho") for c in blocks]), 0
	for one, two in zip(blocks, blocks[1:]):
		at += len(one)
		turn(x, at, min(len(one), len(two)) // 2, True)
	return x


def series(x: np.ndarray) -> np.ndarray:
	"""The Fourier series of a loop of even length: the mean, a cosine and a sine for
	each frequency, and the last cosine."""
	n = len(x)
	f = np.fft.rfft(x) * np.sqrt(2 / n)
	c = np.empty(n)
	c[0], c[-1] = f[0].real / np.sqrt(2), f[-1].real / np.sqrt(2)
	c[1:-1:2], c[2:-1:2] = f[1:-1].real, f[1:-1].imag
	return c


def from_series(c: np.ndarray) -> np.ndarray:
	n = len(c)
	f = np.zeros(n // 2 + 1, complex)
	f[0], f[-1] = c[0] * np.sqrt(2), c[-1] * np.sqrt(2)
	f[1:-1] = c[1:-1:2] + 1j * c[2:-1:2]
	return np.fft.irfft(f * np.sqrt(n / 2), n)


def even_length(n: int) -> int:
	"""The length nearest to n that is twice a product of 2, 3 and 5, for the transform."""
	def fits(m: int) -> bool:
		if m % 2:
			return False
		m //= 2
		for p in (2, 3, 5):
			while m % p == 0:
				m //= p
		return m == 1
	return next(m for d in range(n) for m in (n + d, n - d) if fits(m))


def relength(x: np.ndarray, n: int) -> np.ndarray:
	"""The same loop in n samples."""
	f, g = np.fft.rfft(x), np.zeros(n // 2 + 1, complex)
	m = min(len(f), len(g))
	g[:m] = f[:m]
	return np.fft.irfft(g, n) * n / len(x)


# --- what is audible ------------------------------------------------------------

FULL_SCALE_DB = 92.0  # how loud a full sine is taken to play


def bark(hz):
	return 7 * np.arcsinh(np.asarray(hz) / 650)


class Ear:
	"""The bands of the ear for spectra of n samples: BS.1387's pattern of excitation
	and the noise it hides."""

	def __init__(self, hz: int, n: int, width: float):
		f = np.fft.rfftfreq(n, 1 / hz)
		low, high = bark(80.0), bark(min(18000, hz / 2))
		self.count = int(np.ceil((high - low) / width))
		z = low + width * np.arange(self.count + 1)
		z[-1] = high
		edges = 650 * np.sinh(z / 7)
		self.centre = 650 * np.sinh((z[1:] + z[:-1]) / 2 / 7)
		df = hz / n
		self.sums = np.array([np.maximum(np.minimum(b, f + df / 2) - np.maximum(a, f - df / 2), 0) / df for a, b in zip(edges, edges[1:])])
		khz = self.centre / 1000
		self.open = 10 ** ((-0.6 * 3.64 * khz ** -0.8 + 6.5 * np.exp(-0.6 * (khz - 3.3) ** 2) - 1e-3 * khz ** 3.6) / 10)
		self.own = 10 ** (0.4 * 0.364 * khz ** -0.8)
		at = width * np.arange(self.count)
		self.hidden = 10 ** (np.where(at <= 12, 3.0, 0.25 * at) / 10)
		self.width, self.n = width, n
		self.window = np.hanning(n + 1)[:-1] * np.sqrt(8 / 3)
		self.scale = 10 ** (FULL_SCALE_DB / 10) / (n * n / 4)

	def power(self, spectra: np.ndarray) -> np.ndarray:
		return (np.abs(spectra) ** 2) @ self.sums.T * self.scale * self.open

	def excite(self, power: np.ndarray) -> np.ndarray:
		e = power + self.own
		loud = 10 * np.log10(e)
		out = np.zeros_like(e)
		down = 10 ** (-2.7 * self.width)
		for j in range(self.count):
			up = 10 ** (np.minimum(-24 - 230 / self.centre[j] + 0.2 * loud[:, j], -1) * self.width / 10)
			over = up[:, None] ** np.arange(self.count - j)
			under = down ** np.arange(1, j + 1)
			part = (e[:, j] / (over.sum(1) + under.sum()))[:, None]
			out[:, j:] += (part * over) ** 0.4
			if j:
				out[:, j - 1:: -1] += (part * under) ** 0.4
		return out ** 2.5


def frames(x: np.ndarray, n: int, hop: int, loop: bool) -> np.ndarray:
	"""x in pieces of n, the first one around the first sample."""
	if loop:
		return x[(np.arange(0, len(x), hop)[:, None] - n // 2 + np.arange(n)) % len(x)]
	padded = np.concatenate([np.zeros(n // 2), x, np.zeros(n)])
	return padded[np.arange(0, len(x), hop)[:, None] + np.arange(n)]


def frame_sizes(hz: int) -> tuple[int, int]:
	return (2048, 512) if hz > 40000 else (1024, 256)


MEASURES = ("nmr", "worst", "nmr_short", "worst_short", "off", "off_99")


def compare(a: np.ndarray, b: np.ndarray, hz: int, loop: bool) -> dict[str, float]:
	"""b against its original a (-1..1). nmr: the noise against what the ear would
	still miss, in dB (0 is the edge), the mean over the frames, and the worst
	frame; the same in short frames, for what smears in time; and how far the
	loudness of the bands is off, in dB: the mean and the 99th percentile."""
	out = []
	for n, width in zip(frame_sizes(hz), (0.25, 0.5)):
		ear = Ear(hz, n, width)
		fa, fb = (np.fft.rfft(frames(x, n, n // 2, loop) * ear.window, axis=1) for x in (a, b))
		pa, pb, noise = ear.power(fa), ear.power(fb), ear.power(fa - fb)
		loud = 10 * np.log10(pa.sum(1) + 1e-9)
		heard = (loud > loud.max() - 70) & (loud > 20)
		ea, eb = ear.excite(pa[heard]), ear.excite(pb[heard])
		ratio = (noise[heard] * ear.hidden / ea).mean(1)
		out += [10 * np.log10(ratio.mean() + 1e-9), 10 * np.log10(ratio.max() + 1e-9)]
		if width == 0.25:
			calm = [np.array([np.convolve(e[:, j], np.ones(4) / 4, "same") for j in range(ear.count)]) for e in (ea, eb)]
			off = np.abs(10 * np.log10(calm[0] / calm[1]))
	return dict(zip(MEASURES, map(float, (*out, off.mean(), np.percentile(off, 99)))))


class Mask:
	"""What a unit of noise in each band would cost, at any stretch of a sample."""

	def __init__(self, x: np.ndarray, hz: int, loop: bool):
		costs = []
		sizes = frame_sizes(hz)
		self.hop = sizes[1] // 4
		for n, width in zip(sizes, (0.25, 0.5)):
			ear = Ear(hz, n, width)
			f = np.fft.rfft(frames(x, n, n // 4, loop) * ear.window, axis=1)
			unit = ear.scale * ear.open * ear.sums.sum(1) * n
			costs.append((ear.centre, unit * ear.hidden / ear.excite(ear.power(f))))
		self.centre, cost = costs[0]
		short = np.array([np.exp(np.interp(self.centre, costs[1][0], np.log(row))) for row in costs[1][1]])
		cost = np.repeat(cost, sizes[0] // sizes[1], axis=0)[: len(short)]
		cost = cost + 0.3 * short[: len(cost)]
		# Squared before it is averaged: a short stretch that hides little counts for more.
		self.usual = np.exp(np.mean(np.log(cost), axis=0))
		self.sums = np.concatenate([np.zeros((1, cost.shape[1])), np.cumsum((cost / self.usual) ** 2, axis=0)])

	def cost(self, at: int, size: int, hz: np.ndarray) -> np.ndarray:
		last = len(self.sums) - 1
		i = min(at // self.hop, last - 1)
		j = min(max(-(-(at + size) // self.hop) + 1, i + 1), last)
		mean = np.sqrt(np.maximum(self.sums[j] - self.sums[i], 1e-30) / (j - i)) * self.usual
		return np.exp(np.interp(hz, self.centre, np.log(mean)))


# --- pressing -------------------------------------------------------------------

LAMBDA = 0.02
WORTH, SLACK = 0.07, 0.8
# Finer than the ear asks, in quarter octaves: the lowest band, which carries the
# mean and the peak of a drum, and the first block, which has the silence before the
# attack in it.
DEEP, START = 6, 8
MIDDLES = (EDGES + np.append(EDGES[1:], 22050)) / 2


def best_sizes(x: np.ndarray, hz: int, mask: Mask, strength: float) -> list[int]:
	"""Halves every stretch of 65536 as long as that takes fewer bits, by a rough count."""
	length = len(x)

	def cost(at: int, size: int) -> float:
		left, right = (1 << int(np.log2(v)) if v else 0 for v in (min(size // 2, at), min(size // 2, length - at - size)))
		y = x[at - left: at + size + right].copy()
		turn(y, left, left, False)
		turn(y, left + size, right, False)
		c = fft.dct(y[left: left + size], type=4, norm="ortho")
		weight = mask.cost(at, size, (np.arange(size) + 0.5) * hz / 2 / size)
		return float(0.5 * np.sum(np.log2(1 + 4 * c * c * weight / strength)) + 25)

	def best(at: int, e: int) -> tuple[float, list[int]]:
		size = 1 << e
		if at >= length:
			return 0.0, []
		whole = cost(at, size) if at + size <= length else np.inf
		if e == SMALLEST:
			return whole, [size]
		one, two = best(at, e - 1), best(at + size // 2, e - 1)
		return (whole, [size]) if whole <= one[0] + two[0] else (one[0] + two[0], one[1] + two[1])

	return [s for at in range(0, length, 1 << LARGEST) for s in best(at, LARGEST)[1]]


def repeats(x: np.ndarray) -> int:
	"""A recorded loop often goes round a shorter one a few times; then only every
	so manieth frequency of it sounds. That many, or 0."""
	a = np.log(np.abs(np.fft.rfft(x * 32768)) + 0.5 * 32768)
	a -= np.convolve(a, np.ones(201) / 201, "same")
	c = np.fft.irfft(np.abs(np.fft.rfft(a, 2 * len(a))) ** 2)[:70]
	tops = [j for j in range(2, 65) if c[j] > c[j - 1] and c[j] >= c[j + 1] and c[j] > 0.35 * c[0]]
	return max(tops, key=lambda j: c[j] - 0.0005 * j * c[0]) if tops else 0


@dataclass
class Master:
	"""A sample to press: its wave (-1..1), its rate and what is known of it. finer:
	how much finer than usual its steps are, in dB."""
	x: np.ndarray
	hz: int
	kind: int
	pitch: float
	finer: float = 0.0
	_ready: dict = field(default_factory=dict, repr=False)

	def ready(self) -> tuple[np.ndarray, int, Mask]:
		if not self._ready:
			n = len(self.x)
			if self.kind & LOOP:
				x = relength(self.x, even_length(n))
				hz = round(self.hz * len(x) / n)
			else:
				x, hz = np.pad(self.x, (0, -n % 128)), self.hz
			self._ready.update(x=x, hz=hz, mask=Mask(x, hz, bool(self.kind & LOOP)))
		return self._ready["x"], self._ready["hz"], self._ready["mask"]

	def sample(self) -> Sample:
		x, hz, mask = self.ready()
		strength = LAMBDA * 10 ** (-self.finer / 10)
		s = Sample(hz, len(x), len(x) - len(self.x) if not self.kind & LOOP else 0, self.kind, per16=round(self.pitch * 131072 / hz),
			energy=float(np.mean((self.x * 32768) ** 2)))
		if self.kind & LOOP:
			s.sizes, s.coefficients, s.stride = [len(x)], [series(x) * 32768], repeats(x)
		else:
			if self.kind & NOISE:
				s.sizes, rest = [1024] * (len(x) // 1024), len(x) % 1024
				s.sizes += [e for e in (512, 256, 128) if rest & e]
			else:
				s.sizes = best_sizes(x, hz, mask, strength)
			s.coefficients = [c * 32768 for c in lap(x, s.sizes)]
		s.want, at = [], 0
		for size, c in zip(s.sizes, s.coefficients):
			lo, hi, own = (np.zeros(BANDS, np.int64) for _ in range(3))
			count = spans(size, hz, lo, hi, own)
			if self.kind & NOISE:
				want = np.zeros(BANDS)
				for b in range(count):
					want[own[b]] = max(2 * np.log2(np.mean(c[lo[b]: hi[b]] ** 2) + 1e-3), 0)
			else:
				want = 4 * np.log2(32768 * np.sqrt(12 * strength / mask.cost(at, size, MIDDLES)))
				want[: own[0] + 1] -= DEEP
				if at == 0 and not s.kind & LOOP:
					want -= START
			s.want.append(want)
			at += size
		return s


def press(masters: list[Master]) -> tuple[bytes, list[np.ndarray]]:
	return pack([m.sample() for m in masters], WORTH, SLACK)


def judge(master: Master, sound: np.ndarray) -> dict[str, float]:
	x = master.ready()[0][: len(sound)]
	return compare(x, sound / 32768, master.ready()[1], bool(master.kind & LOOP))


def find_finer(master: Master, limits: dict[str, float]) -> float:
	"""The coarsest steps at which a sample, pressed alone, stays within the limits."""
	if master.kind & NOISE:
		return 0.0
	low, high = -9.0, 15.0
	while high - low > 0.4:
		master.finer = (low + high) / 2
		got = judge(master, press([master])[1][0])
		if all(got[k] <= v for k, v in limits.items()):
			high = master.finer
		else:
			low = master.finer
	return round(high, 1)
