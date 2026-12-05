class_name BattleHUD
extends CanvasLayer
## In-battle HUD: world markers (target bracket, nose / lead / velocity markers, missiles),
## ship status bars, weapon list, warnings, help and end banners, plus the targeting window.
## Everything is immediate-mode drawn each frame. See docs/hud.md.

const C_FRIEND := Color(0.45, 0.85, 1.0)
const C_HOSTILE := Color(1.0, 0.42, 0.32)
const C_TEXT := Color(0.82, 0.9, 1.0)
const C_WARN := Color(1.0, 0.78, 0.25)
const C_BAD := Color(1.0, 0.3, 0.25)
const C_GOOD := Color(0.45, 1.0, 0.55)
const C_DIM := Color(0.5, 0.62, 0.72, 0.75)
const C_APS := Color(0.35, 0.85, 1.0)
const C_INTEGRITY := Color(1.0, 0.62, 0.25)
const C_HEAT := Color(1.0, 0.35, 0.25)
const C_PROP := Color(0.5, 0.95, 0.5)
const GROUP_KEYS := ["LMB", "RMB", "R", "F"]

const HELP_LINES := [
	"W/S  close / open range to target      A/D  strafe      SPACE/CTRL  up / down",
	"SHIFT  boost (main drive only)      V  quick boost      Z  flight assist on/off",
	"MOUSE  steer nose      Q/E  roll      C (hold)  nose onto target / railgun lead",
	"LMB / RMB / R / F  fire weapon group 1-4      6-9  toggle fire-at-will for group 1-4",
	"ALT + MOUSE  drag aim point in telescope      1-5  aim presets      TAB  next target",
	"B  toggle point-defense mode      WHEEL  camera zoom      ESC  pause      F1  this help",
]

var battle: Battle
var targeting: TargetingWindow
var show_help := false
var _overlay: Control
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)
	targeting = TargetingWindow.new()
	targeting.battle = battle
	add_child(targeting)


func _process(_delta: float) -> void:
	targeting.update_view()
	_overlay.queue_redraw()


# ------------------------------------------------------------------ helpers

