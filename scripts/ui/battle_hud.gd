class_name BattleHUD
extends CanvasLayer
## In-battle HUD in the Field Console style (docs/ui_style.md, docs/hud.md):
## top ribbon, ship panel (bottom-left), telescope panel (bottom-right), warning cards
## (top centre), controls drawer (F1), pause/result panel, and world markers.
## Everything is immediate-mode drawn; panels open with sharp wipes (HudPanel).

const SHIP_W := 450.0
const CENTER_W := 760.0
const HELP_ROWS := [
	["W / S", "Close / open range to target"],
	["A / D", "Strafe left / right"],
	["Space / Ctrl", "Strafe up / down"],
	["Shift", "Boost (main drive, along the nose)"],
	["V", "Quick boost"],
	["Z", "Flight assist on / off"],
	["Mouse", "Steer the nose"],
	["Q / E", "Roll"],
	["C (hold)", "Nose to target / railgun lead"],
	["Group keys", "Fire weapon group 1-6 (default LMB RMB R F G X)"],
	["6 - 0, -", "Fire at will, group 1-6"],
	["Alt + mouse", "Move the aim point (telescope)"],
	["1 - 5", "Aim presets"],
	["Tab", "Next target"],
	["B", "Point-defense mode"],
	["Wheel", "Camera zoom"],
	["Esc", "Pause"],
]

var battle: Battle
var targeting: TargetingWindow
var show_help := false

var _root: Control
var _markers: Control
var _ribbon: Control
var _warnings: Control
var _ship_panel: HudPanel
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

	_markers = _full_rect_canvas(_draw_markers)
	_ribbon = _full_rect_canvas(_draw_ribbon)
	_warnings = _full_rect_canvas(_draw_warnings)

	_ship_panel = HudPanel.new()
	_ship_panel.grow_up = true
	_ship_panel.draw_fn = _draw_ship_panel
	_ship_panel.open = true
	_root.add_child(_ship_panel)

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
	_ship_panel.full_size = Vector2(SHIP_W, _ship_panel_height())
	_ship_panel.anchor_point = Vector2(UiStyle.GAP, vs.y - UiStyle.GAP)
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

func _ship_panel_height() -> float:
	var n := battle.player.mounts.size()
	var chip_rows := ceili(_used_groups().size() / 2.0)
	return UiStyle.HEADER_HEIGHT + UiStyle.PADDING + 5 * 28.0 + 26.0 + n * (UiStyle.ROW_HEIGHT + 4.0) \
		+ 26.0 + chip_rows * 26.0 + UiStyle.PADDING


## Indices of groups that have at least one member.
func _used_groups() -> Array[int]:
	var out: Array[int] = []
	var p := battle.player
	for i in p.groups.size():
		if not p.groups[i].members.is_empty():
			out.append(i)
	return out


