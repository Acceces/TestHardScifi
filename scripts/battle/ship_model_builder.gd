class_name ShipModelBuilder
extends RefCounted
## Builds placeholder ship models from the primitive parts listed in HullDef.model_parts.
##
## Part dictionary keys:
##   shape  "box" | "cylinder" | "sphere"
##   size   box: full size. cylinder: x = front radius, y = back radius, z = length (along Z).
##          sphere: radii (ellipsoid).
##   pos    local position (Vector3)          rot  local rotation in degrees (Vector3)
##   color  hull colour (Color)                accent  true = use the team colour instead
##   emit   glow energy (> 0 makes it a light strip, e.g. bridge windows)
##   tag    "radiator" = glows with ship heat (see Ship._update_visuals)

const PLAYER_ACCENT := Color(0.25, 0.5, 0.85)
const ENEMY_ACCENT := Color(0.8, 0.25, 0.18)


static func build(hull: HullDef, team: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var radiators: Array[MeshInstance3D] = []
	var accent := PLAYER_ACCENT if team == 0 else ENEMY_ACCENT
	for part: Dictionary in hull.model_parts:
		var mi := MeshInstance3D.new()
		var size: Vector3 = part.get("size", Vector3.ONE)
		var extra := Basis.IDENTITY
		var shape: String = part.get("shape", "box")
		match shape:
			"cylinder":
				var cm := CylinderMesh.new()
				cm.bottom_radius = size.x
				cm.top_radius = size.y
				cm.height = size.z
				cm.radial_segments = 16
				mi.mesh = cm
				extra = Basis(Vector3.RIGHT, PI * 0.5)
			"sphere":
				var sm := SphereMesh.new()
				sm.radius = 1.0
				sm.height = 2.0
				mi.mesh = sm
				extra = Basis.from_scale(size)
			_:
				var bm := BoxMesh.new()
				bm.size = size
				mi.mesh = bm
		var rot: Vector3 = part.get("rot", Vector3.ZERO)
		var basis := Basis.from_euler(rot * (PI / 180.0)) * extra
		mi.transform = Transform3D(basis, part.get("pos", Vector3.ZERO))
		# Hulls read near-white under the hard key light (docs/visual_style.md).
		var color: Color = part.get("color", Color(0.8, 0.8, 0.78))
		if part.get("accent", false):
			color = accent
		var emit: float = part.get("emit", 0.0)
		if emit > 0.0:
			mi.material_override = Fx.glow_material(color, emit)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif part.get("tag", "") == "radiator":
			var m := StandardMaterial3D.new()
			# Dark panels so the red heat glow, not the sunlit surface, is what reads.
			m.albedo_color = color.darkened(0.6)
			m.roughness = 0.5
			m.metallic = 0.2
			m.emission_enabled = true
			m.emission = Color(1.0, 0.08, 0.04)
			m.emission_energy_multiplier = 0.0
			mi.material_override = m
			radiators.append(mi)
		else:
			mi.material_override = Fx.hull_material(color)
		root.add_child(mi)
	root.set_meta("radiators", radiators)
	return root
