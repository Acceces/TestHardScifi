class_name Fx
extends RefCounted
## Shared materials and short-lived visual effects (flashes, beams, explosions).

static var _mat_cache: Dictionary = {}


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
	sm.radial_segments = 12
	sm.rings = 6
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

	func _process(delta: float) -> void:
		age += delta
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
