class_name BattleHUD
extends CanvasLayer
## In-battle HUD in the Field Console style (docs/ui_style.md, docs/hud.md). Since 2026-12-07
## every in-battle readout lives in the overlay around the locked target (so the eyes never
## leave it): warnings and the enemy's status above the ring, own status left, weapons right,
## tags, abilities and the missile stack below. Separate: controls drawer (F1), pause/result
## panel, world markers, and the ribbon + side cards in the replay spectator view.
## Everything is immediate-mode drawn; panels open with sharp wipes (HudPanel).

const SHIP_W := 450.0
## Overlay ring around the locked target: gauge radius, column gap, text widths.
const RING_R := 118.0
const RING_GAP := 16.0
const LEFT_W := 190.0
const RIGHT_W := 300.0
const LINE_H := 17.0
const CENTER_W := 760.0
## Room the overlay needs above and below the ring (enemy block + warnings; tags + abilities).
const TOP_H := 170.0
const BOTTOM_H := 100.0
const ABILITY_W := 124.0
const ABILITY_H := 34.0
const ENEMY_CELL_W := 270.0
const HELP_ROWS := [
	["Shift", "Main drive: pushes along the nose"],
	["W A S D", "RCS forward / left / back / right (camera relative)"],
	["E / Q", "RCS up / down"],
	["R (hold)", "Stop: turn and burn your own speed off"],
	["Mouse", "Steer the nose"],
	["LMB", "Face target: hold, or double-click to lock / unlock"],
	["RMB", "Match target velocity: hold, or double-click to lock (Shift unlocks)"],
	["1 / 2 / 3", "Abilities (flares, coolant, overclock...)"],
	["T", "Next target"],
	["C", "Camera mode: LOCK on target / FREE (mouse-aim)"],
	["Alt (FREE)", "Look around without steering"],
	["Wheel", "Camera zoom (FREE: field of view)"],
	["Esc", "Pause"],
]

var battle: Battle
var show_help := false

var _root: Control
var _markers: Control
var _replay_bar: Control
## Top ribbon: replay spectator view only (2026-12-07).
var _ribbon: Control
## Smoothed screen centre of the overlay ring (follows the locked target).
var _ring_pos := Vector2.ZERO
var _ring_placed := false
var _help_panel: HudPanel
var _center_panel: HudPanel
## key -> {text, color, p (0..1 appear progress), alive}
var _warn_state: Dictionary = {}
var _last_target: Ship
var _target_anim := 1.0


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiStyle.theme()
	add_child(_root)

	_markers = _full_rect_canvas(_draw_markers_and_ring)
	_replay_bar = _full_rect_canvas(_draw_replay_bar)
	_ribbon = _full_rect_canvas(_draw_ribbon)

	_help_panel = HudPanel.new()
	_help_panel.draw_fn = _draw_help_panel
	_root.add_child(_help_panel)

	_center_panel = HudPanel.new()
	_center_panel.draw_fn = _draw_center_panel
	_root.add_child(_center_panel)


func _full_rect_canvas(fn: Callable) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: fn.call(c))
	_root.add_child(c)
	return c


func _process(delta: float) -> void:
	var vs := _root.size
	var p := battle.view()
	# Layout: panels anchored to edges with GAP margins.
	_update_ring_pos(delta, vs)
	_help_panel.open = show_help
	_help_panel.full_size = Vector2(SHIP_W, UiStyle.HEADER_HEIGHT + UiStyle.PADDING * 2.0 + HELP_ROWS.size() * 20.0)
	_help_panel.anchor_point = Vector2(UiStyle.GAP, (UiStyle.HEADER_HEIGHT if spectator() else 0.0) + UiStyle.GAP)
	_center_panel.open = (battle.paused or battle.result != "") and battle.replay == null
	_center_panel.full_size = Vector2(CENTER_W, 150)
	_center_panel.anchor_point = Vector2(roundf((vs.x - CENTER_W) * 0.5), roundf(vs.y * 0.18))
	# Target switch: the bracket sweeps in.
	if p.target != _last_target:
		_last_target = p.target
		_target_anim = 0.0
	_target_anim = minf(_target_anim + delta / UiStyle.DRAWER_TIME, 1.0)
	_update_warnings(delta)
	# The ribbon only in the spectator view (replay free camera: no single cockpit).
	_ribbon.visible = spectator()
	_markers.queue_redraw()
	_ribbon.queue_redraw()
	if _replay_bar:
		_replay_bar.visible = battle.replay != null
		_replay_bar.queue_redraw()


# ------------------------------------------------------------------ ribbon

## Replay free camera: a neutral spectator view of both sides instead of one ship's cockpit.
func spectator() -> bool:
	return battle.replay != null and battle.camera.freecam


func _draw_ribbon(c: Control) -> void:
	var w := c.size.x
	var h := UiStyle.HEADER_HEIGHT
	c.draw_rect(Rect2(0, 0, w, h), UiStyle.RIBBON, true)
	c.draw_rect(Rect2(0, h - 1.0, w, 1.0), UiStyle.FRAME, true)
	if spectator():
		_draw_spectator_ribbon(c)
		return
	var p := battle.view()
	var x := 14.0
	var t := p.target
	if t and t.alive:
		var d := p.global_position.distance_to(t.global_position)
		var closing := (p.velocity - t.velocity).dot((t.global_position - p.global_position).normalized())
		x = UiStyle.draw_readouts_left(c, x, 19, [["Target", t.display_name, UiStyle.ACCENT_TEXT], ["Range", "%.2f km" % (d / 1000.0)], ["Closing", "%+.0f m/s" % closing]])
	else:
		x = UiStyle.draw_readouts_left(c, x, 19, [["Target", "None", UiStyle.TEXT_FAINT]])
	x += 14.0
	UiStyle.draw_vbar(c, x, 8, 14)
	x += 14.0
	var alive := battle.enemies_of(p).size()
	x = UiStyle.draw_readouts_left(c, x, 19, [["Hostiles", str(alive)]])
	x += 14.0
	UiStyle.draw_vbar(c, x, 8, 14)
	x += 14.0
	var secs := int(battle.elapsed)
	UiStyle.draw_readouts_left(c, x, 19, [["Time", "%d:%02d" % [secs / 60, secs % 60]]])
	UiStyle.draw_readouts_right(c, w - 14.0, 19, [["F1", "Controls"], ["Esc", "Pause"]], UiStyle.TEXT)


