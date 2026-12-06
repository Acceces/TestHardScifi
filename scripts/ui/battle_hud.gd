class_name BattleHUD
extends CanvasLayer
## In-battle HUD in the Field Console style (docs/ui_style.md, docs/hud.md):
## top ribbon, the ship readout overlay around the locked target (so the eyes never leave
## it), telescope panel (bottom-right), warning cards (top centre), controls drawer (F1),
## pause/result panel, and world markers.
## Everything is immediate-mode drawn; panels open with sharp wipes (HudPanel).

const SHIP_W := 450.0
## Overlay ring around the locked target: gauge radius, column gap, text widths.
const RING_R := 118.0
const RING_GAP := 16.0
const LEFT_W := 190.0
const RIGHT_W := 300.0
const LINE_H := 17.0
const CENTER_W := 760.0
const HELP_ROWS := [
	["Shift", "Main drive: pushes along the nose"],
	["W A S D", "RCS forward / left / back / right (camera relative)"],
	["E / Q", "RCS up / down"],
	["X (hold)", "Brake against the target (turns and burns)"],
	["Z / V (hold)", "Burn along relative prograde / toward the target"],
	["R (hold)", "Stop: turn and burn your own speed off"],
	["Mouse", "Steer the nose"],
	["MMB", "Nose tracking on / off"],
	["Group keys", "Fire a group / toggle its fire at will (set in the group editor)"],
	["Alt + mouse", "Move the aim point (telescope)"],
	["1 - 5", "Aim presets"],
	["Space", "Match velocity with the target (again or Shift: cancel)"],
	["T", "Next target"],
	["B", "Point-defense mode"],
	["C", "Camera mode: LOCK on target / FREE (mouse-aim)"],
	["Alt (FREE)", "Look around without steering"],
	["Wheel", "Camera zoom (FREE: field of view)"],
	["Esc", "Pause"],
]

var battle: Battle
var targeting: TargetingWindow
var show_help := false

var _root: Control
var _markers: Control
var _ribbon: Control
var _warnings: Control
## Smoothed screen centre of the overlay ring (follows the locked target).
var _ring_pos := Vector2.ZERO
var _ring_placed := false
var _help_panel: HudPanel
var _center_panel: HudPanel
## Group editor shown under the pause panel (built on pause, freed on resume).
var _groups_box: Control
var _groups_panel: ConsolePanel
var _groups_t := 0.0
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
	_ribbon = _full_rect_canvas(_draw_ribbon)
	_warnings = _full_rect_canvas(_draw_warnings)

	_help_panel = HudPanel.new()
	_help_panel.draw_fn = _draw_help_panel
	_root.add_child(_help_panel)

	targeting = TargetingWindow.new()
	targeting.battle = battle
	_root.add_child(targeting)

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
	var p := battle.player
	# Layout: panels anchored to edges with GAP margins.
	_update_ring_pos(delta, vs)
	_help_panel.open = show_help
	_help_panel.full_size = Vector2(SHIP_W, UiStyle.HEADER_HEIGHT + UiStyle.PADDING * 2.0 + HELP_ROWS.size() * 20.0)
	_help_panel.anchor_point = Vector2(UiStyle.GAP, UiStyle.HEADER_HEIGHT + UiStyle.GAP)
	_center_panel.open = battle.paused or battle.result != ""
	_center_panel.full_size = Vector2(CENTER_W, 150)
	_center_panel.anchor_point = Vector2(roundf((vs.x - CENTER_W) * 0.5), roundf(vs.y * 0.18))
	_update_groups_editor(delta, vs)
	# Target switch: the bracket sweeps in.
	if p.target != _last_target:
		_last_target = p.target
		_target_anim = 0.0
	_target_anim = minf(_target_anim + delta / UiStyle.DRAWER_TIME, 1.0)
	_update_warnings(delta)
	targeting.update_view()
	_markers.queue_redraw()
	_ribbon.queue_redraw()
	_warnings.queue_redraw()


# ------------------------------------------------------------------ ribbon

func _draw_ribbon(c: Control) -> void:
	var w := c.size.x
	var h := UiStyle.HEADER_HEIGHT
	c.draw_rect(Rect2(0, 0, w, h), UiStyle.RIBBON, true)
	c.draw_rect(Rect2(0, h - 1.0, w, 1.0), UiStyle.FRAME, true)
	var p := battle.player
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

