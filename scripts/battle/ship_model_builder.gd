class_name ShipModelBuilder
extends RefCounted
## Builds placeholder ship models from the primitive parts listed in HullDef.model_parts.
##
## Part dictionary keys:
##   shape  "box" | "cylinder" | "sphere"
##   size   box: full size. cylinder: x = front radius, y = back radius, z = length (along Z).
##          sphere: radii (ellipsoid).
##   pos    local position (Vector3)          rot  local rotation in degrees (Vector3)
##   color  hull colour (Color). There is no team colouring (removed 2026-12-06).
##   emit   glow energy (> 0 makes it a light strip, e.g. bridge windows)
##   tag    "radiator" = glows with ship heat (see Ship._update_visuals)
##   segments  cylinder sides (default 16; 8 = octagonal armour section, flats need rot z 22.5)
##   scale  extra ship-frame scale (Vector3), e.g. squash an octagon into a chamfered box
##   hazard true = diagonal warning stripes (orange on near-black)
##   metal  true = smooth bare metal (drive bells, muzzles) instead of panelled plating
##   cell   panel size in metres for the plating (default 1.8)
##   open   true = cylinder without end caps, drawn double-sided (hollow drive bells)
##   shape "text": a hull marking (Label3D). text, size.x = height in metres, color, pos, rot.
## Plain parts use the panelled plating shader (shaders/hull_panels.gdshader, 2026-12-06).



static func build(hull: HullDef, _team: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var radiators: Array[MeshInstance3D] = []
	for part: Dictionary in hull.model_parts:
		if String(part.get("shape", "")) == "text":
			root.add_child(_marking(part))
			continue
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
				cm.radial_segments = int(part.get("segments", 16))
				cm.rings = 1
				if part.get("open", false):
					cm.cap_top = false
					cm.cap_bottom = false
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
		var basis := Basis.from_scale(part.get("scale", Vector3.ONE)) * Basis.from_euler(rot * (PI / 180.0)) * extra
		mi.transform = Transform3D(basis, part.get("pos", Vector3.ZERO))
		# Hulls read near-white under the hard key light (docs/visual_style.md).
		var color: Color = part.get("color", Color(0.8, 0.8, 0.78))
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
		elif part.get("metal", false):
			var m := StandardMaterial3D.new()
			m.albedo_color = color
			m.metallic = 0.85
			m.roughness = 0.32
			if part.get("open", false):
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = m
		else:
			mi.material_override = Fx.panel_material(color, float(part.get("cell", 1.8)), bool(part.get("hazard", false)))
		root.add_child(mi)
	root.set_meta("radiators", radiators)
	return root


static func _marking(part: Dictionary) -> Label3D:
	var l := Label3D.new()
	l.text = String(part.get("text", ""))
	l.font = UiStyle.caps_font()
	l.font_size = 64
	l.outline_size = 0
	var h: float = (part.get("size", Vector3.ONE) as Vector3).x
	l.pixel_size = h / 64.0
	l.modulate = part.get("color", Color(0.95, 0.42, 0.1))
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	var rot: Vector3 = part.get("rot", Vector3.ZERO)
	l.transform = Transform3D(Basis.from_euler(rot * (PI / 180.0)), part.get("pos", Vector3.ZERO))
	return l
