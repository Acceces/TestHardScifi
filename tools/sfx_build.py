#!/usr/bin/env python3
"""Builds the game's sound effects (docs/audio.md) into assets/sfx/*.wav.

Sources: CC0 previews from freesound.org in assets/sfx/source/fs_<id>.ogg (credits in
assets/sfx/CREDITS.md), cut / filtered / normalised with ffmpeg, plus sounds synthesised here
where no good recording was found. Everything is mono 44.1 kHz 16-bit.

Look (realistic, docs/audio.md): the player hears its ship through the hull. Recordings are
low-passed so nothing sounds like open air, loops are crossfaded to be seamless, and synthetic
tones are kept plain (sine / filtered noise), like real ship systems.

Run:  python3 tools/sfx_build.py        (needs ffmpeg on PATH; no Python packages)
"""
import array
import math
import os
import random
import subprocess
import wave

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "assets", "sfx", "source")
OUT = os.path.join(ROOT, "assets", "sfx")
SR = 44100
rng = random.Random(7)


# ------------------------------------------------------------------ io

def src_file(fname, af=""):
	"""Samples of a non-freesound file in assets/sfx/source/ (whole file, mono 44.1 kHz)."""
	cmd = ["ffmpeg", "-v", "error", "-i", os.path.join(SRC, fname), "-ac", "1", "-ar", str(SR)]
	if af:
		cmd += ["-af", af]
	cmd += ["-f", "s16le", "-"]
	raw = subprocess.run(cmd, check=True, capture_output=True).stdout
	a = array.array("h")
	a.frombytes(raw)
	return [x / 32768.0 for x in a]


def src(fid, ss=0.0, t=None, af=""):
	"""Samples (floats -1..1) of freesound file `fid`, from ss for t seconds, through ffmpeg
	filter chain `af`, as mono 44.1 kHz."""
	cmd = ["ffmpeg", "-v", "error", "-ss", str(ss)]
	if t is not None:
		cmd += ["-t", str(t)]
	cmd += ["-i", os.path.join(SRC, "fs_%d.ogg" % fid), "-ac", "1", "-ar", str(SR)]
	if af:
		cmd += ["-af", af]
	cmd += ["-f", "s16le", "-"]
	raw = subprocess.run(cmd, check=True, capture_output=True).stdout
	a = array.array("h")
	a.frombytes(raw)
	return [x / 32768.0 for x in a]


def save(name, s, peak_db=-1.0):
	"""Normalise to `peak_db` dBFS peak and write assets/sfx/<name>.wav."""
	m = max((abs(x) for x in s), default=0.0)
	g = (10 ** (peak_db / 20.0)) / m if m > 0 else 1.0
	a = array.array("h", (max(-32767, min(32767, int(x * g * 32767))) for x in s))
	with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
		w.setnchannels(1)
		w.setsampwidth(2)
		w.setframerate(SR)
		w.writeframes(a.tobytes())
	print("%-22s %5.2f s" % (name, len(s) / SR))


# ------------------------------------------------------------------ shaping

def fade(s, fin=0.005, fout=0.05):
	n = len(s)
	i_n = max(1, int(fin * SR))
	o_n = max(1, int(fout * SR))
	out = list(s)
	for i in range(min(i_n, n)):
		out[i] *= i / i_n
	for i in range(min(o_n, n)):
		out[n - 1 - i] *= i / o_n
	return out


def loop(s, xf=0.2):
	"""Seamless loop: the last `xf` s crossfaded (equal power) into the first."""
	k = int(xf * SR)
	body = s[: len(s) - k]
	tail = s[len(s) - k:]
	for i in range(k):
		t = i / k
		body[i] = body[i] * math.sin(t * math.pi / 2) + tail[i] * math.cos(t * math.pi / 2)
	return body


