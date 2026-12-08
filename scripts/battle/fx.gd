class_name Fx
extends RefCounted
## Shared materials and short-lived visual effects (flashes, beams, fragment clouds).
## Look reference: docs/visual_style.md.

static var _mat_cache: Dictionary = {}
## Randomness for purely visual things (debris, wrecks, shake, flicker, puffs). Gameplay uses the
## global RNG, seeded per battle so replays re-simulate exactly; visuals must not touch it, or a
## replay watched at another speed / camera would drift (docs/replay.md).
static var vrng := RandomNumberGenerator.new()


static func vrandf() -> float:
	return vrng.randf()


static func vrand_range(a: float, b: float) -> float:
	return vrng.randf_range(a, b)


## Random unit vector from the visual RNG.
static func vrand_unit() -> Vector3:
	var v := Vector3(vrng.randf_range(-1, 1), vrng.randf_range(-1, 1), vrng.randf_range(-1, 1))
	while v.length_squared() < 0.01 or v.length_squared() > 1.0:
		v = Vector3(vrng.randf_range(-1, 1), vrng.randf_range(-1, 1), vrng.randf_range(-1, 1))
	return v.normalized()


## FireControl.spread with the visual RNG.
static func vspread(dir: Vector3, deg: float) -> Vector3:
	if deg <= 0.0:
		return dir
	var perp := FireControl.perpendicular(dir).rotated(dir, vrng.randf() * TAU)
	return dir.rotated(perp, deg_to_rad(deg) * sqrt(vrng.randf()))
## Render layer for effects the telescope camera must not draw: its camera sits on the
## player->target line, so beams and the player's own tracers would pass right by its lens.
const LAYER_NO_TELESCOPE := 2
## The main battle camera; set by Battle. Used to keep thin effects >= ~1 px on screen.
static var camera: Camera3D
## Velocity of the observer (the player ship the camera rides with); set by Battle each frame.
## Tracer tails point along motion relative to this, i.e. how rounds actually move on screen.
static var observer_velocity := Vector3.ZERO
## Simulation time stepped this frame (Battle._process sets it, before any effect runs). Effects
## advance by it instead of the frame delta, so they move exactly with the ships: a replay plays
## recorded steps that don't line up with frames (some frames 0 steps, some 2), and effects
## moving by delta drifted against the km/s ships and snapped back ("particle effects jitter",
## fixed 2026-12-08). 0 while paused, so effects freeze with the battle.
static var frame_dt := 0.0


static var _dot: Texture2D


## A small soft round dot (white, alpha falloff) for billboarded particles.
static func dot_texture() -> Texture2D:
	if _dot == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 32
		tex.height = 32
		_dot = tex
	return _dot


## Additive billboarded soft dot (projectile heads). Cached per colour/energy.
static func dot_material(color: Color, energy := 3.0) -> StandardMaterial3D:
	var key := "dot|%s|%.2f" % [color.to_html(), energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = dot_texture()
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, 1.0)
	_mat_cache[key] = m
	return m


## World size of one screen pixel at `pos` for the main camera (1080-line reference).
static func pixel_world(pos: Vector3) -> float:
	if camera == null or not is_instance_valid(camera):
		return 0.0
	var d := camera.global_position.distance_to(pos)
	return d * 2.0 * tan(deg_to_rad(camera.fov) * 0.5) / 1080.0


## A thin effect's width on screen: at least ~1.3 px far away (but never more than 4x its
## real width), and at most ~3 px when it passes close to the camera.
static func screen_width(base: float, pos: Vector3) -> float:
	var px := pixel_world(pos)
	if px <= 0.0:
		return base
	return minf(minf(maxf(base, px * 1.3), base * 4.0), px * 3.0)


