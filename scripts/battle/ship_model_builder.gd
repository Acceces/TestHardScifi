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
##   segments  cylinder sides (default 16; 8 = octagonal armour section, flats need rot z 22.5)
##   scale  extra ship-frame scale (Vector3), e.g. squash an octagon into a chamfered box
##   hazard true = diagonal warning stripes (orange on near-black)
##   metal  true = smooth bare metal (drive bells, muzzles) instead of panelled plating
##   cell   panel size in metres for the plating (default 1.8)
##   open   true = cylinder without end caps, drawn double-sided (hollow drive bells)
##   shape "text": a hull marking (Label3D). text, size.x = height in metres, color, pos, rot.
## Plain parts use the panelled plating shader (shaders/hull_panels.gdshader, 2026-12-06).

const PLAYER_ACCENT := Color(0.25, 0.5, 0.85)
const ENEMY_ACCENT := Color(0.8, 0.25, 0.18)


static func build(hull: HullDef, team: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var radiators: Array[MeshInstance3D] = []
	var accent := PLAYER_ACCENT if team == 0 else ENEMY_ACCENT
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


## Adds a small model of weapon `w` on hardpoint `hp` to `root` (as plain MeshInstance3D
## parts, so wrecks break them off like any hull part). Used by the battle Ship and the
## loadout viewer, so swapping a weapon visibly changes the ship. Returns the parts added.
## Shapes: autocannon twin barrels, flak one fat gun, laser a rod with a glowing lens,
## missile/interceptor cells a hatched box, spinal railgun two rails with a glow strip.
static func add_weapon_module(root: Node3D, hp: Dictionary, w: WeaponDef) -> Array[MeshInstance3D]:
	var parts: Array[MeshInstance3D] = []
	if w == null:
		return parts
	var pos: Vector3 = hp.get("pos", Vector3.ZERO)
	var axis: Vector3 = (hp.get("axis", Vector3.UP) as Vector3).normalized()
	var metal := Fx.hull_material(Color(0.42, 0.43, 0.46))
	var dark := Fx.hull_material(Color(0.2, 0.2, 0.22))
	var glow := Fx.glow_material(w.tracer_color, 2.5)
	var mtype := String(hp.get("type", "turret"))
	# The module follows the weapon (missiles = cells on any mount), sized by module size:
	# guns by their own size, missiles by the hardpoint's.
	if w.is_missile():
		mtype = "launcher"
	elif mtype == "launcher" or mtype == "spinal":
		mtype = "spinal" if w.charge_time > 0.0 and mtype == "spinal" else "turret"
	var k: float = [0.8, 1.0, 1.3, 1.6][WeaponDef.hp_size(hp) if w.is_missile() else int(w.size)]
	# Local frame: up = mount axis, fwd = toward the nose (or along the axis for spinal).
	var up := axis
	var fwd := Vector3.FORWARD
	if absf(up.dot(fwd)) > 0.9:
		fwd = up
		up = Vector3.UP
	var right := fwd.cross(up).normalized()
	var frame := Basis(right, up, -fwd)  # columns: x = right, y = up, z = back
	var at := func(local: Vector3) -> Vector3: return pos + frame * (local * k)
	var fk := Basis.from_scale(Vector3.ONE * k)
	if mtype == "spinal" and w.charge_time > 0.0:
		for sx: float in [-0.9, 0.9]:
			parts.append(_part(root, BoxMesh.new(), Vector3(0.35, 0.7, 9.0), Transform3D(frame * fk, at.call(Vector3(sx, 0, 3.5))), metal))
		parts.append(_part(root, BoxMesh.new(), Vector3(0.5, 0.25, 8.0), Transform3D(frame * fk, at.call(Vector3(0, 0, 3.0))), glow))
		return parts
	if mtype == "launcher":
		parts.append(_part(root, BoxMesh.new(), Vector3(4.8, 0.7, 4.8), Transform3D(frame * fk, at.call(Vector3(0, 0.2, 0))), metal))
		for cx: float in [-1.15, 1.15]:
			for cz: float in [-1.15, 1.15]:
				parts.append(_part(root, BoxMesh.new(), Vector3(1.8, 0.12, 1.8), Transform3D(frame * fk, at.call(Vector3(cx, 0.6, cz))), dark))
		parts.append(_part(root, BoxMesh.new(), Vector3(4.0, 0.1, 0.2), Transform3D(frame * fk, at.call(Vector3(0, 0.62, 0))), glow))
		return parts
	# Turrets: a pedestal reaching down into the hull (hardpoints sit 1-1.5 m above the
	# surface; hulls have no built-in turret shapes since 2026-12-06), a ring, then the gun
	# along fwd (local -Z).
	var ring := Basis(frame.x, frame.y, frame.z)
	parts.append(_part(root, _cyl(1.1, 1.3, 3.0), Vector3.ONE, Transform3D(ring * fk, at.call(Vector3(0, -0.8, 0))), metal))
	parts.append(_part(root, _cyl(1.5, 1.7, 0.6), Vector3.ONE, Transform3D(ring * fk, at.call(Vector3(0, 0.9, 0))), dark))
	match w.kind:
		WeaponDef.Kind.LASER:
			var rod := frame * Basis(Vector3.RIGHT, PI * 0.5)
			parts.append(_part(root, _cyl(0.3, 0.3, 5.0), Vector3.ONE, Transform3D(rod * fk, at.call(Vector3(0, 1.5, -2.2))), metal))
			var lens := _part(root, SphereMesh.new(), Vector3.ONE * 0.55, Transform3D(frame * fk, at.call(Vector3(0, 1.5, -4.8))), glow)
			(lens.mesh as SphereMesh).radius = 1.0
			(lens.mesh as SphereMesh).height = 2.0
			parts.append(lens)
		WeaponDef.Kind.FLAK:
			var rod := frame * Basis(Vector3.RIGHT, PI * 0.5)
			parts.append(_part(root, BoxMesh.new(), Vector3(2.2, 1.3, 2.6), Transform3D(frame * fk, at.call(Vector3(0, 1.6, 0))), metal))
			parts.append(_part(root, _cyl(0.55, 0.55, 4.0), Vector3.ONE, Transform3D(rod * fk, at.call(Vector3(0, 1.6, -3.0))), metal))
			parts.append(_part(root, _cyl(0.75, 0.75, 0.7), Vector3.ONE, Transform3D(rod * fk, at.call(Vector3(0, 1.6, -5.0))), dark))
		_:
			parts.append(_part(root, BoxMesh.new(), Vector3(2.0, 1.0, 2.2), Transform3D(frame * fk, at.call(Vector3(0, 1.5, 0))), metal))
			for sx: float in [-0.45, 0.45]:
				parts.append(_part(root, BoxMesh.new(), Vector3(0.28, 0.28, 4.5), Transform3D(frame * fk, at.call(Vector3(sx, 1.5, -3.2))), dark))
	return parts


static func _cyl(r_top: float, r_bottom: float, h: float) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = 16
	return cm


static func _part(root: Node3D, mesh: Mesh, size: Vector3, xf: Transform3D, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if mesh is BoxMesh:
		(mesh as BoxMesh).size = size
		mi.transform = xf
	else:
		mi.transform = Transform3D(xf.basis * Basis.from_scale(size), xf.origin)
	mi.mesh = mesh
	mi.material_override = mat
	if mat == null or (mat is StandardMaterial3D and (mat as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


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
