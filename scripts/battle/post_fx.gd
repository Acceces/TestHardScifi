class_name PostFx
extends RefCounted
## Post-processing grades (docs/visual_style.md). Baseline is the empty-space skirmish look
## (user, 2026-12-09); the others are location grades for future battle environments (Jupiter
## orange, Earth blue, ...; docs/map.md). F2 cycles them (Controls "post_fx"), --post=N picks one;
## the choice is kept for the session. Each sets the battle Environment: tonemap, colour
## adjustment, glow, and an optional colour grade (per-channel curves).

const PRESETS := [
	{
		"name": "Baseline",
		"desc": "Empty space: AgX, light glow, slight desaturation.",
		"tonemap": Environment.TONE_MAPPER_AGX, "exposure": 1.1,
		"contrast": 1.12, "saturation": 0.85,
		"glow": 0.6, "bloom": 0.0, "threshold": 1.2, "levels": [0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0],
	},
	{
		"name": "Jupiter",
		"desc": "Fighting in Jupiter's glow: warm orange cast, deeper shadows, soft amber bloom.",
		"tonemap": Environment.TONE_MAPPER_AGX, "exposure": 1.05,
		"contrast": 1.15, "saturation": 0.95,
		"glow": 0.8, "bloom": 0.04, "threshold": 1.05, "levels": [0.0, 0.0, 1.0, 1.0, 1.0, 0.0, 0.0],
		# Per-channel curves at 0 / mid / 1: red lifted, blue pulled down; highlights stay warm white.
		"grade": [Color(0.0, 0.0, 0.0), Color(0.6, 0.46, 0.3), Color(1.0, 0.9, 0.76)],
	},
]

## Current preset (kept across battles and replays for the session).
static var index := 0


static func current() -> Dictionary:
	return PRESETS[index]


static func cycle(step := 1) -> Dictionary:
	index = posmod(index + step, PRESETS.size())
	return current()


static func apply(env: Environment) -> void:
	if env == null:
		return
	var p := current()
	env.tonemap_mode = p["tonemap"]
	env.tonemap_exposure = p["exposure"]
	env.adjustment_enabled = true
	env.adjustment_contrast = p["contrast"]
	env.adjustment_saturation = p["saturation"]
	env.adjustment_color_correction = _grade_texture(p["grade"]) if p.has("grade") else null
	env.glow_enabled = true
	env.glow_intensity = p["glow"]
	env.glow_bloom = p["bloom"]
	env.glow_hdr_threshold = p["threshold"]
	var lv: Array = p["levels"]
	for i in lv.size():
		env.set_glow_level(i, float(lv[i]))


## A 1D colour-correction texture: each output channel looked up by its input value, through
## the points (0, mid, 1).
static func _grade_texture(pts: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray(pts)
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t
