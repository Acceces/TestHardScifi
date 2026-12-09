class_name TechView
extends Node3D
## Technical replay mode (V in a replay, 2026-12-07; docs/replay.md): a stylized, Tacview-like
## analysis overlay. Lines drawn through everything (no depth test):
## - a range-ring grid on the horizontal plane through the fight centre, its ring spacing picked
##   from the fight's size, with spokes every 30 degrees;
## - flight paths of the last TRAIL_TIME s for every ship and every missile, sampled every
##   SAMPLE_STEP s of battle time, drawn in a frame that drifts with the fight's AVERAGE velocity
##   (smoothed over FRAME_SMOOTH s): the pair travels at km/s together, so world paths would show
##   only that drift. Not relative to the fight centre itself: with two ships, offsets from their
##   midpoint are always exact negatives of each other, so every manoeuvre looked mirrored
##   (fixed 2026-12-07);
## - drop lines from each ship to the grid plane with a foot tick;
## - a range line from the point-of-view ship to its target.
## Ship labels are drawn by BattleHUD (_draw_tech_labels).
## Drawn by its own camera into a transparent overlay with a plain environment, laid over the 3D
## view under the HUD, so the battle's post-processing (tonemap curve, Jupiter grade, glow) doesn't
## tint or bloom it (2026-12-09, user). Schematic mode's plain background is drawn there too.
## Visual only: reads the simulation, never writes it.

const SAMPLE_STEP := 0.1
const TRAIL_TIME := 40.0
const FRIENDLY := Color(0.35, 0.6, 1.0)
const HOSTILE := Color(1.0, 0.3, 0.25)
const GRID := Color(0.35, 0.75, 0.9)
const RANGE_LINE := Color(0.35, 1.0, 0.5)

var battle: Battle
## Replay view mode, cycled by V (2026-12-08, user): OFF = no overlays at all, TECHNICAL = the
## overlay below over the normal picture (default, user 2026-12-07), SCHEMATIC = the normal 3D
## visuals hidden and replaced by simple wireframe shapes on a plain background (Tacview-like),
## with the grid, trails and labels kept.
enum Mode { OFF, TECHNICAL, SCHEMATIC }
const MODE_NAMES := ["", "TECHNICAL", "SCHEMATIC"]
var mode := Mode.TECHNICAL
## Overlay drawn (technical or schematic).
var enabled: bool:
	get:
		return mode != Mode.OFF
## Render layer only this view's meshes use: schematic mode limits the camera to it.
const LAYER := 1 << 19
const SCHEMATIC_BG := Color(0.035, 0.045, 0.06)
const ROUND_COLOR := Color(0.85, 0.8, 0.65)
var _saved_cull := 0
var _vp: SubViewport
var _ocam: Camera3D
var _oenv: Environment
var _layer: CanvasLayer
var _saved_flare_strength := 1.0
var _mesh: ImmediateMesh
var _last_sample := -1.0
## Reference frame for the paths: a point moving with the fight's smoothed average velocity.
const FRAME_SMOOTH := 20.0
var _ref := Vector3.ZERO
var _ref_vel := Vector3.ZERO
var _ref_init := false
## Ship -> Array of relative positions (oldest first).
var _ship_trails: Dictionary = {}
## Projectile instance id -> {"team": int, "points": Array, "missed": bool, "alive": bool}
var _missile_trails: Dictionary = {}


func _ready() -> void:
	_mesh = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = true
	m.render_priority = 10
	mi.material_override = m
	mi.layers = LAYER
	add_child(mi)
	# Frustum culling would drop the mesh whenever its origin is off screen.
	mi.custom_aabb = AABB(Vector3(-1e7, -1e7, -1e7), Vector3(2e7, 2e7, 2e7))
	# Ungraded overlay: a SubViewport sharing the battle's world, its camera seeing only LAYER.
	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_oenv = Environment.new()
	_oenv.background_mode = Environment.BG_CLEAR_COLOR
	_oenv.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_oenv.glow_enabled = false
	_oenv.adjustment_enabled = false
	_ocam = Camera3D.new()
	_ocam.cull_mask = LAYER
	_ocam.environment = _oenv
	_vp.add_child(_ocam)
	_ocam.current = true
	_layer = CanvasLayer.new()
	_layer.layer = 0
	add_child(_layer)
	var tr := TextureRect.new()
	tr.texture = _vp.get_texture()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(tr)
	# The main (graded) camera no longer draws the overlay itself.
	if battle and battle.camera:
		battle.camera.cull_mask &= ~LAYER
	_sync_overlay()