func _draw_ship_panel(c: Control, full: Vector2) -> void:
	var p := battle.player
	var h := p.hull
	UiStyle.draw_panel(c, Rect2(Vector2.ZERO, full))
	UiStyle.draw_title(c, Vector2(UiStyle.PADDING, 20), h.display_name)
	# Status tags, right to left.
	var tx := full.x - UiStyle.PADDING
	var tags: Array = [
		["FA", p.flight_assist, true],
		["BOOST", p.boost and p.drive_throttle > 0.0, true],
		["QB" if p.qb_cooldown <= 0.0 else "QB %.1f" % p.qb_cooldown, false, p.qb_cooldown <= 0.0],
	]
	for tag: Array in tags:
		var tw := UiStyle.label_font().get_string_size(String(tag[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
		tx -= tw
		UiStyle.draw_tag(c, Vector2(tx, 6), tag[0], tag[1], tag[2])
		tx -= 4.0

	var x := UiStyle.PADDING
	var w := full.x - UiStyle.PADDING * 2.0
	var y := UiStyle.HEADER_HEIGHT + UiStyle.PADDING
	var heat_ratio := p.heat / h.heat_capacity
	var rows: Array = [
		["APS", "%s / %s" % [UiStyle.fmt_int(p.aps), UiStyle.fmt_int(h.max_aps)], p.aps / h.max_aps, UiStyle.COVER, UiStyle.TEXT_STRONG],
		["APS reserve", UiStyle.fmt_int(p.aps_reserve), p.aps_reserve / maxf(h.aps_reserve, 1.0), UiStyle.COVER.darkened(0.35), UiStyle.TEXT_STRONG if p.aps_reserve > 0.0 else UiStyle.HOSTILE],
		["Integrity", "%s / %s" % [UiStyle.fmt_int(p.integrity), UiStyle.fmt_int(h.max_integrity)], p.integrity / h.max_integrity, UiStyle.health_color(p.integrity / h.max_integrity), UiStyle.TEXT_STRONG],
		["Heat", "OVERHEAT" if p.overheated else "%d%%" % int(heat_ratio * 100.0), heat_ratio, UiStyle.HOSTILE if p.overheated else UiStyle.WARNING, UiStyle.HOSTILE if p.overheated else UiStyle.TEXT_STRONG],
		["Propellant", "%s m/s" % UiStyle.fmt_int(p.propellant), p.propellant / h.propellant_dv, UiStyle.FRIENDLY, UiStyle.TEXT_STRONG if p.propellant > h.propellant_dv * 0.15 else UiStyle.WARNING],
	]
	for r: Array in rows:
		UiStyle.draw_label(c, Vector2(x, y + 11), r[0])
		UiStyle.draw_text(c, Vector2(x, y + 12), r[1], r[4], 12, HORIZONTAL_ALIGNMENT_RIGHT, w)
		UiStyle.draw_bar(c, Rect2(x, y + 17, w, 3), r[2], r[3])
		y += 28.0

	# Weapons section
	UiStyle.draw_label(c, Vector2(x, y + 15), "Weapons")
	if p.overheated:
		UiStyle.draw_label(c, Vector2(x, y + 15), "Offline: overheat", UiStyle.HOSTILE, HORIZONTAL_ALIGNMENT_RIGHT, w)
	UiStyle.draw_rule(c, Vector2(x, y + 21), w)
	y += 26.0
	for m in p.mounts:
		_draw_weapon_row(c, Rect2(x, y, w, UiStyle.ROW_HEIGHT), m)
		y += UiStyle.ROW_HEIGHT + 4.0

	# Groups: one chip per configured group, accent while firing/latched.
	UiStyle.draw_label(c, Vector2(x, y + 15), "Groups")
	UiStyle.draw_label(c, Vector2(x, y + 15), "Esc to edit", UiStyle.TEXT_FAINT, HORIZONTAL_ALIGNMENT_RIGHT, w)
	UiStyle.draw_rule(c, Vector2(x, y + 21), w)
	y += 26.0
	var used := _used_groups()
	var chip_w := (w - 4.0) / 2.0
	for k in used.size():
		var g: FireGroup = p.groups[used[k]]
		var r := Rect2(x + (k % 2) * (chip_w + 4.0), y + floorf(k / 2.0) * 26.0, chip_w, 22.0)
		var on := g.active()
		UiStyle.draw_card(c, r, UiStyle.ACCENT if on else UiStyle.FRIENDLY)
		UiStyle.draw_label(c, r.position + Vector2(9, 15), Controls.binding_text(Controls.fire_action(used[k])), UiStyle.ACCENT_TEXT if on else UiStyle.TEXT_MUTED)
		var label := g.name if g.name != "" else "Group %d" % (used[k] + 1)
		UiStyle.draw_text(c, r.position + Vector2(48, 16), label.left(14), UiStyle.ACCENT_TEXT if g.latched else UiStyle.TEXT_STRONG, 11)
		var tag := "AUTO" if g.fire_at_will else ("RPL" if g.ripple else "")
		if tag != "":
			UiStyle.draw_label(c, r.position + Vector2(0, 15), tag, UiStyle.ACCENT_TEXT if g.fire_at_will else UiStyle.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 6.0, 9)


func _draw_weapon_row(c: Control, r: Rect2, m: WeaponMount) -> void:
	var st := m.status_text()
	var active := m.laser_active or m.charging or st == "PD ENGAGING"
	var progress := -1.0
	var pcol := UiStyle.TEXT_MUTED
	if m.reload_left > 0.0:
		progress = 1.0 - m.reload_left / maxf(m.def.reload_time, 0.01)
		pcol = UiStyle.WARNING
	elif m.charging:
		progress = m.charge / m.def.charge_time
		pcol = UiStyle.ACCENT
	elif m.cooldown > 0.0 and m.def.fire_interval > 0.3:
		progress = 1.0 - m.cooldown / m.def.fire_interval
	UiStyle.draw_card(c, r, UiStyle.ACCENT if active else UiStyle.FRIENDLY, false, progress, pcol)
	var base := r.position.y + 17.0
	UiStyle.draw_label(c, Vector2(r.position.x + 11, base), m.group_keys(), UiStyle.ACCENT_TEXT if m.fire_level >= 2 else UiStyle.TEXT_MUTED)
	UiStyle.draw_text(c, Vector2(r.position.x + 84, base), m.def.display_name, UiStyle.TEXT_STRONG, 12)
	UiStyle.draw_text(c, Vector2(r.position.x + 180, base), m.ammo_text(), UiStyle.TEXT, 12, HORIZONTAL_ALIGNMENT_RIGHT, 70)
	var col := UiStyle.TEXT
	match st:
		"READY":
			col = UiStyle.GOOD
		"FIRING", "PD ENGAGING":
			col = UiStyle.ACCENT_TEXT
		"OVERHEAT", "EMPTY":
			col = UiStyle.HOSTILE
		"NO ARC", "OUT OF RANGE", "NO TARGET", "LOW ODDS":
			col = UiStyle.TEXT_FAINT
		_:
			col = UiStyle.WARNING
	if m.charging:
		col = UiStyle.ACCENT_TEXT
	UiStyle.draw_label(c, Vector2(r.position.x + 266, base), st, col)
	if m.def.pd_capable:
		var tw := UiStyle.label_font().get_string_size("PD", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
		UiStyle.draw_tag(c, Vector2(r.end.x - 4.0 - tw, r.position.y + 4), "PD", m.pd_mode)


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
	var titles := {"victory": "Targets destroyed", "defeat": "Ship lost", "retreat": "Disengaged", "aborted": "Aborted"}
	var colours := {"victory": UiStyle.GOOD, "defeat": UiStyle.HOSTILE, "retreat": UiStyle.WARNING}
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
	if p.propellant < p.hull.propellant_dv * 0.15:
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
			UiStyle.draw_label(c, sp + Vector2(r + 14, -4), s.display_name, UiStyle.ACCENT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			UiStyle.draw_text(c, sp + Vector2(r + 14, 11), "%.2f km" % (d / 1000.0), UiStyle.TEXT, 12)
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
	var nose: Variant = _project(p.global_position + p.forward() * dist)
	if nose != null:
		c.draw_arc(nose, 9.0, 0.0, TAU, 24, UiStyle.TEXT_STRONG, 1.0, true)
		c.draw_rect(Rect2((nose as Vector2) - Vector2(1, 1), Vector2(2, 2)), UiStyle.TEXT_STRONG, true)
	var want: Variant = _project(p.global_position + (-p.desired_basis.z) * dist)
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
	if rv.length() > 2.0:
		var pro: Variant = _project(p.global_position + rv.normalized() * dist)
		if pro != null:
			var v := (pro as Vector2).round()
			c.draw_arc(v, 5.0, 0.0, TAU, 16, UiStyle.TEXT_MUTED, 1.0, true)
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
				c.draw_line(v + d * 5.0, v + d * 10.0, UiStyle.TEXT_MUTED, 1.0)
			UiStyle.draw_text(c, v + Vector2(13, 14), "%s m/s" % UiStyle.fmt_int(rv.length()), UiStyle.TEXT_MUTED, 11)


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
		UiStyle.draw_label(c, pos - dir * 26.0 + Vector2(-60, 4), label, col, HORIZONTAL_ALIGNMENT_CENTER, 120)