def _best_match(ref, s, lo, hi, w):
	"""Index p in [lo, hi) where s[p-w:p] best matches `ref` (last w samples to continue from):
	maximum normalised correlation, so a splice there doesn't phase."""
	best, best_c = lo, -2.0
	rr = math.sqrt(sum(x * x for x in ref)) or 1.0
	for p in range(max(lo, w), hi, 2):
		seg = s[p - w:p]
		ss = math.sqrt(sum(x * x for x in seg)) or 1.0
		c = sum(a * b for a, b in zip(ref, seg)) / (rr * ss)
		if c > best_c:
			best, best_c = p, c
	return best


def stitch_loop(s, total, slice_len=(0.22, 0.4), w=0.012, xf=0.006, seed=3):
	"""A long seamless loop from random slices of `s` (all steady material), each spliced where
	the waveform matches best (so a 6 ms crossfade is enough and nothing phases), and the end
	spliced into the start the same way. Hides the repetition of a short loop."""
	r = random.Random(seed)
	W, X = int(w * SR), int(xf * SR)
	out = list(s[: int(r.uniform(*slice_len) * SR)])
	while len(out) < total * SR:
		want = r.randint(W + X, len(s) - int(slice_len[1] * SR) - 1)
		p = _best_match(out[-W:], s, want - int(0.02 * SR), want + int(0.02 * SR), W)
		n = int(r.uniform(*slice_len) * SR)
		seg = s[p - X: p + n]
		for i in range(X):  # crossfade the overlap
			k = i / X
			out[len(out) - X + i] = out[len(out) - X + i] * (1 - k) + seg[i] * k
		out += seg[X:]
	# Close: cut the tail where it best leads back into the start.
	start = out[:W]
	lo = int((total - 0.3) * SR)
	best, best_c = lo, -2.0
	for e in range(lo, len(out) - W, 2):
		seg = out[e:e + W]
		c = sum(a * b for a, b in zip(start, seg)) / ((math.sqrt(sum(x * x for x in seg)) or 1.0) * (math.sqrt(sum(x * x for x in start)) or 1.0))
		if c > best_c:
			best, best_c = e, c
	body = out[:best]
	# Playback wraps from body[-1] to body[0]: begin with what naturally follows the cut
	# (out[best:]) and fade into the real start, so the wrap is continuous.
	for i in range(X):
		k = i / X
		body[i] = out[best + i] * (1 - k) + body[i] * k
	return body


def mix(*parts):
	n = max(len(p) for p in parts)
	out = [0.0] * n
	for p in parts:
		for i, x in enumerate(p):
			out[i] += x
	return out


def gain(s, db):
	g = 10 ** (db / 20.0)
	return [x * g for x in s]


def lowpass(s, hz):
	a = 1.0 - math.exp(-2.0 * math.pi * hz / SR)
	y = 0.0
	out = []
	for x in s:
		y += a * (x - y)
		out.append(y)
	return out


def highpass(s, hz):
	lp = lowpass(s, hz)
	return [x - y for x, y in zip(s, lp)]


# ------------------------------------------------------------------ synthesis

def tone(freq, dur, amp=1.0, decay=None, attack=0.003, f_end=None, vib=0.0, vib_hz=6.0):
	"""Sine (optionally gliding to f_end, with vibrato), exponential decay `decay` s."""
	n = int(dur * SR)
	out = []
	ph = 0.0
	for i in range(n):
		t = i / SR
		f = freq if f_end is None else freq + (f_end - freq) * (i / n)
		f *= 1.0 + vib * math.sin(2 * math.pi * vib_hz * t)
		ph += 2 * math.pi * f / SR
		env = min(1.0, t / attack) if attack > 0 else 1.0
		if decay:
			env *= math.exp(-t / decay)
		out.append(amp * env * math.sin(ph))
	return out


def noise(dur, decay=None):
	n = int(dur * SR)
	return [rng.uniform(-1, 1) * (math.exp(-(i / SR) / decay) if decay else 1.0) for i in range(n)]


def pad(s, dur):
	return s + [0.0] * max(0, int(dur * SR) - len(s))