## Overlay camera follows the battle camera; the overlay shows only while a mode is on.
func _sync_overlay() -> void:
	var on := enabled
	_layer.visible = on
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on or battle == null or battle.camera == null:
		return
	var cam := battle.camera
	_vp.size = Vector2i(get_viewport().get_visible_rect().size)
	_ocam.global_transform = cam.global_transform
	_ocam.fov = cam.fov
	_ocam.near = cam.near
	_ocam.far = cam.far


## Rewind: the trails describe the moment just left.
func reset_trails() -> void:
	_ship_trails.clear()
	_missile_trails.clear()
	_ref_init = false
	_last_sample = -1.0


func set_mode(m: int) -> void:
	var was := mode
	mode = m as Mode
	if (was == Mode.SCHEMATIC) == (mode == Mode.SCHEMATIC):
		return
	var schematic := mode == Mode.SCHEMATIC
	var cam := battle.camera
	if schematic:
		# The normal picture is hidden: the main camera draws nothing, the (ungraded) overlay
		# draws an opaque plain background instead of a transparent one.
		_saved_cull = cam.cull_mask
		cam.cull_mask = 0
		if battle.flares:
			_saved_flare_strength = battle.flares.strength
			battle.flares.strength = 0.0
	else:
		cam.cull_mask = _saved_cull
		if battle.flares:
			battle.flares.strength = _saved_flare_strength
	_vp.transparent_bg = not schematic
	_oenv.background_mode = Environment.BG_COLOR if schematic else Environment.BG_CLEAR_COLOR
	_oenv.background_color = SCHEMATIC_BG


func centre() -> Vector3:
	return battle.camera._fight_centre()


## The frame's origin now (extrapolated from the last sample).
func _ref_now() -> Vector3:
	return _ref + _ref_vel * (battle.elapsed - _last_sample)


func _avg_velocity() -> Vector3:
	var v := Vector3.ZERO
	var n := 0
	for s in battle.ships:
		if s.alive:
			v += s.velocity
			n += 1
	return v / maxf(float(n), 1.0)


func _process(_delta: float) -> void:
	_sync_overlay()
	_sample()
	_mesh.clear_surfaces()
	if not enabled or not _ref_init:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_draw_grid(centre())
	var c := _ref_now()
	for s: Ship in _ship_trails:
		if not is_instance_valid(s):
			continue
		var col := FRIENDLY if s.team == Battle.PLAYER_TEAM else HOSTILE
		_draw_trail(c, _ship_trails[s], col, 0.9)
		if s.alive:
			_draw_drop_line(c, s.global_position, col)
	for id: int in _missile_trails:
		var tr: Dictionary = _missile_trails[id]
		var col := Color(0.6, 0.6, 0.6) if tr["missed"] else (FRIENDLY if int(tr["team"]) == Battle.PLAYER_TEAM else HOSTILE)
		_draw_trail(c, tr["points"], col.lerp(Color.WHITE, 0.25), 0.55)
	var p := battle.view()
	if p.alive and p.target and p.target.alive:
		_line(p.global_position, p.target.global_position, RANGE_LINE * Color(1, 1, 1, 0.8), RANGE_LINE * Color(1, 1, 1, 0.8))
	if mode == Mode.SCHEMATIC:
		_draw_schematic()
	_mesh.surface_end()