func _txt(pos: Vector2, text: String, color := C_TEXT, size := 14, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	_overlay.draw_string(_font, pos, text, align, width, size, color)


func _project(world: Vector3) -> Variant:
	var cam := battle.camera
	if cam.is_position_behind(world):
		return null
	return cam.unproject_position(world)


func _bar(pos: Vector2, w: float, h: float, frac: float, color: Color, label: String, value: String) -> void:
	_overlay.draw_rect(Rect2(pos, Vector2(w, h)), Color(0, 0, 0, 0.5))
	_overlay.draw_rect(Rect2(pos, Vector2(w * clampf(frac, 0.0, 1.0), h)), color)
	_overlay.draw_rect(Rect2(pos, Vector2(w, h)), C_DIM, false, 1.0)
	_txt(pos + Vector2(0, -4), label, C_TEXT, 12)
	_txt(pos + Vector2(0, -4), value, C_TEXT, 12, HORIZONTAL_ALIGNMENT_RIGHT, w)


func _blink() -> bool:
	return fmod(battle.elapsed, 0.6) < 0.35


# ------------------------------------------------------------------ main draw

func _draw_overlay() -> void:
	var vs := _overlay.size
	var p := battle.player
	_draw_world_markers(p, vs)
	_draw_status(p, vs)
	_draw_weapons(p, vs)
	_draw_target_info(p, vs)
	_draw_warnings(p, vs)
	if show_help:
		_draw_help(vs)
	else:
		_txt(Vector2(20, 28), "F1  controls", C_DIM, 12)
	if battle.paused:
		_banner(vs, "PAUSED", "ESC resume    ENTER abort to skirmish setup")
	elif battle.result != "":
		var titles := {"victory": "TARGETS DESTROYED", "defeat": "SHIP LOST", "retreat": "DISENGAGED", "aborted": "ABORTED"}
		_banner(vs, titles.get(battle.result, battle.result.to_upper()), "Press ENTER to return to skirmish setup")


func _banner(vs: Vector2, title: String, sub: String) -> void:
	var y := vs.y * 0.38
	_overlay.draw_rect(Rect2(0, y - 50, vs.x, 90), Color(0, 0, 0, 0.6))
	_txt(Vector2(0, y), title, C_TEXT, 38, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_txt(Vector2(0, y + 30), sub, C_DIM, 16, HORIZONTAL_ALIGNMENT_CENTER, vs.x)


func _draw_world_markers(p: Ship, vs: Vector2) -> void:
	var screen := Rect2(Vector2.ZERO, vs).grow(-30)
	for s in battle.ships:
		if s == p or not s.alive:
			continue
		var col := C_HOSTILE if s.team != p.team else C_FRIEND
		var is_tgt := s == p.target
		var sp: Variant = _project(s.global_position)
		if sp == null or not screen.has_point(sp):
			_edge_arrow(s.global_position, vs, col, s.display_name if is_tgt else "")
			continue
		var edge: Variant = _project(s.global_position + battle.camera.global_basis.x * s.radius())
		var r := 12.0
		if edge != null:
			r = maxf((edge as Vector2).distance_to(sp), 12.0)
		var d := s.global_position.distance_to(p.global_position)
		if is_tgt:
			_bracket(sp, r + 6.0, col)
			var closing := (p.velocity - s.velocity).dot((s.global_position - p.global_position).normalized())
			_txt(sp + Vector2(r + 12, -6), s.display_name, col, 13)
			_txt(sp + Vector2(r + 12, 10), "%.2f km  %+.0f m/s" % [d / 1000.0, closing], col, 12)
		else:
			_diamond(sp, 6.0, col)
			_txt(sp + Vector2(10, 4), "%s  %.1f km" % [s.display_name, d / 1000.0], col * Color(1, 1, 1, 0.8), 11)

	# Missiles in flight
	for pr in battle.projectiles:
		if not pr.alive or not pr.is_missile:
			continue
		var mp: Variant = _project(pr.global_position)
		if mp == null:
			continue
		var mc := C_FRIEND if pr.team == p.team else C_HOSTILE
		var v := mp as Vector2
		_overlay.draw_polyline(PackedVector2Array([v + Vector2(0, -5), v + Vector2(4, 3), v + Vector2(-4, 3), v + Vector2(0, -5)]), mc, 1.2)

	if not p.alive or p.target == null or not p.target.alive:
		return
	var t := p.target
	var dist := p.global_position.distance_to(t.global_position)
	# Nose marker (where the ship points) and desired-nose cross (where the mouse is steering).
	var nose: Variant = _project(p.global_position + p.forward() * dist)
	if nose != null:
		_overlay.draw_arc(nose, 10.0, 0.0, TAU, 24, C_FRIEND, 1.5)
		_overlay.draw_circle(nose, 1.5, C_FRIEND)
	var want: Variant = _project(p.global_position + (-p.desired_basis.z) * dist)
	if want != null:
		var w := want as Vector2
		_overlay.draw_line(w + Vector2(-6, 0), w + Vector2(6, 0), C_DIM, 1.0)
		_overlay.draw_line(w + Vector2(0, -6), w + Vector2(0, 6), C_DIM, 1.0)
	# Spinal lead pip: put the nose marker on it to bring the railgun to bear.
	for m in p.mounts:
		if m.mount_type() != "spinal" or m.engaged_target != t:
			continue
		var pip: Variant = _project(m.muzzle() + m.aim_dir * dist)
		if pip != null:
			var pc := C_GOOD if m.in_arc else C_WARN
			_diamond(pip, 7.0, pc)
			if m.charging:
				_overlay.draw_arc(pip, 15.0, -PI * 0.5, -PI * 0.5 + TAU * m.charge / m.def.charge_time, 32, C_GOOD, 2.5)
	# Relative velocity (prograde) marker.
	var rv := p.velocity - t.velocity
	if rv.length() > 2.0:
		var pro: Variant = _project(p.global_position + rv.normalized() * dist)
		if pro != null:
			var v := pro as Vector2
			_overlay.draw_arc(v, 6.0, 0.0, TAU, 16, C_GOOD, 1.2)
			_overlay.draw_line(v + Vector2(6, 0), v + Vector2(12, 0), C_GOOD, 1.2)
			_overlay.draw_line(v + Vector2(-6, 0), v + Vector2(-12, 0), C_GOOD, 1.2)
			_overlay.draw_line(v + Vector2(0, -6), v + Vector2(0, -12), C_GOOD, 1.2)
			_txt(v + Vector2(14, 14), "%.0f m/s" % rv.length(), C_GOOD, 11)


func _bracket(c: Vector2, r: float, col: Color) -> void:
	var l := r * 0.4
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var corner := c + Vector2(sx * r, sy * r)
			_overlay.draw_line(corner, corner - Vector2(sx * l, 0), col, 1.5)
			_overlay.draw_line(corner, corner - Vector2(0, sy * l), col, 1.5)


func _diamond(c: Vector2, r: float, col: Color) -> void:
	_overlay.draw_polyline(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)]), col, 1.5)


func _edge_arrow(world: Vector3, vs: Vector2, col: Color, label: String) -> void:
	var local := battle.camera.global_transform.affine_inverse() * world
	var dir := Vector2(local.x, -local.y)
	if dir.length_squared() < 0.0001:
		dir = Vector2.DOWN
	dir = dir.normalized()
	var center := vs * 0.5
	var half := vs * 0.5 - Vector2(40, 40)
	var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	var pos := center + dir * k
	var perp := Vector2(-dir.y, dir.x)
	_overlay.draw_colored_polygon(PackedVector2Array([pos + dir * 12.0, pos - dir * 6.0 + perp * 8.0, pos - dir * 6.0 - perp * 8.0]), col)
	if label != "":
		_txt(pos - dir * 30.0 + Vector2(-40, 4), label, col, 11, HORIZONTAL_ALIGNMENT_CENTER, 80)