## Additive emissive material. Cached; do not modify the returned instance.
static func glow_material(color: Color, energy := 3.0) -> StandardMaterial3D:
	var key := "%s|%.2f" % [color.to_html(), energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := new_glow_material(color, energy)
	_mat_cache[key] = m
	return m


## Fresh (uncached) additive emissive material, for effects that animate it.
static func new_glow_material(color: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


## Panelled hull plating (shaders/hull_panels.gdshader), cached per colour/cell/hazard.
static func panel_material(color: Color, cell := 1.8, hazard := false) -> ShaderMaterial:
	var key := "panel|%s|%.2f|%s" % [color.to_html(), cell, hazard]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/hull_panels.gdshader")
	m.set_shader_parameter("albedo", Color(color.r, color.g, color.b))
	m.set_shader_parameter("cell", cell)
	m.set_shader_parameter("hazard", 1.0 if hazard else 0.0)
	_mat_cache[key] = m
	return m


static func hull_material(color: Color) -> StandardMaterial3D:
	var key := "hull|%s" % color.to_html()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.75
	m.metallic = 0.35
	_mat_cache[key] = m
	return m


## Places a Y-axis unit cylinder mesh so it spans from a to b.
static func beam_transform(a: Vector3, b: Vector3, width: float) -> Transform3D:
	var d := b - a
	var length := maxf(d.length(), 0.01)
	var y := d / length
	var x := FireControl.perpendicular(y)
	var z := x.cross(y)
	var basis := Basis(x * width, y * length, z * width)
	return Transform3D(basis, (a + b) * 0.5)


static func make_beam_mesh() -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 6
	cm.rings = 1
	return cm


static func make_sphere_mesh() -> SphereMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 32
	sm.rings = 16
	return sm


## A glowing object that grows and fades, then frees itself.
class FxFade extends MeshInstance3D:
	var life := 0.3
	var age := 0.0
	var grow := 1.0
	var base_scale := Vector3.ONE
	var base_color := Color.WHITE
	var mat: StandardMaterial3D
	var light: OmniLight3D
	var light_energy := 0.0
	## Moves with what spawned it (a ship's muzzle), so flashes aren't left behind at speed.
	var velocity := Vector3.ZERO

	func _process(_delta: float) -> void:
		var delta := Fx.frame_dt
		age += delta
		global_position += velocity * delta
		var k := clampf(age / life, 0.0, 1.0)
		var fade := (1.0 - k) * (1.0 - k)
		if mat:
			mat.albedo_color = Color(base_color.r * fade, base_color.g * fade, base_color.b * fade, 1.0)
		var b := transform.basis.orthonormalized()
		transform.basis = Basis(b.x * base_scale.x * (1.0 + grow * k), b.y * base_scale.y * (1.0 + grow * k), b.z * base_scale.z * (1.0 + grow * k))
		if light:
			light.light_energy = light_energy * fade
		if age >= life:
			queue_free()


## A cloud of tiny glints or sparks (one MultiMesh). Particles stream from `center` along
## `dir` inside a cone (dir = ZERO: all directions), inherit `base_vel`, twinkle (glints) and
## fade out. Used for impact fragments, intercepts, flak bursts, muzzle sparks and wrecks.
class Debris extends MultiMeshInstance3D:
	var twinkle := true
	var _pos := PackedVector3Array()
	var _vel := PackedVector3Array()
	var _life := PackedFloat32Array()
	var _phase := PackedFloat32Array()
	var _age := 0.0
	var _max_life := 0.0
	var _color := Color.WHITE
	var _size := 0.2

	func setup(center: Vector3, base_vel: Vector3, dir: Vector3, n: int, speed: Vector2, cone_deg: float,
			life: Vector2, color: Color, energy: float, size: float) -> void:
		_color = Color(color.r * energy, color.g * energy, color.b * energy)
		_size = size
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = Fx.dot_texture()
		quad.material = mat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = n
		multimesh = mm
		var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.ZERO
		for i in n:
			var v: Vector3
			if d == Vector3.ZERO:
				v = Fx.vrand_unit()
			else:
				v = Fx.vspread(d, cone_deg)
			_pos.append(center)
			_vel.append(base_vel + v * Fx.vrand_range(speed.x, speed.y))
			var l := Fx.vrand_range(life.x, life.y)
			_life.append(l)
			_max_life = maxf(_max_life, l)
			_phase.append(Fx.vrandf() * TAU)

	func _process(_delta: float) -> void:
		var delta := Fx.frame_dt
		_age += delta
		if _age >= _max_life:
			queue_free()
			return
		var mm := multimesh
		for i in _pos.size():
			_pos[i] += _vel[i] * delta
			var k := 1.0 - _age / _life[i]
			if k <= 0.0:
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), _pos[i]))
				continue
			var tw := 1.0
			if twinkle:
				# Tumbling fragments catch the sun: sharp, irregular sparkle.
				tw = 0.25 + 0.75 * pow(absf(sin(_age * 11.0 + _phase[i])), 6.0)
			# Each glint ~2 px on screen whatever its depth (never bigger than 3 px up close).
			var px := Fx.pixel_world(_pos[i])
			var s := minf(maxf(_size, px * 2.2), px * 3.0) if px > 0.0 else _size
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), _pos[i]))
			mm.set_instance_color(i, Color(_color.r * k * tw, _color.g * k * tw, _color.b * k * tw, 1.0))
