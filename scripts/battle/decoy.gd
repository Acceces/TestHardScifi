class_name Decoy
extends Node3D
## A decoy flare (Flares ability, docs/abilities.md): a burning magnesium pellet thrown out of
## the ship that missile seekers may take for the ship. Moved by Battle._sim_step
## (deterministic); a missile homing on it passes it and misses.
##
## Look (2026-12-07, like real flares): a small hot point with a fading trail behind it; orange,
## blooming, with a small lens flare each since 2026-12-08 (user). The trail is drawn in the frame of the ship that launched it (`base_velocity`)
## so it shows the ejection arc rather than a streak along the ship's own km/s motion.

const LIFE := 5.0
## Trail: one sample every TRAIL_STEP seconds, TRAIL_POINTS kept (~1.4 s of trail).
const TRAIL_STEP := 0.05
const TRAIL_POINTS := 28
## Pellets slow against the launch frame (burning mass loss, purely for the look of the arc).
const DRAG := 0.45
## Orange burn with bloom and a small lens flare each (2026-12-08, user; LensFlares draws the
## flares). Energy high enough for the environment glow to bloom around the point.
const COLOR := Color(1.0, 0.5, 0.12)
const GLOW_ENERGY := 7.0
const FLARE_STRENGTH := 0.28
## Distance fade (2026-12-08, user: "very distracting when viewed from longer distances"): at
## long range ~44 blooming pellets crowd into a small patch and merge into one glowing cloud. By
## metres per pixel at the pellet (Fx.pixel_world): full look closer than NEAR_PX, and towards
## FAR_PX the glow drops to FAR_ENERGY (just over the environment's 1.2 bloom threshold: a small
## halo), the point shrinks to ~1 px, the trail dims and the lens flare drops to FAR_FLARE of its
## close-up strength (user: "keep just a little bit of bloom and lens flare when zoomed out").
const NEAR_PX := 0.2
const FAR_PX := 1.0
const FAR_ENERGY := 3.5
const FAR_FLARE := 0.3
## 1 up close, 0 far away (updated every frame; LensFlares uses flare_k()).
var near_k := 1.0
var _mat: StandardMaterial3D


## Lens flare strength share: 1 up close, FAR_FLARE far away.
func flare_k() -> float:
	return lerpf(FAR_FLARE, 1.0, near_k * near_k)

var battle: Battle
var velocity := Vector3.ZERO
## The launching ship's velocity at ejection: the frame the arc and trail are drawn in.
var base_velocity := Vector3.ZERO
var alive := true
var age := 0.0
## Slow sideways drift that bends each trail (set at launch from the gameplay RNG).
var curl := Vector3.ZERO
var _glow: MeshInstance3D
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
## Trail samples: [position, sim time].
var _samples: Array = []
var _sample_t := 0.0


func setup(p_battle: Battle, pos: Vector3, vel: Vector3, p_base: Vector3, p_curl: Vector3) -> void:
	battle = p_battle
	velocity = vel
	base_velocity = p_base
	curl = p_curl
	position = pos
	_glow = MeshInstance3D.new()
	_glow.mesh = Fx.make_sphere_mesh()
	_mat = Fx.new_glow_material(COLOR, GLOW_ENERGY)  # own material: brightness fades with range
	_glow.material_override = _mat
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	_trail.material_override = m
	add_child(_trail)


func step(dt: float) -> void:
	if not alive:
		return
	age += dt
	var rel := velocity - base_velocity
	rel = rel * exp(-DRAG * dt) + curl * dt
	velocity = base_velocity + rel
	global_position += velocity * dt
	_sample_t -= dt
	if _sample_t <= 0.0:
		_sample_t = TRAIL_STEP
		_samples.append([global_position, battle.elapsed])
		if _samples.size() > TRAIL_POINTS:
			_samples.pop_front()
	if age >= LIFE:
		alive = false
		queue_free()


func _process(_delta: float) -> void:
	if not alive:
		return
	var px := Fx.pixel_world(global_position)
	var fade := clampf(LIFE - age, 0.0, 1.0)
	near_k = clampf((FAR_PX - px) / (FAR_PX - NEAR_PX), 0.0, 1.0) if px > 0.0 else 1.0
	var e := lerpf(FAR_ENERGY, GLOW_ENERGY, near_k) * fade
	_mat.albedo_color = Color(COLOR.r * e, COLOR.g * e, COLOR.b * e, 1.0)
	# A hot orange point ~3 px across up close (the bloom does the rest), ~2 px far away.
	_glow.scale = Vector3.ONE * maxf(px * lerpf(1.2, 1.6, near_k) * Fx.vrand_range(0.75, 1.15) * fade, 0.2)
	_draw_trail(fade * lerpf(0.5, 1.0, near_k))


## Fading line through the samples, each carried along with the launch frame since it was laid.
func _draw_trail(fade: float) -> void:
	_trail_mesh.clear_surfaces()
	if _samples.size() < 2:
		return
	var now := battle.elapsed
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var n := _samples.size()
	for i in n:
		var s: Array = _samples[i]
		var p: Vector3 = s[0] + base_velocity * (now - float(s[1]))
		var k := float(i) / float(n - 1)  # 0 = oldest, 1 = newest
		var a := k * k * 0.55 * fade
		_trail_mesh.surface_set_color(Color(COLOR.r * a, COLOR.g * a, COLOR.b * a, a))
		_trail_mesh.surface_add_vertex(p)
	_trail_mesh.surface_set_color(Color(COLOR, fade))
	_trail_mesh.surface_add_vertex(global_position)
	_trail_mesh.surface_end()
