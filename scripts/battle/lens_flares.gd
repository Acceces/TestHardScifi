class_name LensFlares
extends CanvasLayer
## Screen-space lens flares for the long-lens camera look: drawn additively above the 3D
## view and below the HUD. See docs/camera.md.
##
## Sources each frame:
##   - the sun (from the battle's DirectionalLight3D), occluded by ship hulls
##   - every burning drive plume, strongest when the plume points at the camera
##   - transient sources added by Battle.add_flare (explosions, railgun discharges)
## Elements per source: a soft core glow, a long horizontal anamorphic streak (blue-tinted),
## and, for strong sources, ghost reflections along the line through the screen centre.

const STREAK_TINT := Color(0.55, 0.72, 1.0)
## "spikes": soft glow + four-point diffraction spikes (the reference look, default).
## "anamorphic": glow + long horizontal streak + ghost reflections.
var style := "spikes"
## Overall brightness; 0 disables flares.
var strength := 1.0
var battle: Battle

var _canvas: Control
var _glow: Texture2D
var _ring: Texture2D
var _transients: Array = []  # [{pos, color, strength, life, age}]
var _sun_vis := 0.0
var _sources: Array = []  # rebuilt each frame: [{screen, color, strength, ghosts}]


func _ready() -> void:
	layer = 0
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_canvas.material = mat
	add_child(_canvas)
	_canvas.draw.connect(_draw_flares)
	_glow = _radial([[0.0, 1.0], [0.15, 0.45], [0.45, 0.08], [1.0, 0.0]])
	_ring = _radial([[0.0, 0.0], [0.72, 0.0], [0.86, 0.5], [0.94, 0.0], [1.0, 0.0]])


func add_transient(pos: Vector3, color: Color, s: float, life: float, vel := Vector3.ZERO) -> void:
	_transients.append({"pos": pos, "color": color, "strength": s, "life": life, "age": 0.0, "vel": vel})


func _process(delta: float) -> void:
	_sources.clear()
	if strength <= 0.0 or battle == null or battle.camera == null:
		_canvas.queue_redraw()
		return
	var cam := battle.camera
	var vs := _canvas.size
	var center := vs * 0.5

	# Sun: on screen and not behind a hull.
	if battle.sun:
		var dir := battle.sun.global_basis.z.normalized()
		var world := cam.global_position + dir * 50000.0
		var on_screen := not cam.is_position_behind(world)
		var sp := Vector2.ZERO
		if on_screen:
			sp = cam.unproject_position(world)
			on_screen = Rect2(Vector2.ZERO, vs).grow(200).has_point(sp)
		var target := 0.0
		if on_screen:
			target = 1.0
			var far := cam.global_position + dir * 20000.0
			for s in battle.ships:
				if s.alive and s.segment_hit_t(cam.global_position, far) >= 0.0:
					target = 0.0
					break
		_sun_vis = move_toward(_sun_vis, target, delta / 0.12)
		if _sun_vis > 0.0 and on_screen:
			# Fades as the sun nears the frame edge.
			var edge := clampf(1.0 - (sp - center).length() / (vs.length() * 0.6), 0.0, 1.0)
			_sources.append({"screen": sp, "color": battle.sun.light_color, "strength": 2.2 * _sun_vis * (0.4 + 0.6 * edge), "ghosts": true})

	# Drive plumes.
	for s in battle.ships:
		if not s.alive or s.drive_throttle <= 0.02:
			continue
		for n: Vector3 in s.hull.drive_nozzles:
			var world := s.global_transform * (n + Vector3(0, 0, 3.0 * s.hull.drive_scale))
			if cam.is_position_behind(world):
				continue
			var sp := cam.unproject_position(world)
			if not Rect2(Vector2.ZERO, vs).grow(100).has_point(sp):
				continue
			var to_cam := (cam.global_position - world).normalized()
			var facing := maxf(s.global_basis.z.dot(to_cam), 0.0)  # plume points along +Z
			# Apparent size: far ships flare less.
			var tip: Variant = null
			var tip_world := world + s.global_basis.x * 6.0 * s.hull.drive_scale
			if not cam.is_position_behind(tip_world):
				tip = cam.unproject_position(tip_world)
			var px := (tip as Vector2).distance_to(sp) if tip != null else 0.0
			var size_k := clampf(px / 12.0, 0.15, 1.0)
			var k := s.drive_throttle * (0.25 + 0.75 * pow(facing, 3.0)) * size_k * s.hull.drive_scale
			if k > 0.03:
				_sources.append({"screen": sp, "color": s.hull.drive_color, "strength": minf(k, 1.3), "ghosts": facing > 0.85 and k > 0.6})

	# Missile motors (small, while burning) and rounds whose weapon asks for an in-flight flare
	# (WeaponDef.tracer_flare: the railgun's blue slug).
	for pr in battle.projectiles:
		if not pr.alive:
			continue
		if not pr.is_missile:
			if pr.def.tracer_flare > 0.0 and not cam.is_position_behind(pr.global_position):
				var rp := cam.unproject_position(pr.global_position)
				if Rect2(Vector2.ZERO, vs).grow(50).has_point(rp):
					_sources.append({"screen": rp, "color": pr.def.tracer_color, "strength": pr.def.tracer_flare, "ghosts": false})
			continue
		if not pr.thrusting:
			continue
		if cam.is_position_behind(pr.global_position):
			continue
		var mp := cam.unproject_position(pr.global_position)
		if Rect2(Vector2.ZERO, vs).has_point(mp):
			_sources.append({"screen": mp, "color": pr.def.tracer_color, "strength": 0.22, "ghosts": false})

	# Decoy flares: a small orange flare each, flickering, fading out with the pellet.
	for d in battle.decoys:
		if not is_instance_valid(d) or not d.alive or cam.is_position_behind(d.global_position):
			continue
		var dp := cam.unproject_position(d.global_position)
		if Rect2(Vector2.ZERO, vs).grow(50).has_point(dp):
			var fade := clampf(Decoy.LIFE - d.age, 0.0, 1.0)
			_sources.append({"screen": dp, "color": Decoy.COLOR, "strength": Decoy.FLARE_STRENGTH * fade * d.flare_k() * Fx.vrand_range(0.7, 1.1), "ghosts": false})

	# Transients (explosions, railgun shots).
	for i in range(_transients.size() - 1, -1, -1):
		var t: Dictionary = _transients[i]
		t["age"] = float(t["age"]) + Fx.frame_dt
		var life: float = t["life"]
		if float(t["age"]) >= life:
			_transients.remove_at(i)
			continue
		t["pos"] = (t["pos"] as Vector3) + (t["vel"] as Vector3) * Fx.frame_dt
		var pos: Vector3 = t["pos"]
		if cam.is_position_behind(pos):
			continue
		var sp := cam.unproject_position(pos)
		if not Rect2(Vector2.ZERO, vs).grow(100).has_point(sp):
			continue
		var fade := 1.0 - float(t["age"]) / life
		_sources.append({"screen": sp, "color": t["color"], "strength": float(t["strength"]) * fade * fade, "ghosts": float(t["strength"]) > 0.8})
	_canvas.queue_redraw()