def seq(*parts, gap=0.0):
	out = []
	for p in parts:
		out += p + [0.0] * int(gap * SR)
	return out


def saturate(s, drive=2.0):
	"""Soft clipping (tanh): thickens and compresses impacts so they hit instead of ring."""
	k = math.tanh(drive)
	return [math.tanh(x * drive) / k for x in s]


def thump(f0, f1, dur, decay, amp=1.0):
	"""A body blow: a sine dropping from f0 to f1 Hz with a fast exponential decay."""
	return tone(f0, dur, amp, decay=decay, attack=0.001, f_end=f1)


def crunch(dur, decay, hz, amp=1.0):
	"""Filtered noise burst: the crunch of the hit."""
	return gain(lowpass(noise(dur, decay=decay), hz), 20 * math.log10(max(amp, 1e-6)))


def norm(s):
	m = max((abs(x) for x in s), default=0.0)
	return [x / m for x in s] if m > 0 else s


def metal_ping(base, dur=0.25):
	"""Inharmonic struck-plate ping (hull hit by a light round)."""
	parts = [tone(base * r, dur, a, decay=d) for r, a, d in [(1.0, 1.0, 0.06), (2.76, 0.6, 0.04), (5.4, 0.35, 0.025), (8.9, 0.2, 0.015)]]
	click = lowpass(noise(0.02, decay=0.004), 6000)
	return fade(mix(*parts, click), 0.0005, 0.02)


# ------------------------------------------------------------------ the sounds

def hit_metal(short):
	s = src(209772, 0.18, 0.4 if short else 1.35, "lowpass=f=6000")
	return fade(norm(s), 0.002, 0.25 if short else 0.4)


def hull_stress():
	return fade(norm(src(155576, 0.2, 6.3, "lowpass=f=8000")), 0.002, 2.5)


def rail_warning():
	b = src(832414, 0.0, 0.6 / 0.72, "asetrate=%d,aresample=%d,bass=g=8:f=150,lowpass=f=4000" % (int(SR * 0.72), SR))
	buzz = fade(saturate(norm(b[: int(0.6 * SR)]), 1.6), 0.004, 0.12)
	return seq(buzz, buzz, gap=0.15)


def blip_heavy():
	# An enemy ability going off (2026-12-09, user: "make the ping sound heavier"): the HUD blip at
	# 0.7x pitch, bass lifted, a little saturation and a soft low thump under it.
	b = src(140773, 0.0, None, "asetrate=%d,aresample=%d,bass=g=9:f=180,lowpass=f=3500" % (int(SR * 0.7), SR))
	return fade(saturate(mix(norm(b), thump(110, 70, 0.18, 0.05, 0.6)), 1.6), 0.001, 0.03)


def orion_pulse():
	shot = src(854478, 0.0, 1.2 / 0.75, "asetrate=%d,aresample=%d,lowpass=f=3000" % (int(SR * 0.75), SR))
	return fade(saturate(mix(norm(shot[: int(1.2 * SR)]), thump(48, 24, 0.9, 0.22, 1.6), crunch(0.12, 0.02, 1800, 0.5)), 1.8), 0.0005, 0.5)