# ------------------------------------------------------------------ ship panel

# ------------------------------------------------------------------ help / centre panels

func _draw_help_panel(c: Control, full: Vector2) -> void:
	UiStyle.draw_panel(c, Rect2(Vector2.ZERO, full))
	UiStyle.draw_title(c, Vector2(UiStyle.PADDING, 20), "Controls")
	UiStyle.draw_label(c, Vector2(UiStyle.PADDING, 19), "F1", UiStyle.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT, full.x - UiStyle.PADDING * 2.0)
	var y := UiStyle.HEADER_HEIGHT + UiStyle.PADDING + 14.0
	for row: Array in HELP_ROWS:
		UiStyle.draw_label(c, Vector2(UiStyle.PADDING, y), row[0])
		UiStyle.draw_text(c, Vector2(UiStyle.PADDING + 140, y), row[1], UiStyle.TEXT, 12)
		y += 20.0


func _draw_center_panel(c: Control, full: Vector2) -> void:
	# Opaque under the overlap so world markers don't ghost through.
	c.draw_rect(Rect2(Vector2.ZERO, full), UiStyle.BACKGROUND, true)
	UiStyle.draw_panel(c, Rect2(Vector2.ZERO, full))
	var titles := {"victory": "Targets destroyed", "defeat": "Ship lost", "aborted": "Aborted"}
	var colours := {"victory": UiStyle.GOOD, "defeat": UiStyle.HOSTILE}
	var title := "Paused" if battle.result == "" else String(titles.get(battle.result, battle.result))
	UiStyle.draw_title(c, Vector2(UiStyle.PADDING, 20), title, colours.get(battle.result, UiStyle.TEXT_STRONG))
	var p := battle.view()
	var total := 0
	var down := 0
	for s in battle.ships:
		if s.team != p.team:
			total += 1
			if not s.alive:
				down += 1
	var secs := int(battle.elapsed)
	var y := UiStyle.HEADER_HEIGHT + UiStyle.PADDING + 22.0
	UiStyle.draw_readouts_left(c, UiStyle.PADDING, y, [
		["Time", "%d:%02d" % [secs / 60, secs % 60]],
		["Integrity", "%s / %s" % [UiStyle.fmt_int(p.integrity), UiStyle.fmt_int(p.hull.max_integrity)]],
		["Hostiles down", "%d / %d" % [down, total]],
	])
	UiStyle.draw_rule(c, Vector2(UiStyle.PADDING, y + 16), full.x - UiStyle.PADDING * 2.0)
	# Key prompts as an equal-width row.
	var prompts: Array = [["R", "Watch replay"], ["Enter", "Return to setup"]] if battle.result != "" else [["Esc", "Resume"], ["Enter", "Abort battle"]]
	var gap := 6.0
	var bw := (full.x - UiStyle.PADDING * 2.0 - gap * (prompts.size() - 1)) / prompts.size()
	for i in prompts.size():
		var r := Rect2(UiStyle.PADDING + i * (bw + gap), full.y - UiStyle.PADDING - 30.0, bw, 30.0)
		c.draw_rect(r, Color(0.105, 0.110, 0.105, 0.92), true)
		c.draw_rect(r.grow(-0.5), Color(0.27, 0.28, 0.265, 0.95), false, 1.0)
		var text := "%s  |  %s" % [String(prompts[i][0]).to_upper(), String(prompts[i][1]).to_upper()]
		c.draw_string(UiStyle.caps_font(), Vector2(r.position.x, r.position.y + 20), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, UiStyle.TEXT)


# ------------------------------------------------------------------ warnings

func _current_warnings() -> Array:
	var p := battle.view()
	var out: Array = []
	for s in battle.enemies_of(p):
		for m in s.mounts:
			if m.charging and m.engaged_target == p:
				out.append(["rail_%d" % s.get_instance_id(), "Rail charge  |  %s" % s.display_name, UiStyle.HOSTILE])
	var inbound := battle.missiles_targeting(p)
	if inbound > 0:
		out.append(["missiles", "Missiles inbound  |  %d" % inbound, UiStyle.HOSTILE])
	if not Ship.UNLIMITED_PROPELLANT and p.propellant < p.hull.propellant_dv * 0.15:
		out.append(["prop", "Propellant low", UiStyle.WARNING])
	if p.overheated:
		out.append(["heat", "Overheat  |  weapons offline", UiStyle.HOSTILE])
	return out


func _update_warnings(delta: float) -> void:
	var now := {}
	for w: Array in _current_warnings():
		now[w[0]] = true
		if not _warn_state.has(w[0]):
			_warn_state[w[0]] = {"text": w[1], "color": w[2], "p": 0.0, "alive": true}
		var st: Dictionary = _warn_state[w[0]]
		st["text"] = w[1]
		st["alive"] = true
	for key: String in _warn_state.keys():
		var st: Dictionary = _warn_state[key]
		if not now.has(key):
			st["alive"] = false
		var rate := delta / (UiStyle.NOTIFY_TIME if st["alive"] else UiStyle.TOOLTIP_FADE)
		st["p"] = move_toward(float(st["p"]), 1.0 if st["alive"] else 0.0, rate)
		if not st["alive"] and float(st["p"]) <= 0.0:
			_warn_state.erase(key)


# ------------------------------------------------------------------ world markers

func _project(world: Vector3) -> Variant:
	var cam := battle.camera
	if cam.is_position_behind(world):
		return null
	return cam.unproject_position(world)