## Records positions relative to the fight centre every SAMPLE_STEP s of battle time (so replay
## speed doesn't change trail spacing). Runs even while disabled, so turning the mode on shows
## the recent history at once.
func _sample() -> void:
	var now := battle.elapsed
	if _last_sample >= 0.0 and now - _last_sample < SAMPLE_STEP:
		return
	if not _ref_init:
		_ref = centre()
		_ref_vel = _avg_velocity()
		_ref_init = true
	elif now > _last_sample:
		var dt := now - _last_sample
		_ref += _ref_vel * dt
		_ref_vel = _ref_vel.lerp(_avg_velocity(), 1.0 - exp(-dt / FRAME_SMOOTH))
	_last_sample = now
	var c := _ref
	var keep := int(TRAIL_TIME / SAMPLE_STEP)
	for s in battle.ships:
		if not _ship_trails.has(s):
			_ship_trails[s] = []
		var pts: Array = _ship_trails[s]
		if s.alive:
			pts.append(s.global_position - c)
		elif not pts.is_empty():
			pts.pop_front()  # a dead ship's path drains away
		while pts.size() > keep:
			pts.pop_front()
	var seen := {}
	for pr in battle.projectiles:
		if not pr.alive or not pr.is_missile:
			continue
		var id := pr.get_instance_id()
		seen[id] = true
		if not _missile_trails.has(id):
			_missile_trails[id] = {"team": pr.team, "points": [], "missed": false}
		var tr: Dictionary = _missile_trails[id]
		tr["missed"] = pr.missed
		(tr["points"] as Array).append(pr.global_position - c)
	# Gone missiles: their paths drain from the tail, then go.
	for id: int in _missile_trails.keys():
		if seen.has(id):
			continue
		var pts: Array = _missile_trails[id]["points"]
		for i in 3:
			if not pts.is_empty():
				pts.pop_front()
		if pts.is_empty():
			_missile_trails.erase(id)


func _draw_trail(c: Vector3, pts: Array, col: Color, alpha: float) -> void:
	var n := pts.size()
	for i in range(1, n):
		var k0 := float(i - 1) / float(n)
		var k1 := float(i) / float(n)
		_line(c + (pts[i - 1] as Vector3), c + (pts[i] as Vector3), Color(col, alpha * k0 * k0), Color(col, alpha * k1 * k1))


## Schematic mode: every object as a simple wireframe shape, at least a few pixels across so
## it reads at any zoom (Fx.pixel_world).
func _draw_schematic() -> void:
	var cv := _avg_velocity()
	for s in battle.ships:
		var col := FRIENDLY if s.team == Battle.PLAYER_TEAM else HOSTILE
		var px := Fx.pixel_world(s.global_position)
		if not s.alive:
			# Destroyed: a grey X where it died (it keeps drifting).
			var k := px * 8.0
			var g := Color(0.6, 0.6, 0.6, 0.7)
			var bx := battle.camera.global_basis
			_line(s.global_position - (bx.x + bx.y) * k, s.global_position + (bx.x + bx.y) * k, g, g)
			_line(s.global_position - (bx.x - bx.y) * k, s.global_position + (bx.x - bx.y) * k, g, g)
			continue
		var L := maxf(s.hull.half_extents.z, px * 24.0)
		var f := s.forward()
		var r := s.global_basis.x
		var u := s.global_basis.y
		var c := s.global_position
		var nose := c + f * L
		var lt := c - f * L * 0.6 - r * L * 0.5
		var rt := c - f * L * 0.6 + r * L * 0.5
		var notch := c - f * L * 0.3
		var fin := c - f * L * 0.6 + u * L * 0.35
		for seg: Array in [[nose, lt], [nose, rt], [lt, notch], [rt, notch], [nose, fin], [fin, notch]]:
			_line(seg[0], seg[1], col, col)
		# Velocity in the fight's frame: where it is heading over the next 4 s.
		var rv := s.velocity - cv
		_line(c, c + rv * 4.0, Color(col, 0.7), Color(col, 0.0))
	for pr in battle.projectiles:
		if not pr.alive:
			continue
		var pos := pr.global_position
		var px := Fx.pixel_world(pos)
		var tcol := FRIENDLY if pr.team == Battle.PLAYER_TEAM else HOSTILE
		if pr.is_missile:
			var mc := Color(0.55, 0.55, 0.55) if pr.missed else tcol.lerp(Color.WHITE, 0.2)
			var k := px * 4.5
			var pts := [pos + Vector3(k, 0, 0), pos + Vector3(0, k, 0), pos + Vector3(-k, 0, 0), pos + Vector3(0, -k, 0)]
			for i in 4:
				_line(pts[i], pts[(i + 1) % 4], mc, mc)
			_line(pos + Vector3(0, 0, k), pos - Vector3(0, 0, k), mc, mc)
		else:
			# A short streak along its motion (relative to the fight's frame).
			var dir := (pr.velocity - cv).normalized()
			var rc := ROUND_COLOR.lerp(tcol, 0.35)
			_line(pos - dir * px * 6.0, pos, Color(rc, 0.0), Color(rc, 0.9))
	for d in battle.decoys:
		if not is_instance_valid(d) or not d.alive:
			continue
		var k := Fx.pixel_world(d.global_position) * 3.0
		var oc := Decoy.COLOR
		_line(d.global_position - Vector3(k, 0, 0), d.global_position + Vector3(k, 0, 0), oc, oc)
		_line(d.global_position - Vector3(0, k, 0), d.global_position + Vector3(0, k, 0), oc, oc)