func _draw_status(p: Ship, vs: Vector2) -> void:
	var x := 24.0
	var y := vs.y - 190.0
	var w := 300.0
	_bar(Vector2(x, y), w, 12, p.aps / p.hull.max_aps, C_APS, "APS", "%.0f / %.0f   RESERVE %.0f" % [p.aps, p.hull.max_aps, p.aps_reserve])
	_bar(Vector2(x, y + 36), w, 12, p.integrity / p.hull.max_integrity, C_INTEGRITY, "INTEGRITY", "%.0f / %.0f" % [p.integrity, p.hull.max_integrity])
	var heat_col := C_HEAT if not (p.overheated and _blink()) else C_TEXT
	_bar(Vector2(x, y + 72), w, 8, p.heat / p.hull.heat_capacity, heat_col, "HEAT", "OVERHEAT" if p.overheated else "%d%%" % int(p.heat / p.hull.heat_capacity * 100.0))
	_bar(Vector2(x, y + 104), w, 8, p.propellant / p.hull.propellant_dv, C_PROP, "PROPELLANT", "%.0f m/s dv" % p.propellant)
	var fa := "FLIGHT ASSIST: ON" if p.flight_assist else "FLIGHT ASSIST: OFF"
	_txt(Vector2(x, y + 136), fa, C_GOOD if p.flight_assist else C_WARN, 12)
	var qb := "QB READY" if p.qb_cooldown <= 0.0 else "QB %.1fs" % p.qb_cooldown
	_txt(Vector2(x + 170, y + 136), qb, C_TEXT if p.qb_cooldown <= 0.0 else C_DIM, 12)
	var mode := "BOOST" if p.boost and p.drive_throttle > 0.0 else ""
	_txt(Vector2(x + 250, y + 136), mode, C_WARN, 12)


func _draw_weapons(p: Ship, vs: Vector2) -> void:
	var x := 24.0
	var y := vs.y - 250.0 - 22.0 * p.mounts.size()
	_txt(Vector2(x, y - 8), "WEAPONS", C_DIM, 12)
	for i in p.mounts.size():
		var m := p.mounts[i]
		var ly := y + 18.0 + i * 22.0
		var st := m.status_text()
		var col := C_TEXT
		match st:
			"READY", "FIRING", "PD ENGAGING":
				col = C_GOOD
			"OVERHEAT", "EMPTY":
				col = C_BAD
			"NO ARC", "OUT OF RANGE", "NO TARGET":
				col = C_DIM
			_:
				col = C_WARN
		var key: String = GROUP_KEYS[m.group] if m.group < GROUP_KEYS.size() else "?"
		var flags := ""
		if m.fire_at_will:
			flags += " FAW"
		if m.pd_mode:
			flags += " PD"
		_txt(Vector2(x, ly), "[%s]" % key, C_DIM, 13)
		_txt(Vector2(x + 48, ly), m.def.display_name.to_upper(), C_TEXT, 13)
		_txt(Vector2(x + 230, ly), m.ammo_text(), C_DIM, 13)
		_txt(Vector2(x + 300, ly), st, col, 13)
		_txt(Vector2(x + 450, ly), flags, C_FRIEND, 12)


func _draw_target_info(p: Ship, vs: Vector2) -> void:
	var t := p.target
	if t == null or not t.alive:
		return
	var w := 360.0
	var x := (vs.x - w) * 0.5
	_txt(Vector2(x, 26), "%s  —  %s" % [t.display_name, t.hull.class_label], C_HOSTILE, 14, HORIZONTAL_ALIGNMENT_CENTER, w)
	_bar(Vector2(x, 48), w, 8, t.aps / t.hull.max_aps, C_APS, "", "")
	_bar(Vector2(x, 60), w, 8, t.integrity / t.hull.max_integrity, C_INTEGRITY, "", "")


func _draw_warnings(p: Ship, vs: Vector2) -> void:
	var lines: Array = []
	for s in battle.enemies_of(p):
		for m in s.mounts:
			if m.charging and m.engaged_target == p:
				lines.append(["RAIL CHARGE — %s" % s.display_name, C_BAD])
	var inbound := battle.missiles_targeting(p)
	if inbound > 0:
		lines.append(["MISSILES INBOUND: %d" % inbound, C_BAD])
	if p.aps <= 0.0:
		lines.append(["APS DOWN", C_BAD])
	elif p.aps_reserve <= 0.0:
		lines.append(["APS RESERVE EXHAUSTED", C_WARN])
	if p.propellant < p.hull.propellant_dv * 0.15:
		lines.append(["PROPELLANT LOW", C_WARN])
	if p.overheated:
		lines.append(["OVERHEAT — WEAPONS OFFLINE", C_BAD])
	var y := 100.0
	for l: Array in lines:
		if _blink() or l[1] != C_BAD:
			_txt(Vector2(0, y), l[0], l[1], 16, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		y += 22.0


func _draw_help(vs: Vector2) -> void:
	var h := 30.0 + HELP_LINES.size() * 20.0
	_overlay.draw_rect(Rect2(14, 12, 720, h), Color(0, 0, 0, 0.7))
	_txt(Vector2(24, 32), "CONTROLS  (F1 to hide)", C_FRIEND, 13)
	for i in HELP_LINES.size():
		_txt(Vector2(24, 54 + i * 20), HELP_LINES[i], C_TEXT, 12)