## FREE camera mode piloting aids (2026-12-06): aim circle (where mouse-aim steers), nose
## marker (where the nose points now), and prograde / retrograde markers for the ship's own
## velocity (with speed) and for its velocity relative to the locked target (target orange).
func _draw_flight_aids(c: Control) -> void:
	var p := battle.view()
	if not p.alive:
		return
	var far := 100000.0
	var pos := p.global_position
	var aim: Variant = _project(pos + battle.camera.aim_direction() * far)
	var aim_col := Color(UiStyle.TEXT_STRONG, 0.8)
	if aim != null:
		c.draw_arc(aim, 11.0, 0.0, TAU, 32, aim_col, 1.2, true)
		c.draw_circle(aim, 1.5, aim_col)
	var nose: Variant = _project(pos + p.forward() * far)
	if nose != null:
		var v := nose as Vector2
		var col := Color(UiStyle.FRIENDLY.lerp(UiStyle.TEXT, 0.3), 0.95)
		c.draw_line(v + Vector2(-14, 0), v + Vector2(-5, 0), col, 1.5)
		c.draw_line(v + Vector2(5, 0), v + Vector2(14, 0), col, 1.5)
		c.draw_line(v + Vector2(0, -5), v + Vector2(0, -10), col, 1.5)
		c.draw_circle(v, 2.0, col)
	_vel_markers(c, pos, p.velocity, Color(UiStyle.GOOD, 0.9), "%d m/s" % int(p.velocity.length()))
	var t := p.target
	if t and t.alive:
		var rv := p.velocity - t.velocity
		_vel_markers(c, pos, rv, Color(UiStyle.ACCENT_TEXT, 0.9), "REL %d m/s" % int(rv.length()))


## Prograde (circle with three ticks) and retrograde (circle with an X) for velocity `v`.
func _vel_markers(c: Control, pos: Vector3, v: Vector3, col: Color, label: String) -> void:
	if v.length() < 1.0:
		return
	var d := v.normalized()
	var pro: Variant = _project(pos + d * 100000.0)
	if pro != null:
		var a := pro as Vector2
		c.draw_arc(a, 7.0, 0.0, TAU, 24, col, 1.2, true)
		for t: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
			c.draw_line(a + t * 7.0, a + t * 12.0, col, 1.2)
		UiStyle.draw_label(c, a + Vector2(14, 14), label, col)
	var retro: Variant = _project(pos - d * 100000.0)
	if retro != null:
		var b := retro as Vector2
		c.draw_arc(b, 7.0, 0.0, TAU, 24, col, 1.2, true)
		c.draw_line(b + Vector2(-5, -5), b + Vector2(5, 5), col, 1.2)
		c.draw_line(b + Vector2(-5, 5), b + Vector2(5, -5), col, 1.2)


func _draw_markers(c: Control) -> void:
	var vs := c.size
	var p := battle.view()
	var screen := Rect2(Vector2.ZERO, vs).grow(-30)
	for s in battle.ships:
		if s == p or not s.alive:
			continue
		var is_tgt := s == p.target
		var col := UiStyle.ACCENT if is_tgt else UiStyle.HOSTILE
		var sp: Variant = _project(s.global_position)
		if sp == null or not screen.has_point(sp):
			_edge_arrow(c, s.global_position, vs, col, s.display_name if is_tgt else "")
			continue
		var edge: Variant = _project(s.global_position + battle.camera.global_basis.x * s.radius())
		var r := 12.0
		if edge != null:
			r = maxf((edge as Vector2).distance_to(sp), 12.0)
		var d := s.global_position.distance_to(p.global_position)
		if is_tgt:
			var grow := 1.0 + 0.8 * (1.0 - UiStyle.ease_out(_target_anim))
			_bracket(c, sp, (r + 6.0) * grow, col)
		else:
			_diamond(c, sp, 5.0, col)
			UiStyle.draw_label(c, sp + Vector2(10, 4), s.display_name, Color(UiStyle.HOSTILE.lerp(UiStyle.TEXT, 0.4), 0.85))

	for pr in battle.projectiles:
		if not pr.alive or not pr.is_missile:
			continue
		var mp: Variant = _project(pr.global_position)
		if mp == null:
			continue
		var mc := UiStyle.FRIENDLY if pr.team == p.team else UiStyle.HOSTILE
		if pr.missed:
			mc = UiStyle.TEXT_FAINT  # dud: missed, about to self-destruct
		var v := mp as Vector2
		c.draw_polyline(PackedVector2Array([v + Vector2(0, -4), v + Vector2(4, 3), v + Vector2(-4, 3), v + Vector2(0, -4)]), mc, 1.0)

	if not p.alive or p.target == null or not p.target.alive:
		return
	var t := p.target
	var dist := p.global_position.distance_to(t.global_position)
	# LOCK mode steering markers; FREE mode draws its own aids (_draw_flight_aids) instead.
	var lock_mode := not battle.camera.free_mode
	var nose: Variant = _project(p.global_position + p.forward() * dist) if lock_mode else null
	if nose != null:
		c.draw_arc(nose, 9.0, 0.0, TAU, 24, UiStyle.TEXT_STRONG, 1.0, true)
		c.draw_rect(Rect2((nose as Vector2) - Vector2(1, 1), Vector2(2, 2)), UiStyle.TEXT_STRONG, true)
	var want: Variant = _project(p.global_position + (-p.desired_basis.z) * dist) if lock_mode else null
	if want != null:
		var wv := (want as Vector2).round()
		c.draw_line(wv + Vector2(-5, 0), wv + Vector2(5, 0), UiStyle.TEXT_MUTED, 1.0)
		c.draw_line(wv + Vector2(0, -5), wv + Vector2(0, 5), UiStyle.TEXT_MUTED, 1.0)
	for m in p.mounts:
		if m.mount_type() != "spinal" or m.engaged_target != t:
			continue
		var pip: Variant = _project(m.muzzle() + m.aim_dir * dist)
		if pip != null:
			_diamond(c, pip, 6.0, UiStyle.GOOD if m.in_arc else UiStyle.WARNING)
			if m.charging:
				c.draw_arc(pip, 13.0, -PI * 0.5, -PI * 0.5 + TAU * m.charge / m.def.charge_time, 32, UiStyle.ACCENT, 2.0, true)
	var rv := p.velocity - t.velocity
	if lock_mode and rv.length() > 2.0:
		var pro: Variant = _project(p.global_position + rv.normalized() * dist)
		if pro != null:
			var v := (pro as Vector2).round()
			c.draw_arc(v, 5.0, 0.0, TAU, 16, UiStyle.TEXT_MUTED, 1.0, true)
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
				c.draw_line(v + d * 5.0, v + d * 10.0, UiStyle.TEXT_MUTED, 1.0)
			UiStyle.draw_text(c, v + Vector2(13, 14), "%s m/s" % UiStyle.fmt_int(rv.length()), UiStyle.TEXT_MUTED, 11)