func _draw_flares() -> void:
	var vs := _canvas.size
	var center := vs * 0.5
	var unit := vs.y / 1080.0
	for src: Dictionary in _sources:
		var p: Vector2 = src["screen"]
		var c: Color = src["color"]
		var k: float = float(src["strength"]) * strength
		# Core glow.
		var g := 70.0 * k * unit
		_canvas.draw_texture_rect(_glow, Rect2(p - Vector2(g, g), Vector2(g, g) * 2.0), false, Color(c.r, c.g, c.b, 0.55 * minf(k, 1.0)))
		if style == "spikes":
			_draw_spikes(p, c, k, unit)
			continue
		# Anamorphic streak: a very wide, very thin glow.
		var sw := 520.0 * k * unit
		var sh := 5.0 * unit * (0.6 + 0.4 * k)
		var sc := STREAK_TINT.lerp(c, 0.25)
		_canvas.draw_texture_rect(_glow, Rect2(p - Vector2(sw, sh), Vector2(sw, sh) * 2.0), false, Color(sc.r, sc.g, sc.b, 0.5 * minf(k, 1.0)))
		_canvas.draw_texture_rect(_glow, Rect2(p - Vector2(sw * 0.35, sh * 0.5), Vector2(sw * 0.35, sh * 0.5) * 2.0), false, Color(1, 1, 1, 0.35 * minf(k, 1.0)))
		if not src["ghosts"]:
			continue
		# Ghosts: reflections mirrored through the screen centre.
		var axis := center - p
		var ghosts := [[0.55, 18.0, _glow, 0.12], [1.25, 40.0, _ring, 0.16], [1.6, 12.0, _glow, 0.14], [2.1, 70.0, _ring, 0.10]]
		for gh: Array in ghosts:
			var gp: Vector2 = p + axis * float(gh[0])
			var r := float(gh[1]) * unit * (0.6 + 0.4 * minf(k, 1.5))
			var gc := c.lerp(STREAK_TINT, 0.5)
			_canvas.draw_texture_rect(gh[2], Rect2(gp - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(gc.r, gc.g, gc.b, float(gh[3]) * minf(k, 1.0)))


## Four-point diffraction spikes (plus faint diagonals for strong sources), drawn as
## long thin glows rotated about the source.
func _draw_spikes(p: Vector2, c: Color, k: float, unit: float) -> void:
	var a := minf(k, 1.0)
	var len := 110.0 * k * unit
	var th := 1.6 * unit
	var col := Color(c.r, c.g, c.b, 0.45 * a)
	for ang: float in [0.0, PI * 0.5]:
		_canvas.draw_set_transform(p, ang)
		_canvas.draw_texture_rect(_glow, Rect2(Vector2(-len, -th), Vector2(len, th) * 2.0), false, col)
	if k > 0.8:
		var dl := len * 0.45
		var dcol := Color(c.r, c.g, c.b, 0.18 * a)
		for ang: float in [PI * 0.25, PI * 0.75]:
			_canvas.draw_set_transform(p, ang)
			_canvas.draw_texture_rect(_glow, Rect2(Vector2(-dl, -th), Vector2(dl, th) * 2.0), false, dcol)
	_canvas.draw_set_transform(Vector2.ZERO, 0.0)


## A white radial texture whose alpha follows `stops` ([[offset, alpha], ...]).
static func _radial(stops: Array) -> Texture2D:
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for st: Array in stops:
		offsets.append(float(st[0]))
		colors.append(Color(1, 1, 1, float(st[1])))
	var grad := Gradient.new()
	grad.offsets = offsets
	grad.colors = colors
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	return tex
