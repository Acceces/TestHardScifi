class_name Asteroid
extends Node3D
## A large procedural asteroid (skirmish terrain, 2026-12-06). The mesh is a subdivided
## icosphere pushed in and out by layered noise, with bowl-and-rim craters, squashed into a
## potato shape. The same surface function drives collisions, so what you see is what blocks:
## rounds, missiles and laser beams stop on it, ships can't pass through (they scrape off with
## damage above a gentle touch). Turns very slowly. See docs/combat.md "Asteroid".

## Render layer lit by the asteroid-only fill light (Battle adds it): the night side is a dim
## silhouette instead of black-on-black. Ships are not on this layer.
const FILL_LAYER := 1 << 12

## Mean radius before the shape scale, metres.
var radius := 1800.0
## Potato shape: per-axis scale applied after the noise.
var shape_scale := Vector3(1.35, 0.9, 1.05)
var spin := Vector3(0.1, 1.0, 0.25).normalized() * 0.004   # rad/s
var seed_value := 7

var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _craters: Array = []      # [unit dir, angular radius (rad), depth fraction]
var _bound := 0.0             # bounding sphere radius (world)


func setup(p_radius: float, p_seed: int) -> void:
	radius = p_radius
	seed_value = p_seed


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_noise.seed = seed_value
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.1
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 4
	_detail.seed = seed_value + 1
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail.frequency = 9.0
	_detail.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_detail.fractal_octaves = 3
	for i in 28:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var size := pow(rng.randf(), 2.2) * 0.45 + 0.05
		_craters.append([d, size, rng.randf_range(0.03, 0.07) * (0.5 + size * 2.0)])
	_bound = radius * 1.35 * maxf(shape_scale.x, maxf(shape_scale.y, shape_scale.z))
	var mi := MeshInstance3D.new()
	mi.mesh = _build_mesh(5)
	mi.material_override = _material()
	# The sun's shadow map is far too coarse at kilometre scale (jagged black blotches), so the
	# rock is shaded by its normals only.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1 | FILL_LAYER
	add_child(mi)


func _process(delta: float) -> void:
	if get_parent() and get_parent().get("paused"):
		return
	if spin.length_squared() > 0.0:
		basis = Basis(spin.normalized(), spin.length() * delta) * basis


## Surface height multiplier along unit direction `d` (unscaled space): noise + craters.
func _height(d: Vector3) -> float:
	var h := 1.0 + 0.16 * _noise.get_noise_3dv(d) + 0.05 * _detail.get_noise_3dv(d)
	for c: Array in _craters:
		var ang := acos(clampf(d.dot(c[0]), -1.0, 1.0))
		var r: float = c[1]
		if ang < r * 1.4:
			var x := ang / r
			# Bowl inside, a raised rim just outside, fading out.
			if x < 1.0:
				h -= float(c[2]) * (1.0 - x * x)
			else:
				h += float(c[2]) * 0.35 * (1.0 - (x - 1.0) / 0.4)
	return h


## Is world point `p` inside the rock (with `margin` metres of padding)?
func contains(p: Vector3, margin := 0.0) -> bool:
	var l := global_transform.affine_inverse() * p
	if l.length() > _bound + margin:
		return false
	var q := l / shape_scale
	var ql := q.length()
	if ql < 0.001:
		return true
	return ql < radius * _height(q / ql) + margin / minf(shape_scale.x, minf(shape_scale.y, shape_scale.z))


## First point where segment a->b enters the rock, as a fraction 0..1, or -1.
func segment_hit_t(a: Vector3, b: Vector3, margin := 0.0) -> float:
	var c := global_position
	var ab := b - a
	var len2 := ab.length_squared()
	# Quick reject against the bounding sphere.
	var t0 := 0.0 if len2 < 0.0001 else clampf((c - a).dot(ab) / len2, 0.0, 1.0)
	if (a + ab * t0).distance_to(c) > _bound + margin:
		return -1.0
	var steps := maxi(int(sqrt(len2) / (radius * 0.02)), 2)
	if contains(a, margin):
		return 0.0
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		if contains(a + ab * t, margin):
			# Refine between the last outside and this inside sample.
			var lo := float(i - 1) / float(steps)
			var hi := t
			for _k in 5:
				var mid := (lo + hi) * 0.5
				if contains(a + ab * mid, margin):
					hi = mid
				else:
					lo = mid
			return hi
	return -1.0


## Bounding radius (world), for HUD framing.
func bound_radius() -> float:
	return _bound


## Rough distance from `p` to the surface (centre distance minus the mean radius).
func surface_distance(p: Vector3) -> float:
	var mean := radius * (shape_scale.x + shape_scale.y + shape_scale.z) / 3.0
	return maxf(p.distance_to(global_position) - mean, 0.0)


## Outward surface normal-ish direction at world point `p` (from the centre).
func outward(p: Vector3) -> Vector3:
	return (p - global_position).normalized()


func _build_mesh(subdiv: int) -> ArrayMesh:
	# Icosphere.
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i in verts.size():
		verts[i] = verts[i].normalized()
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
		[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for _s in subdiv:
		var cache := {}
		var nf: Array = []
		for f: Array in faces:
			var m := []
			for e in 3:
				var i0: int = f[e]
				var i1: int = f[(e + 1) % 3]
				var key := Vector2i(mini(i0, i1), maxi(i0, i1))
				if not cache.has(key):
					cache[key] = verts.size()
					verts.append((verts[i0] + verts[i1]).normalized())
				m.append(cache[key])
			nf.append([f[0], m[0], m[2]])
			nf.append([f[1], m[1], m[0]])
			nf.append([f[2], m[2], m[1]])
			nf.append([m[0], m[1], m[2]])
		faces = nf
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in verts:
		st.set_uv(Vector2(atan2(v.z, v.x) / TAU + 0.5, v.y * 0.5 + 0.5))
		st.add_vertex(v * radius * _height(v) * shape_scale)
	for f: Array in faces:
		# Godot front faces are clockwise.
		st.add_index(f[0])
		st.add_index(f[2])
		st.add_index(f[1])
	st.generate_normals()
	return st.commit()


func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.192, 0.185)  # dark, asteroid-like; keeps the HUD readable over it
	m.roughness = 1.0
	m.metallic = 0.0
	# Fine rock detail: triplanar noise for colour and bumps (the shape noise only goes so far).
	var tex := NoiseTexture2D.new()
	tex.seamless = true
	tex.width = 512
	tex.height = 512
	var n := FastNoiseLite.new()
	n.seed = seed_value + 3
	n.frequency = 0.035
	n.fractal_octaves = 5
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	tex.noise = n
	tex.color_ramp = Gradient.new()
	tex.color_ramp.set_color(0, Color(0.78, 0.77, 0.75))
	tex.color_ramp.set_color(1, Color(1.0, 1.0, 1.0))
	m.albedo_texture = tex
	var nt := NoiseTexture2D.new()
	nt.seamless = true
	nt.width = 512
	nt.height = 512
	nt.as_normal_map = true
	nt.bump_strength = 10.0
	nt.noise = n
	m.normal_enabled = true
	m.normal_texture = nt
	m.normal_scale = 1.0
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * (1.0 / 90.0)
	return m