## Indices of groups that have at least one member.
func _used_groups() -> Array[int]:
	var out: Array[int] = []
	var p := battle.player
	for i in p.groups.size():
		if not p.groups[i].members.is_empty():
			out.append(i)
	return out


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
	var p := battle.player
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
	var prompts: Array = [["Enter", "Return to setup"]] if battle.result != "" else [["Esc", "Resume"], ["Enter", "Abort battle"]]
	var gap := 6.0
	var bw := (full.x - UiStyle.PADDING * 2.0 - gap * (prompts.size() - 1)) / prompts.size()
	for i in prompts.size():
		var r := Rect2(UiStyle.PADDING + i * (bw + gap), full.y - UiStyle.PADDING - 30.0, bw, 30.0)
		c.draw_rect(r, Color(0.105, 0.110, 0.105, 0.92), true)
		c.draw_rect(r.grow(-0.5), Color(0.27, 0.28, 0.265, 0.95), false, 1.0)
		var text := "%s  |  %s" % [String(prompts[i][0]).to_upper(), String(prompts[i][1]).to_upper()]
		c.draw_string(UiStyle.caps_font(), Vector2(r.position.x, r.position.y + 20), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, UiStyle.TEXT)


# ------------------------------------------------------------------ pause: group editor

func _update_groups_editor(delta: float, vs: Vector2) -> void:
	var want := battle.paused and battle.result == ""
	if want and _groups_box == null:
		_groups_box = Control.new()
		_groups_box.clip_contents = true
		_groups_box.theme = UiStyle.theme()
		_root.add_child(_groups_box)
		_groups_panel = ConsolePanel.new("Weapon groups", "PAUSED")
		_groups_panel.opaque = true
		var editor := GroupEditor.new()
		var mounts: Array = []
		for hp: Dictionary in battle.player.hull.hardpoints:
			var m := battle.player.mount_by_id(String(hp["id"]))
			mounts.append({"id": String(hp["id"]), "weapon": m.def.display_name if m else ""})
		editor.setup(battle.player.groups, mounts)
		editor.changed.connect(battle.save_groups)
		_groups_panel.add_child(editor)
		_groups_box.add_child(_groups_panel)
		var edge := ColorRect.new()
		edge.name = "Edge"
		edge.color = UiStyle.EDGE_LINE
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_groups_box.add_child(edge)
		_groups_t = 0.0
	if _groups_box == null:
		return
	_groups_t = move_toward(_groups_t, 1.0 if want else 0.0, delta / UiStyle.DRAWER_TIME)
	var full := _groups_panel.get_combined_minimum_size()
	full.x = maxf(full.x, CENTER_W)
	_groups_panel.size = full
	var h := roundf(full.y * UiStyle.ease_out(_groups_t))
	_groups_box.position = Vector2(roundf((vs.x - full.x) * 0.5), _center_panel.anchor_point.y + 150.0 + UiStyle.GAP)
	_groups_box.size = Vector2(full.x, h)
	var edge := _groups_box.get_node("Edge") as ColorRect
	edge.visible = _groups_t > 0.0 and _groups_t < 1.0
	edge.position = Vector2(0, h - 1.0)
	edge.size = Vector2(full.x, 1.0)
	if not want and _groups_t <= 0.0:
		_groups_box.queue_free()
		_groups_box = null


# ------------------------------------------------------------------ warnings

func _current_warnings() -> Array:
	var p := battle.player
	var out: Array = []
	for s in battle.enemies_of(p):
		for m in s.mounts:
			if m.charging and m.engaged_target == p:
				out.append(["rail_%d" % s.get_instance_id(), "Rail charge  |  %s" % s.display_name, UiStyle.HOSTILE])
	var inbound := battle.missiles_targeting(p)
	if inbound > 0:
		out.append(["missiles", "Missiles inbound  |  %d" % inbound, UiStyle.HOSTILE])
	if p.aps <= 0.0:
		out.append(["aps", "APS down", UiStyle.HOSTILE])
	elif p.aps_reserve <= 0.0:
		out.append(["reserve", "APS reserve exhausted", UiStyle.WARNING])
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