func _draw_markers_and_ring(c: Control) -> void:
	if battle.tech != null and battle.tech.enabled:
		_draw_tech_labels(c)
	if spectator():
		_draw_spectator(c)
		return
	if battle.camera.free_mode:
		_draw_flight_aids(c)
	_draw_markers(c)
	_draw_ring(c)


# ------------------------------------------------------------------ ship overlay ring

## The ring sits on the locked target (or the screen centre without one), smoothed so
## camera shake doesn't make the text swim, and clamped so the columns stay on screen.
func _update_ring_pos(delta: float, vs: Vector2) -> void:
	var p := battle.view()
	var want := vs * 0.5
	var lo := Vector2(UiStyle.GAP + LEFT_W + RING_GAP + RING_R, UiStyle.GAP + TOP_H + RING_R)
	var hi := Vector2(vs.x - UiStyle.GAP - RIGHT_W - RING_GAP - RING_R, vs.y - UiStyle.GAP - BOTTOM_H - RING_R)
	hi = hi.max(lo)
	if p.target and p.target.alive:
		var sp: Variant = _project(p.target.global_position)
		if sp != null and Rect2(Vector2.ZERO, vs).has_point(sp):
			want = sp
		else:
			# Target off screen (free look, flybys): the ring rides the edge of its allowed area
			# in the target's direction, instead of sitting on your own ship in the middle.
			var local := battle.camera.global_transform.affine_inverse() * p.target.global_position
			var dir := Vector2(local.x, -local.y)
			dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.DOWN
			var ctr := (lo + hi) * 0.5
			var half := (hi - lo) * 0.5
			var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
			want = ctr + dir * k
	want = want.clamp(lo, hi)
	if not _ring_placed:
		_ring_pos = want
		_ring_placed = true
	_ring_pos = _ring_pos.lerp(want, 1.0 - exp(-14.0 * delta))


## Tag text for the attitude hold: its name while one is held, "HOLD" otherwise.
func _hold_tag() -> String:
	if battle.player_controller and battle.player_controller.attitude_hold != "":
		return battle.player_controller.attitude_hold
	return "HOLD"


# ------------------------------------------------------------------ spectator (replay free cam)

const SPEC_CARD_W := 330.0


## The two sides of the duel: the player and the first opponent (first other-team ship).
func _sides() -> Array:
	var a := battle.player
	var b: Ship = null
	for s in battle.ships:
		if s.team != a.team:
			b = s
			break
	return [a, b]


func _side_color(s: Ship) -> Color:
	return UiStyle.FRIENDLY if s.team == battle.player.team else UiStyle.HOSTILE


func _draw_spectator_ribbon(c: Control) -> void:
	var sides := _sides()
	var a: Ship = sides[0]
	var b: Ship = sides[1]
	var x := UiStyle.draw_readouts_left(c, 14.0, 19, [["Spectator", "%s vs %s" % [a.display_name, b.display_name if b else "-"]]])
	if b:
		var d := a.global_position.distance_to(b.global_position)
		var closing := (a.velocity - b.velocity).dot((b.global_position - a.global_position).normalized())
		UiStyle.draw_readouts_left(c, x + 14.0, 19, [["Range", "%.2f km" % (d / 1000.0)], ["Closing", "%+.0f m/s" % closing]])
	var secs := int(battle.elapsed)
	UiStyle.draw_readouts_right(c, c.size.x - 14.0, 19, [["Time", "%d:%02d" % [secs / 60, secs % 60]]])


func _draw_spectator(c: Control) -> void:
	var vs := c.size
	var sides := _sides()
	# World markers: both ships the same way, in their side colour.
	var screen := Rect2(Vector2.ZERO, vs).grow(-30)
	for s: Ship in battle.ships:
		var col := _side_color(s)
		if not s.alive:
			col = Color(col, 0.4)
		var sp: Variant = _project(s.global_position)
		if sp == null or not screen.has_point(sp):
			_edge_arrow(c, s.global_position, vs, col, s.display_name)
			continue
		var v := sp as Vector2
		var edge: Variant = _project(s.global_position + battle.camera.global_basis.x * s.radius())
		var r := 12.0
		if edge != null:
			r = maxf((edge as Vector2).distance_to(v), 12.0)
		_bracket(c, v, r + 6.0, col)
		# Technical mode draws its own boxed labels: no name / bar here then.
		if battle.tech != null and battle.tech.enabled:
			continue
		_stext(c, v + Vector2(-80, -r - 14.0), s.display_name, col.lerp(UiStyle.TEXT_STRONG, 0.3), 11, true, HORIZONTAL_ALIGNMENT_CENTER, 160)
		if s.alive:
			UiStyle.draw_bar(c, Rect2(v + Vector2(-30, r + 10.0), Vector2(60, 3)), s.integrity / s.hull.max_integrity, UiStyle.health_color(s.integrity / s.hull.max_integrity))
	for pr in battle.projectiles:
		if not pr.alive or not pr.is_missile:
			continue
		var mp: Variant = _project(pr.global_position)
		if mp == null:
			continue
		var mc := UiStyle.FRIENDLY if pr.team == battle.player.team else UiStyle.HOSTILE
		if pr.missed:
			mc = UiStyle.TEXT_FAINT
		var mv := mp as Vector2
		c.draw_polyline(PackedVector2Array([mv + Vector2(0, -4), mv + Vector2(4, 3), mv + Vector2(-4, 3), mv + Vector2(0, -4)]), mc, 1.0)
	# Side cards: left = player side, right = opponent.
	var top := UiStyle.HEADER_HEIGHT + UiStyle.GAP
	if sides[0]:
		_spectator_card(c, Vector2(UiStyle.GAP, top), sides[0], false)
	if sides[1]:
		_spectator_card(c, Vector2(vs.x - UiStyle.GAP - SPEC_CARD_W, top), sides[1], true)