## Ring spacing: a round number giving about four rings across the fight.
func ring_step() -> float:
	var span := battle.camera._fight_span()
	var want := maxf(span * 0.5, 500.0)
	for s: float in [500.0, 1000.0, 2000.0, 5000.0, 10000.0, 20000.0, 50000.0]:
		if s >= want:
			return s
	return 100000.0


func _draw_grid(c: Vector3) -> void:
	var step := ring_step()
	var rings := 6
	var seg := 72
	for r in range(1, rings + 1):
		var rad := step * r
		var a := 0.32 if r % 2 == 0 else 0.18
		for i in seg:
			var t0 := TAU * i / seg
			var t1 := TAU * (i + 1) / seg
			_line(c + Vector3(cos(t0), 0, sin(t0)) * rad, c + Vector3(cos(t1), 0, sin(t1)) * rad, Color(GRID, a), Color(GRID, a))
	for i in 12:
		var t := TAU * i / 12.0
		var dir := Vector3(cos(t), 0, sin(t))
		_line(c + dir * step * 0.3, c + dir * step * rings, Color(GRID, 0.14), Color(GRID, 0.05))


func _draw_drop_line(c: Vector3, pos: Vector3, col: Color) -> void:
	var foot := Vector3(pos.x, c.y, pos.z)
	_line(pos, foot, Color(col, 0.55), Color(col, 0.25))
	var r := ring_step() * 0.04
	_line(foot - Vector3(r, 0, 0), foot + Vector3(r, 0, 0), Color(col, 0.6), Color(col, 0.6))
	_line(foot - Vector3(0, 0, r), foot + Vector3(0, 0, r), Color(col, 0.6), Color(col, 0.6))


func _line(a: Vector3, b: Vector3, ca: Color, cb: Color) -> void:
	_mesh.surface_set_color(ca)
	_mesh.surface_add_vertex(a)
	_mesh.surface_set_color(cb)
	_mesh.surface_add_vertex(b)


## Tacview-style aspect of `t` as seen from `p`: the angle between t's motion relative to p and
## the line from t to p (0 = coming straight at you), the side, and its name.
static func aspect(p: Ship, t: Ship) -> String:
	var los := (p.global_position - t.global_position).normalized()
	var v := t.velocity - p.velocity
	if v.length() < 1.0:
		return "Static"
	var vn := v.normalized()
	var ang := rad_to_deg(acos(clampf(vn.dot(los), -1.0, 1.0)))
	var side := "L" if los.cross(vn).y > 0.0 else "R"
	var name := "Hot" if ang <= 35.0 else ("Flanking" if ang <= 70.0 else ("Beaming" if ang <= 110.0 else "Cold"))
	return "%03d%s %s" % [int(round(ang)), side, name]
