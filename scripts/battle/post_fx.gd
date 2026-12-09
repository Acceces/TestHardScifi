class_name PostFx
extends RefCounted
## Post-processing presets to try while playing (2026-12-09, user: "experiment with post
## processing"). F2 cycles them (Controls "post_fx"); the choice is kept for the session.
## Each preset sets the battle Environment (tonemap, colour adjustment, glow) and the
## CameraGrade overlay (chromatic aberration; grain and vignette removed 2026-12-09). docs/visual_style.md.

const PRESETS := [
	{
		"name": "Baseline",
		"desc": "The look so far: AgX, light glow, slight desaturation.",
		"tonemap": Environment.TONE_MAPPER_AGX, "exposure": 1.1,
		"contrast": 1.12, "saturation": 0.85,
		"glow": 0.6, "bloom": 0.0, "threshold": 1.2, "levels": [0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0],
		"chroma": 0.0,
	},
	{
		"name": "Clean",
		"desc": "Neutral colour, light glow.",
		"tonemap": Environment.TONE_MAPPER_AGX, "exposure": 1.0,
		"contrast": 1.0, "saturation": 1.0,
		"glow": 0.4, "bloom": 0.0, "threshold": 1.3, "levels": [0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0],
		"chroma": 0.0,
	},
	{
		"name": "Film",
		"desc": "Filmic curve, crushed colour, a touch of fringing.",
		"tonemap": Environment.TONE_MAPPER_FILMIC, "exposure": 1.2,
		"contrast": 1.2, "saturation": 0.7,
		"glow": 0.8, "bloom": 0.02, "threshold": 1.0, "levels": [0.0, 0.0, 1.0, 1.0, 1.0, 0.0, 0.0],
		"chroma": 0.0015,
	},
	{
		"name": "Long lens",
		"desc": "Telephoto news camera: wide soft halation round bright things, colour fringing.",
		"tonemap": Environment.TONE_MAPPER_AGX, "exposure": 1.15,
		"contrast": 1.1, "saturation": 0.6,
		"glow": 1.0, "bloom": 0.08, "threshold": 0.85, "levels": [0.0, 0.0, 0.5, 1.0, 1.0, 1.0, 0.6],
		"chroma": 0.003,
	},
	{
		"name": "Mono",
		"desc": "Near black and white, hard contrast; only the brightest accents keep colour.",
		"tonemap": Environment.TONE_MAPPER_AGX, "exposure": 1.1,
		"contrast": 1.35, "saturation": 0.15,
		"glow": 0.7, "bloom": 0.0, "threshold": 1.1, "levels": [0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0],
		"chroma": 0.0,
	},
	{
		"name": "Hot glow",
		"desc": "Strong bloom: tracers, drives and blasts flare out.",
		"tonemap": Environment.TONE_MAPPER_AGX, "exposure": 1.1,
		"contrast": 1.1, "saturation": 0.9,
		"glow": 1.4, "bloom": 0.2, "threshold": 0.7, "levels": [0.0, 1.0, 1.0, 1.0, 0.5, 0.0, 0.0],
		"chroma": 0.001,
	},
]

## Current preset (kept across battles and replays for the session).
static var index := 0


static func current() -> Dictionary:
	return PRESETS[index]


static func cycle(step := 1) -> Dictionary:
	index = posmod(index + step, PRESETS.size())
	return current()


static func apply(env: Environment, grade: CameraGrade) -> void:
	var p := current()
	if env:
		env.tonemap_mode = p["tonemap"]
		env.tonemap_exposure = p["exposure"]
		env.adjustment_enabled = true
		env.adjustment_contrast = p["contrast"]
		env.adjustment_saturation = p["saturation"]
		env.glow_enabled = true
		env.glow_intensity = p["glow"]
		env.glow_bloom = p["bloom"]
		env.glow_hdr_threshold = p["threshold"]
		var lv: Array = p["levels"]
		for i in lv.size():
			env.set_glow_level(i, float(lv[i]))
	if grade:
		grade.set_params(p["chroma"])