func _draw_warnings(c: Control) -> void:
	var w := 380.0
	var x := roundf((c.size.x - w) * 0.5)
	var y := UiStyle.HEADER_HEIGHT + UiStyle.GAP
	for key: String in _warn_state:
		var st: Dictionary = _warn_state[key]
		var p := UiStyle.ease_out(float(st["p"]))
		var alive: bool = st["alive"]
		# Appearing: wipe in from the left with a bright leading edge. Leaving: collapse.
		var cw := roundf(w * p) if alive else w
		var ch := UiStyle.ROW_HEIGHT if alive else roundf(UiStyle.ROW_HEIGHT * p)
		if cw < 2.0 or ch < 2.0:
			continue
		var r := Rect2(x, y, cw, ch)
		UiStyle.draw_card(c, r, st["color"])
		if alive and p >= 0.98:
			UiStyle.draw_label(c, Vector2(x + 12, y + 17), st["text"], UiStyle.TEXT_STRONG, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		elif alive:
			c.draw_rect(Rect2(x + cw - 1.0, y, 1.0, ch), UiStyle.EDGE_LINE, true)
		y += ch + 4.0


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
	var p := battle.player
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


## Terrain marker (asteroid), muted so it never competes with ship markers: corner brackets
## around it with name and range when on screen, an edge arrow with the same label when not.
func _draw_terrain(c: Control) -> void:
	var rock := battle.asteroid
	if rock == null:
		return
	var vs := c.size
	var col := Color(UiStyle.TEXT_MUTED, 0.75)
	var p := battle.player.global_position
	var label := "ASTEROID  %.1f km" % (rock.surface_distance(p) / 1000.0)
	var sp: Variant = _project(rock.global_position)
	var screen := Rect2(Vector2.ZERO, vs).grow(-30)
	var r := 40.0
	if sp != null:
		var edge: Variant = _project(rock.global_position + battle.camera.global_basis.x * rock.bound_radius() * 0.8)
		if edge != null:
			r = maxf((edge as Vector2).distance_to(sp), 18.0)
	if sp == null or not screen.grow(r * 0.8).has_point(sp):
		_edge_arrow(c, rock.global_position, vs, col, label)
		return
	var v := sp as Vector2
	if not screen.has_point(v) or r > vs.y * 0.45:
		# Partly in view (centre off screen, or it fills the frame): pin the label to the
		# part of it nearest the middle of the screen instead of drawing brackets.
		var mid := vs * 0.5
		var toward := (mid - v).normalized()
		# Just inside the rock's near edge, but clear of the target ring in the middle.
		var at := v + toward * maxf(r - 90.0, 0.0)
		if at.distance_to(mid) < 300.0:
			at = mid - toward * 300.0
		at = at.clamp(Vector2(40, 60), vs - Vector2(220, 60))
		UiStyle.draw_label(c, at, label, col)
		return
	var arm := minf(r * 0.3, 22.0)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var corner := v + Vector2(sx, sy) * r
			c.draw_line(corner, corner - Vector2(sx * arm, 0), col, 1.0)
			c.draw_line(corner, corner - Vector2(0, sy * arm), col, 1.0)
	UiStyle.draw_label(c, v + Vector2(-r, -r - 8.0), label, col)


func _draw_markers(c: Control) -> void:
	var vs := c.size
	var p := battle.player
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
	_draw_terrain(c)
	if battle.camera.free_mode:
		_draw_flight_aids(c)
	_draw_markers(c)
	_draw_ring(c)


# ------------------------------------------------------------------ ship overlay ring

## The ring sits on the locked target (or the screen centre without one), smoothed so
## camera shake doesn't make the text swim, and clamped so the columns stay on screen.
func _update_ring_pos(delta: float, vs: Vector2) -> void:
	var p := battle.player
	var want := vs * 0.5
	var lo := Vector2(UiStyle.GAP + LEFT_W + RING_GAP + RING_R, UiStyle.HEADER_HEIGHT + 60.0 + RING_R)
	var hi := Vector2(vs.x - UiStyle.GAP - RIGHT_W - RING_GAP - RING_R, vs.y - 90.0 - RING_R)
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


func _draw_ring(c: Control) -> void:
	var p := battle.player
	if not p.alive:
		return
	var h := p.hull
	var ctr := _ring_pos.round()
	var t := p.target
	var aps_r := p.aps / h.max_aps
	var int_r := p.integrity / h.max_integrity
	var heat_r := p.heat / h.heat_capacity
	var prop_r := p.propellant / h.propellant_dv
	var int_col := UiStyle.health_color(int_r)
	var heat_col := UiStyle.HOSTILE if p.overheated else UiStyle.WARNING
	# Gauges fill bottom -> top. Left: APS (outer), integrity (inner).
	# Right: heat (outer), propellant (inner).
	_gauge(c, ctr, RING_R, PI * 0.75, PI * 0.5, aps_r, UiStyle.COVER)
	_gauge(c, ctr, RING_R - 7.0, PI * 0.75, PI * 0.5, int_r, int_col)
	_gauge(c, ctr, RING_R, PI * 0.25, -PI * 0.5, heat_r, heat_col)
	_gauge(c, ctr, RING_R - 7.0, PI * 0.25, -PI * 0.5, prop_r, UiStyle.FRIENDLY)

	# Top: target name and range. Bottom: drive / tracking tags.
	if t and t.alive:
		var d := p.global_position.distance_to(t.global_position)
		_stext(c, ctr + Vector2(-150, -RING_R - 22), t.display_name, UiStyle.ACCENT_TEXT, 11, true, HORIZONTAL_ALIGNMENT_CENTER, 300)
		_stext(c, ctr + Vector2(-150, -RING_R - 7), "%.2f km" % (d / 1000.0), UiStyle.TEXT_STRONG, 12, false, HORIZONTAL_ALIGNMENT_CENTER, 300)
	# DRIVE and FREE tags removed 2026-12-06 (user request): the plume and the camera show both.
	var tags: Array = [["TRACK", p.tracking], ["MATCH", battle.player_controller != null and battle.player_controller.matching],
		[_hold_tag(), battle.player_controller != null and battle.player_controller.attitude_hold != ""]]
	var tw := 0.0
	for tag: Array in tags:
		tw += UiStyle.label_font().get_string_size(String(tag[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0 + 4.0
	var tx := ctr.x - (tw - 4.0) * 0.5
	for tag: Array in tags:
		tx += UiStyle.draw_tag(c, Vector2(tx, ctr.y + RING_R + 6.0), tag[0], tag[1]) + 4.0

	# Left column: ship status, right-aligned against the ring; colour ticks match the arcs.
	var lx := ctr.x - RING_R - RING_GAP
	var rows: Array = [
		["APS", "%s / %s" % [UiStyle.fmt_int(p.aps), UiStyle.fmt_int(h.max_aps)], UiStyle.COVER, UiStyle.TEXT_STRONG if p.aps > 0.0 else UiStyle.HOSTILE],
		["Reserve", UiStyle.fmt_int(p.aps_reserve), UiStyle.COVER.darkened(0.35), UiStyle.TEXT_STRONG if p.aps_reserve > 0.0 else UiStyle.HOSTILE],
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

	# Right column: weapons, then groups.
	var rx := ctr.x + RING_R + RING_GAP
	var n := p.mounts.size()
	var ry := ctr.y - (n + 1) * LINE_H * 0.5 + 12.0
	for m in p.mounts:
		_draw_weapon_line(c, Vector2(rx, ry), m)
		ry += LINE_H
	var gx := rx
	for gi in _used_groups():
		var g: FireGroup = p.groups[gi]
		var key := Controls.key_text(g.fire_key)
		var label := "%s %s%s" % [key if key != "" else "--", g.name if g.name != "" else "Group %d" % (gi + 1), " AUTO" if g.fire_at_will else ""]
		var col := UiStyle.ACCENT_TEXT if g.active() else (UiStyle.TEXT_MUTED if key != "" else UiStyle.TEXT_FAINT)
		_stext(c, Vector2(gx, ry + 2), label, col, 9, true)
		gx += UiStyle.label_font().get_string_size(label.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 14.0
		if gx > rx + RIGHT_W:
			gx = rx
			ry += 13.0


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
	var active := m.laser_active or m.charging or st == "PD ENGAGING"
	_stext(c, pos, m.group_keys(), UiStyle.ACCENT_TEXT if m.fire_level >= 2 else UiStyle.TEXT_MUTED, 9, true, HORIZONTAL_ALIGNMENT_LEFT, 40)
	_stext(c, pos + Vector2(44, 0), m.def.display_name, UiStyle.ACCENT_TEXT if active else UiStyle.TEXT_STRONG, 12)
	_stext(c, pos + Vector2(150, 0), m.ammo_text(), UiStyle.TEXT, 11, false, HORIZONTAL_ALIGNMENT_RIGHT, 48)
	_stext(c, pos + Vector2(206, 0), st + (" PD" if m.pd_mode else ""), col, 9, true)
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