## One side's card: name, hull, Integrity / heat bars, weapons with live status.
func _spectator_card(c: Control, pos: Vector2, s: Ship, right: bool) -> void:
	var col := _side_color(s)
	var h := 80.0 + s.mounts.size() * 18.0
	var r := Rect2(pos, Vector2(SPEC_CARD_W, h))
	c.draw_rect(r, Color(UiStyle.PANEL, 0.9), true)
	UiStyle.draw_frame(c, r)
	c.draw_rect(Rect2(r.position, Vector2(3, r.size.y)) if not right else Rect2(Vector2(r.end.x - 3, r.position.y), Vector2(3, r.size.y)), col, true)
	var x := r.position.x + 14.0
	var w := SPEC_CARD_W - 28.0
	var state := "" if s.alive else "  DESTROYED"
	UiStyle.draw_title(c, Vector2(x, r.position.y + 22), s.display_name.to_upper() + state, col.lerp(UiStyle.TEXT_STRONG, 0.35))
	UiStyle.draw_label(c, Vector2(x, r.position.y + 38), s.hull.class_label, UiStyle.TEXT_MUTED)
	var y := r.position.y + 50.0
	for row: Array in [["Integrity", s.integrity, s.hull.max_integrity, UiStyle.health_color(s.integrity / s.hull.max_integrity)],
			["Heat", s.heat, s.hull.heat_capacity, UiStyle.HOSTILE if s.overheated else UiStyle.WARNING]]:
		UiStyle.draw_label(c, Vector2(x, y + 7), String(row[0]), UiStyle.TEXT_MUTED)
		UiStyle.draw_bar(c, Rect2(x + 70, y + 2, w - 130, 4), float(row[1]) / maxf(float(row[2]), 1.0), row[3])
		UiStyle.draw_text(c, Vector2(x + w - 52, y + 8), "%d / %d" % [int(row[1]), int(row[2])], UiStyle.TEXT, 11)
		y += 12.0
	y += 8.0
	for m in s.mounts:
		var st := m.status_text()
		var st_col := UiStyle.ACCENT_TEXT if (m.charging or st == "PD ENGAGING") else (UiStyle.GOOD if st == "READY" else UiStyle.TEXT_FAINT)
		UiStyle.draw_text(c, Vector2(x, y + 12), m.def.display_name, UiStyle.TEXT, 12)
		UiStyle.draw_label(c, Vector2(x, y + 11), st, st_col, HORIZONTAL_ALIGNMENT_RIGHT, w)
		y += 18.0


## Replay status (docs/replay.md): a panel at the bottom centre with time, speed, pause, the
## followed ship, and the replay keys.
func _draw_replay_bar(c: Control) -> void:
	var rp := battle.replay
	if rp == null:
		return
	var w := 780.0
	# Bottom centre: the top is where warnings appear.
	var r := Rect2(roundf((c.size.x - w) * 0.5), c.size.y - 52.0 - UiStyle.GAP * 2.0, w, 52.0)
	c.draw_rect(r, UiStyle.BACKGROUND, true)
	UiStyle.draw_frame(c, r)
	var cur := int(battle.elapsed)
	var tot := int(rp.duration())
	var state := "PAUSED" if battle.replay_paused else ("END" if battle._replay_done else "%sx" % ("%.2f" % battle.replay_speed).rstrip("0").rstrip("."))
	var follow := "Fight centre  (free cam)" if battle.camera.freecam else battle.view().display_name
	UiStyle.draw_title(c, r.position + Vector2(12, 20), "REPLAY", UiStyle.ACCENT_TEXT)
	UiStyle.draw_readouts_left(c, r.position.x + 92, r.position.y + 20, [["Time", "%d:%02d / %d:%02d" % [cur / 60, cur % 60, tot / 60, tot % 60]], ["Speed", state], ["Follow", follow]])
	# Progress bar.
	var frac := clampf(battle.elapsed / maxf(rp.duration(), 0.01), 0.0, 1.0)
	c.draw_rect(Rect2(r.position + Vector2(12, 28), Vector2(w - 24, 2)), UiStyle.BAR_TRACK, true)
	c.draw_rect(Rect2(r.position + Vector2(12, 28), Vector2((w - 24) * frac, 2)), UiStyle.ACCENT, true)
	var tech := battle.tech != null and battle.tech.enabled
	if tech:
		UiStyle.draw_label(c, r.position + Vector2(12, 20), "TECHNICAL", UiStyle.ACCENT_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 24)
	UiStyle.draw_label(c, r.position + Vector2(12, 45), "Space pause  |  ← → speed  |  Tab ship  |  C camera  |  F free cam  |  V technical  |  Bksp restart  |  Esc exit", UiStyle.TEXT_MUTED)


## Technical replay mode (TechView): Tacview-style boxed labels on each ship (name, speed in the
## fight's frame, Integrity) and the range / aspect readout at the middle of the range line.
func _draw_tech_labels(c: Control) -> void:
	var cv := Vector3.ZERO
	var n := 0
	for s in battle.ships:
		if s.alive:
			cv += s.velocity
			n += 1
	cv /= maxf(float(n), 1.0)
	for s in battle.ships:
		if not s.alive:
			continue
		var sp: Variant = _project(s.global_position)
		if sp == null:
			continue
		var col := TechView.FRIENDLY if s.team == Battle.PLAYER_TEAM else TechView.HOSTILE
		var l1 := s.display_name
		var l2 := "%d m/s   I %d" % [int((s.velocity - cv).length()), int(s.integrity)]
		_tech_box(c, (sp as Vector2) + Vector2(14, -34), [l1, l2], col)
		c.draw_line(sp, (sp as Vector2) + Vector2(14, -14), Color(col, 0.7), 1.0)
	var p := battle.view()
	if p.alive and p.target and p.target.alive:
		var mid: Variant = _project((p.global_position + p.target.global_position) * 0.5)
		if mid != null:
			var d := p.global_position.distance_to(p.target.global_position)
			_tech_box(c, (mid as Vector2) + Vector2(-60, -16), ["%.2f km" % (d / 1000.0), TechView.aspect(p, p.target)], TechView.RANGE_LINE)


