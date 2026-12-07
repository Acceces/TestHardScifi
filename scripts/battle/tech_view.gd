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
## Labels and the range / aspect readout are drawn by BattleHUD (_draw_tech_labels).
## Visual only: reads the simulation, never writes it.

const SAMPLE_STEP := 0.1
const TRAIL_TIME := 40.0
const FRIENDLY := Color(0.35, 0.6, 1.0)
const HOSTILE := Color(1.0, 0.3, 0.25)
const GRID := Color(0.35, 0.75, 0.9)
const RANGE_LINE := Color(0.35, 1.0, 0.5)

var battle: Battle
## On by default in replays (user, 2026-12-07); V toggles it.
var enabled := true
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
	add_child(mi)
	# Frustum culling would drop the mesh whenever its origin is off screen.
	mi.custom_aabb = AABB(Vector3(-1e7, -1e7, -1e7), Vector3(2e7, 2e7, 2e7))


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