def build():
	os.makedirs(OUT, exist_ok=True)
	hull = "lowpass=f=6000"
	# Own weapons
	sub = tone(55, 0.6, 1.0, decay=0.18, f_end=38)
	save("railgun_shot", fade(mix(src(162260, 0.0, 2.6, hull), gain(sub, -4)), 0.001, 0.9))
	save("railgun_charge", loop(src(785400, 0.0, None, "lowpass=f=5000"), 0.12))
	# The Phalanx recording is one burst. Measured per band (low / mid / high): steady fire only
	# 0.20-1.30 s; the treble collapses at 1.35 s and the mids at 1.5 s (the gun stopping), then
	# only the echo's low boom. The loop is 0.25-1.30 s; the tail (wind-down and echo) starts at
	# 1.30 s. (History, 2026-12-08: 1.0-3.2 s was half echo, so it cut out every 2 s; 0.2-1.75 s
	# still ended with the gun winding down, so the burst seemed to restart every 1.5 s.)
	# Stitched from random slices of the steady fire into a 3 s loop, splices at the best waveform
	# match (user: "a wave sound pattern" in continuous fire: the 0.93 s crossfaded loop's
	# phasing seam / audible repetition, 2026-12-08).
	save("autocannon_loop", stitch_loop(src(163119, 0.25, 1.05, "lowpass=f=5000"), 3.0))
	save("autocannon_tail", fade(src(163119, 1.30, 2.2, "lowpass=f=5000"), 0.005, 0.7))
	launch = src(398213, 0.0, None, hull)
	save("missile_launch", fade(launch, 0.002, 0.4))
	save("interceptor_launch", fade(src(398213, 0.0, 0.9, "asetrate=%d,aresample=%d,lowpass=f=7000" % (int(SR * 1.3), SR)), 0.002, 0.3))
	save("swarm_launch", fade(src(398213, 0.0, 0.6, "asetrate=%d,aresample=%d,lowpass=f=6500" % (int(SR * 1.18), SR)), 0.002, 0.25))
	# Movement. The main drive is one recording cut three ways (user, 2026-12-08: Sanderboah's
	# "Rocket launch", 803852): its sputter and catch (0.1-0.5 s), its steady burn (0.5-14 s),
	# and a cut-off built from the burn, since the recording itself ends by receding into the
	# distance (28-63 s), not by shutting down.
	engine = "lowpass=f=3000"
	save("drive_ignite", fade(src(803852, 0.05, 1.55, engine), 0.002, 0.6))
	save("drive_loop", loop(src(803852, 2.0, 10.0, engine), 1.0))
	burn = src(803852, 13.4, 1.6, engine)
	rumble = src(803852, 13.4, 1.6, "lowpass=f=450")
	cut = []
	for i in range(len(burn)):
		t = i / SR
		k = min(1.0, max(0.0, (t - 0.08) / 0.25))  # treble goes first: full band -> rumble
		env = 1.0 if t < 0.1 else math.exp(-(t - 0.1) / 0.32)
		cut.append(((1.0 - k) * burn[i] + k * rumble[i] * 1.6) * env)
	save("drive_shutdown", fade(cut, 0.002, 0.3))
	save("rcs_puff", fade(src(131302, 0.0, 0.55, "highpass=f=300,lowpass=f=4000"), 0.003, 0.25))
	# RCS hiss while thrusters fire (continuous, 2026-12-09: the puff alone stopped after a
	# moment, like the autocannon did): the recording's steady 0.42-0.70 s stitched into 2 s, over
	# a smooth band of filtered noise (cold gas) that hides any repetition.
	hiss_rec = stitch_loop(src(131302, 0.42, 0.28, "highpass=f=300,lowpass=f=4000"), 2.0, slice_len=(0.06, 0.12))
	hiss_noise = loop(lowpass(highpass(noise(len(hiss_rec) / SR + 0.3), 700), 4500), 0.3)[: len(hiss_rec)]
	save("rcs_loop", mix(norm(hiss_rec), gain(norm(hiss_noise), -7)))
	# Orion drive pulse (2026-12-09): a nuclear charge going off behind the pusher plate, felt
	# through the shock absorbers: the mortar shot (854478, once the APS sound) pitched down to
	# 0.75x, a deep pitch-dropping thump and soft saturation; ~0.9 s, so pulses 0.5 s apart overlap.
	save("orion_pulse", orion_pulse())
	# Hits on our own hull (2026-12-09, user's pick): Johnnyfarmer's "Metal Boom" (209772), its hit
	# at 0.2 s and 1.3 s of ring; a 0.35 s cut for the autocannon's tiny hits.
	save("hit_metal", hit_metal(False))
	save("hit_metal_short", hit_metal(True))
	# A lot of damage at once (2026-12-09, user's pick): felix.blume's mast struck, recorded by a
	# contact microphone (155576): the first strike and 6.3 s of its ring, fading out.
	save("hull_stress", hull_stress())
	# Hits on our hull and explosions
	# Hits (beefier 2026-12-08, user: "less like soft chimes"): every hit is a pitch-dropping low
	# thump + a noise crunch, bigger ones layer recorded impacts, all soft-saturated. No ringing
	# partials (the light hit was a struck-plate ping).
	punch = norm(src(71274, 0.0, None, "lowpass=f=3500"))
	save("hit_light", fade(saturate(mix(thump(120, 60, 0.14, 0.035), crunch(0.09, 0.012, 3500, 0.9), gain(punch[: int(0.16 * SR)], -4)), 2.5), 0.0005, 0.06))
	save("hit_medium", fade(saturate(mix(punch, thump(85, 45, 0.4, 0.09, 1.2), crunch(0.18, 0.03, 2500, 0.6)), 2.0), 0.0005, 0.2))
	save("hit_heavy", fade(saturate(mix(norm(src(394128, 0.0, None, "lowpass=f=4000")), gain(punch, -3), thump(62, 34, 0.8, 0.18, 1.3), crunch(0.3, 0.05, 2200, 0.6)), 1.8), 0.0005, 0.4))
	save("hit_railgun", fade(saturate(mix(norm(src(855245, 0.0, 2.2, "lowpass=f=4500")), gain(punch, -2), thump(52, 28, 1.2, 0.3, 1.5), crunch(0.35, 0.06, 2000, 0.7)), 1.8), 0.0005, 0.8))
	# Ship destroyed: the user's recording (2026-12-08), uncut so the blast stays at 0.51 s
	# (Ship.CRIPPLE_TIME; later booms at 1.43 / 1.68 / 2.20 / 2.76 s, Ship.AFTERSHOCKS).
	save("ship_explosion", fade(src_file("user_ship_explosion.wav"), 0.0, 0.5))
	save("pd_pop", fade(src(149966, 0.0, 0.7, "asetrate=%d,aresample=%d" % (int(SR * 1.7), SR)), 0.001, 0.3))
	# Abilities
	save("flares_launch", fade(src(675635, 0.0, 1.3, hull), 0.002, 0.5))
	# Warnings and HUD
	# Missile alerts (2026-12-09, user: the constant warning loop was distracting): the warning
	# recording's first beep (0-0.105 s), played as a launch chirp (pitched up) and as the
	# imminent-impact beeper. The loop itself was removed.
	save("missile_beep", fade(src(882940, 0.0, 0.105), 0.002, 0.012))
	# Enemy railgun charging at us: two heavy buzzes (2026-12-09, user: too close to the missile
	# beeps, which use the same recording): the factory warning buzzer (832414) at 0.72x pitch,
	# bass lifted, saturated like before, 0.6 s each with a 0.15 s gap: ~1.4 s (the charge takes
	# 1.5 s). Until 2026-12-09 the missile warning recording made heavier; before that synthesised
	# rising pulses ("too arcade").
	save("rail_warning", rail_warning())
	save("ability_ready", fade(src(238995, 0.0, None), 0.001, 0.2), peak_db=-4.0)
	save("blip", fade(src(140773, 0.0, None), 0.001, 0.01), peak_db=-6.0)
	save("blip_heavy", blip_heavy(), peak_db=-6.0)
	save("denied", fade(lowpass(mix(tone(160, 0.08, 0.9, decay=0.03), tone(240, 0.08, 0.4, decay=0.02)), 1500), 0.001, 0.02))
	save("charge_tick", fade(tone(2200, 0.04, 0.6, decay=0.008), 0.0005, 0.01), peak_db=-8.0)
	save("ui_click", fade(mix(tone(1600, 0.03, 0.5, decay=0.006), lowpass(noise(0.01, decay=0.002), 5000)), 0.0005, 0.005), peak_db=-6.0)
	# (Victory / defeat stings removed 2026-12-08, user.)


if __name__ == "__main__":
	build()