func _tech_box(c: Control, pos: Vector2, lines: Array, col: Color) -> void:
	var font := UiStyle.body_font()
	var w := 0.0
	for l: String in lines:
		w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
	var r := Rect2(pos.round(), Vector2(w + 12.0, lines.size() * 14.0 + 6.0))
	c.draw_rect(r, Color(0.02, 0.03, 0.05, 0.8), true)
	c.draw_rect(r.grow(-0.5), Color(col, 0.9), false, 1.0)
	for i in lines.size():
		c.draw_string(font, r.position + Vector2(6, 15 + i * 14), String(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col.lerp(Color.WHITE, 0.45 if i == 0 else 0.7))


## Text with a 1 px dark shadow so it reads over stars, plumes and hulls.
func _stext(c: Control, pos: Vector2, text: String, color: Color, size := 12, caps := false, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font := UiStyle.label_font() if caps else UiStyle.body_font()
	var t := text.to_upper() if caps else text
	c.draw_string(font, pos + Vector2(1, 1), t, align, width, size, Color(0, 0, 0, 0.75))
	c.draw_string(font, pos, t, align, width, size, color)


func _gauge(c: Control, center: Vector2, radius: float, start: float, span: float, ratio: float, color: Color) -> void:
	c.draw_arc(center, radius, start, start + span, 32, Color(1, 1, 1, 0.07), 3.0, true)
	var k := clampf(ratio, 0.0, 1.0) * UiStyle.ease_out(_target_anim)
	if k > 0.001:
		c.draw_arc(center, radius, start, start + span * k, 32, color, 3.0, true)


## Point-defense mounts (PD mode on) on ship `s`.
func _pd_mounts(s: Ship) -> int:
	var n := 0
	for m in s.mounts:
		if m.pd_mode:
			n += 1
	return n


## "2 mounts" / "2 | 1 engaging" / "None".
func _pd_status(s: Ship) -> String:
	var n := _pd_mounts(s)
	if n == 0:
		return "None"
	var busy := 0
	for m in s.mounts:
		if m.pd_mode and m.engaged_target is Projectile:
			busy += 1
	return "%d  |  %d engaging" % [n, busy] if busy > 0 else "%d mount%s" % [n, "" if n == 1 else "s"]


func _draw_ring(c: Control) -> void:
	var p := battle.view()
	if not p.alive:
		return
	var h := p.hull
	var ctr := _ring_pos.round()
	var t := p.target
	var int_r := p.integrity / h.max_integrity
	var heat_r := p.heat / h.heat_capacity
	var prop_r := p.propellant / h.propellant_dv
	var int_col := UiStyle.health_color(int_r)
	var heat_col := UiStyle.HOSTILE if p.overheated else UiStyle.WARNING
	# Gauges fill bottom -> top. Left: integrity. Right: heat (outer), propellant (inner).
	_gauge(c, ctr, RING_R, PI * 0.75, PI * 0.5, int_r, int_col)
	_gauge(c, ctr, RING_R, PI * 0.25, -PI * 0.5, heat_r, heat_col)
	_gauge(c, ctr, RING_R - 7.0, PI * 0.25, -PI * 0.5, prop_r, UiStyle.FRIENDLY)

	# Top: warnings and the enemy block. Bottom: tags, abilities, missile stack, key hint.
	_draw_enemy_block(c, ctr)
	# DRIVE and FREE tags removed 2026-12-06 (user request): the plume and the camera show both.
	var pc := battle.player_controller
	var tags: Array = [["TRACK LOCK" if pc != null and pc.track_locked() else "TRACK", p.tracking],
		["MATCH LOCK" if pc != null and pc.match_locked() else "MATCH", pc != null and pc.matching],
		[_hold_tag(), battle.player_controller != null and battle.player_controller.attitude_hold != ""]]
	var tw := 0.0
	for tag: Array in tags:
		tw += UiStyle.label_font().get_string_size(String(tag[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0 + 4.0
	var tx := ctr.x - (tw - 4.0) * 0.5
	for tag: Array in tags:
		tx += UiStyle.draw_tag(c, Vector2(tx, ctr.y + RING_R + 6.0), tag[0], tag[1]) + 4.0
	_draw_abilities(c, Vector2(ctr.x, ctr.y + RING_R + 32.0))

	# Left column: ship status, right-aligned against the ring; colour ticks match the arcs.
	var lx := ctr.x - RING_R - RING_GAP
	var aps_full := int(p.aps)
	var aps_txt := "%d / %d" % [aps_full, h.aps_charges]
	if p.aps < float(h.aps_charges):
		aps_txt += "  +%.0fs" % ceilf((1.0 - (p.aps - float(aps_full))) * h.aps_recharge)
	var rows: Array = [
		["APS", aps_txt, UiStyle.COVER, UiStyle.TEXT_STRONG if aps_full > 0 else UiStyle.HOSTILE],
		["PD", _pd_status(p), UiStyle.COVER, UiStyle.TEXT_STRONG if _pd_mounts(p) > 0 else UiStyle.TEXT_FAINT],
		["Integrity", "%s / %s" % [UiStyle.fmt_int(p.integrity), UiStyle.fmt_int(h.max_integrity)], int_col, UiStyle.TEXT_STRONG],
		["Heat", "OVERHEAT" if p.overheated else "%d%%" % int(heat_r * 100.0), heat_col, UiStyle.HOSTILE if p.overheated else UiStyle.TEXT_STRONG],
		["Propellant", "Unlimited" if Ship.UNLIMITED_PROPELLANT else "%s m/s" % UiStyle.fmt_int(p.propellant), UiStyle.FRIENDLY, UiStyle.TEXT_STRONG if prop_r > 0.15 else UiStyle.WARNING],
	]
	var ly := ctr.y - rows.size() * LINE_H * 0.5 + 12.0
	for row: Array in rows:
		_stext(c, Vector2(lx - LEFT_W, ly), row[1], row[3], 12, false, HORIZONTAL_ALIGNMENT_RIGHT, LEFT_W - 10.0)
		var vw := UiStyle.body_font().get_string_size(String(row[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		_stext(c, Vector2(lx - LEFT_W, ly - 1), row[0], UiStyle.TEXT_MUTED, 9, true, HORIZONTAL_ALIGNMENT_RIGHT, LEFT_W - 10.0 - vw - 8.0)
		c.draw_rect(Rect2(lx - 6.0, ly - 9.0, 3.0, 9.0), row[2], true)
		ly += LINE_H

	# Right column: weapons.
	var rx := ctr.x + RING_R + RING_GAP
	var n := p.mounts.size()
	var ry := ctr.y - n * LINE_H * 0.5 + 12.0
	for m in p.mounts:
		_draw_weapon_line(c, Vector2(rx, ry), m)
		ry += LINE_H


## Text pieces drawn in a row centred on `cx`: [text, colour, caps, size].
func _centred_row(c: Control, cx: float, y: float, parts: Array, gap := 12.0) -> void:
	var w := -gap
	for part: Array in parts:
		var font := UiStyle.label_font() if part[2] else UiStyle.body_font()
		var s := String(part[0]).to_upper() if part[2] else String(part[0])
		w += font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, part[3]).x + gap
	var x := cx - w * 0.5
	for part: Array in parts:
		var font := UiStyle.label_font() if part[2] else UiStyle.body_font()
		var s := String(part[0]).to_upper() if part[2] else String(part[0])
		_stext(c, Vector2(x, y), String(part[0]), part[1], part[3], part[2])
		x += font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, part[3]).x + gap


## Colour for a mount's status as an enemy's: openings green, threats red, the rest muted.
func _enemy_status_color(st: String) -> Color:
	if st.begins_with("RELOAD") or st == "EMPTY" or st == "OVERHEAT" or st == "FLARES":
		return UiStyle.GOOD
	if st.begins_with("CHARGING") or st.begins_with("PD"):
		return UiStyle.HOSTILE
	return UiStyle.TEXT_MUTED


## Above the ring, bottom-up: the enemy's abilities, its weapons (two per line), its vitals,
## range / closing / time, its name, and the warnings on top. Openings to punish are green,
## threats red (docs/abilities.md).
func _draw_enemy_block(c: Control, ctr: Vector2) -> void:
	var p := battle.view()
	var t := p.target
	var y := ctr.y - RING_R - 12.0
	var secs := int(battle.elapsed)
	if t and t.alive:
		# Abilities.
		var ab: Array = []
		for a: Ability in t.abilities:
			if a.charges >= 0.0:
				ab.append([a.short_name() + " %d/%d" % [int(a.charges), a.max_charges()], UiStyle.WARNING if a.charges >= 1.0 else UiStyle.GOOD, true, 9])
			elif a.active():
				ab.append([a.short_name() + " ON", UiStyle.HOSTILE, true, 9])
			elif a.ready():
				ab.append([a.short_name() + " READY", UiStyle.WARNING, true, 9])
			else:
				ab.append([a.short_name() + " %.0fs" % ceilf(a.cooldown_left), UiStyle.GOOD, true, 9])
		if not ab.is_empty():
			_centred_row(c, ctr.x, y, ab, 14.0)
			y -= 15.0
		# Weapons, two per line.
		var cells: Array = []
		for m in t.mounts:
			cells.append(m)
		var lines := int(ceil(cells.size() / 2.0))
		for li in range(lines - 1, -1, -1):
			for k in 2:
				var idx := li * 2 + k
				if idx >= cells.size():
					continue
				var m: WeaponMount = cells[idx]
				var st := m.status_text()
				var x := ctr.x - ENEMY_CELL_W + k * ENEMY_CELL_W
				_stext(c, Vector2(x + 8, y), m.def.display_name, UiStyle.TEXT_MUTED, 9, true, HORIZONTAL_ALIGNMENT_LEFT, 150)
				_stext(c, Vector2(x + 162, y), st, _enemy_status_color(st), 9, true, HORIZONTAL_ALIGNMENT_LEFT, ENEMY_CELL_W - 166)
			y -= 14.0
		y -= 3.0
		# Vitals: Integrity bar, APS pips, heat.
		var ir := t.integrity / t.hull.max_integrity
		var bw := 90.0
		var vx := ctr.x - 150.0
		_stext(c, Vector2(vx, y), "INT", UiStyle.TEXT_MUTED, 9, true)
		c.draw_rect(Rect2(vx + 28, y - 6, bw, 3), Color(1, 1, 1, 0.08), true)
		c.draw_rect(Rect2(vx + 28, y - 6, bw * clampf(ir, 0.0, 1.0), 3), UiStyle.health_color(ir), true)
		_stext(c, Vector2(vx + 28 + bw + 6, y), UiStyle.fmt_int(t.integrity), UiStyle.TEXT_STRONG, 11)
		var ax := ctr.x + 10.0
		_stext(c, Vector2(ax, y), "APS", UiStyle.TEXT_MUTED, 9, true)
		for i in t.hull.aps_charges:
			var full := t.aps >= float(i + 1)
			var r := Rect2(ax + 30 + i * 10, y - 8, 7, 7)
			if full:
				c.draw_rect(r, UiStyle.COVER, true)
			else:
				c.draw_rect(r, UiStyle.TEXT_FAINT, false, 1.0)
		var hr := t.heat / t.hull.heat_capacity
		_stext(c, Vector2(ctr.x + 80, y), "OVERHEAT" if t.overheated else "HEAT %d%%" % int(hr * 100.0), UiStyle.GOOD if t.overheated else UiStyle.TEXT_MUTED, 9, true)
		y -= 17.0
		# Range, closing, time.
		var d := p.global_position.distance_to(t.global_position)
		var closing := (p.velocity - t.velocity).dot((t.global_position - p.global_position).normalized())
		_centred_row(c, ctr.x, y, [["%.2f km" % (d / 1000.0), UiStyle.TEXT_STRONG, false, 12], ["%+.0f m/s" % closing, UiStyle.TEXT, false, 11], ["%d:%02d" % [secs / 60, secs % 60], UiStyle.TEXT_MUTED, false, 11]], 14.0)
		y -= 15.0
		_stext(c, Vector2(ctr.x - 150, y), t.display_name, UiStyle.ACCENT_TEXT, 11, true, HORIZONTAL_ALIGNMENT_CENTER, 300)
		y -= 17.0
	else:
		_stext(c, Vector2(ctr.x - 150, y), "NO TARGET  %d:%02d" % [secs / 60, secs % 60], UiStyle.TEXT_FAINT, 10, true, HORIZONTAL_ALIGNMENT_CENTER, 300)
		y -= 17.0
	# Warnings on top (newest last), fading in and out.
	var keys := _warn_state.keys()
	for i in range(keys.size() - 1, -1, -1):
		var st: Dictionary = _warn_state[keys[i]]
		var a := UiStyle.ease_out(float(st["p"]))
		var col: Color = st["color"]
		col.a *= a
		_stext(c, Vector2(ctr.x - 200, y), String(st["text"]), col, 10, true, HORIZONTAL_ALIGNMENT_CENTER, 400)
		y -= 15.0


## Below the ring: one compact card per ability slot (key, name, state with a bar); then the
## key hint.
func _draw_abilities(c: Control, top_ctr: Vector2) -> void:
	var p := battle.view()
	var n := p.abilities.size()
	var boxes := n
	var y := top_ctr.y
	if boxes > 0:
		var total := boxes * ABILITY_W + (boxes - 1) * 6.0
		var x := roundf(top_ctr.x - total * 0.5)
		for i in n:
			var a: Ability = p.abilities[i]
			var stripe := UiStyle.ACCENT if a.active() else (UiStyle.GOOD if a.ready() else UiStyle.FRAME)
			UiStyle.draw_card(c, Rect2(x, y, ABILITY_W, ABILITY_H), stripe)
			_stext(c, Vector2(x + 9, y + 13), "%d  %s" % [i + 1, a.short_name()], UiStyle.TEXT_STRONG, 9, true)
			var state := "READY"
			var col := UiStyle.GOOD
			var ratio := 1.0
			if a.charges >= 0.0:
				# Charge ability: whole charges left, and time to the next one while refilling.
				var whole := int(a.charges)
				state = "%d / %d" % [whole, a.max_charges()]
				if whole < a.max_charges():
					state += "  +%.0fs" % ceilf((1.0 - (a.charges - float(whole))) * float(a.def().get("recharge", 10.0)))
				col = UiStyle.GOOD if whole > 0 else UiStyle.TEXT_MUTED
				ratio = a.charges / float(maxi(a.max_charges(), 1))
			elif a.active():
				state = "ACTIVE %.1fs" % a.active_left
				col = UiStyle.ACCENT_TEXT
				ratio = a.active_left / maxf(float(a.def().get("duration", 1.0)), 0.01)
			elif not a.ready():
				state = "%.0fs" % ceilf(a.cooldown_left)
				col = UiStyle.TEXT_MUTED
				ratio = 1.0 - a.cooldown_left / maxf(float(a.def().get("cooldown", 1.0)), 0.01)
			_stext(c, Vector2(x + 9, y + 26), state, col, 11)
			UiStyle.draw_bar(c, Rect2(x + 9, y + ABILITY_H - 5, ABILITY_W - 18, 2), ratio, col)
			x += ABILITY_W + 6.0
		y += ABILITY_H + 14.0
	_stext(c, Vector2(top_ctr.x - 150, y), "F1 Controls    Esc Pause", UiStyle.TEXT_FAINT, 9, true, HORIZONTAL_ALIGNMENT_CENTER, 300)


func _draw_weapon_line(c: Control, pos: Vector2, m: WeaponMount) -> void:
	var st := m.status_text()
	var col := UiStyle.WARNING
	match st:
		"READY":
			col = UiStyle.GOOD
		"FIRING", "PD ENGAGING":
			col = UiStyle.ACCENT_TEXT
		"OVERHEAT", "EMPTY":
			col = UiStyle.HOSTILE
		"NO ARC", "OUT OF RANGE", "NO TARGET", "LOW ODDS":
			col = UiStyle.TEXT_FAINT
	if m.charging:
		col = UiStyle.ACCENT_TEXT
	var active := m.charging or st == "PD ENGAGING"
	_stext(c, pos, "PD" if m.pd_mode else "", UiStyle.COVER, 9, true, HORIZONTAL_ALIGNMENT_LEFT, 40)
	_stext(c, pos + Vector2(44, 0), m.def.display_name, UiStyle.ACCENT_TEXT if active else UiStyle.TEXT_STRONG, 12)
	_stext(c, pos + Vector2(150, 0), m.ammo_text(), UiStyle.TEXT, 11, false, HORIZONTAL_ALIGNMENT_RIGHT, 48)
	_stext(c, pos + Vector2(206, 0), st, col, 9, true)
	# Reload / charge progress as a hairline under the weapon name.
	var progress := -1.0
	var pcol := UiStyle.WARNING
	if m.reload_left > 0.0:
		progress = 1.0 - m.reload_left / maxf(m.def.reload_time, 0.01)
	elif m.charging:
		progress = m.charge / m.def.charge_time
		pcol = UiStyle.ACCENT
	if progress >= 0.0:
		c.draw_rect(Rect2(pos.x + 44, pos.y + 3, 150, 1), Color(1, 1, 1, 0.08), true)
		c.draw_rect(Rect2(pos.x + 44, pos.y + 3, 150 * clampf(progress, 0.0, 1.0), 1), pcol, true)


## Locked-target bracket: four L-shaped corner ticks (the panels' signature detail).
func _bracket(c: Control, center: Vector2, r: float, col: Color) -> void:
	var l := maxf(r * 0.35, 5.0)
	var ctr := center.round()
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var corner := ctr + Vector2(sx * r, sy * r).round()
			c.draw_line(corner, corner - Vector2(sx * l, 0), col, 1.0)
			c.draw_line(corner, corner - Vector2(0, sy * l), col, 1.0)


func _diamond(c: Control, center: Vector2, r: float, col: Color) -> void:
	var v := center.round()
	c.draw_polyline(PackedVector2Array([v + Vector2(0, -r), v + Vector2(r, 0), v + Vector2(0, r), v + Vector2(-r, 0), v + Vector2(0, -r)]), col, 1.0)


func _edge_arrow(c: Control, world: Vector3, vs: Vector2, col: Color, label: String) -> void:
	var local := battle.camera.global_transform.affine_inverse() * world
	var dir := Vector2(local.x, -local.y)
	if dir.length_squared() < 0.0001:
		dir = Vector2.DOWN
	dir = dir.normalized()
	var center := vs * 0.5
	var half := vs * 0.5 - Vector2(48, 48)
	var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	var pos := center + dir * k
	var perp := Vector2(-dir.y, dir.x)
	c.draw_polyline(PackedVector2Array([pos - dir * 5.0 + perp * 7.0, pos + dir * 9.0, pos - dir * 5.0 - perp * 7.0]), col, 1.2)
	if label != "":
		# Inside the arrow, kept on screen (labels at the side edges used to clip).
		var lw := UiStyle.text_width(label, 10, true) + 8.0
		var lp := pos - dir * 26.0 + Vector2(-lw * 0.5, 4)
		lp.x = clampf(lp.x, 8.0, vs.x - lw - 8.0)
		UiStyle.draw_label(c, lp, label, col, HORIZONTAL_ALIGNMENT_CENTER, lw)
