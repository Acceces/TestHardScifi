class_name BattleHUD
extends CanvasLayer
## In-battle HUD in the Field Console style (docs/ui_style.md, docs/hud.md). Every in-battle
## readout lives in the overlay around the locked target (so the eyes never leave it), in two
## minimal mirrored halves (2026-12-07): your ship on the left, the target on the right, text
## only for what needs a decision; range, warnings and active tags in the centre column. Separate: controls drawer (F1), pause/result
## panel, world markers, and the side cards in the replay spectator view.
## Everything is immediate-mode drawn; panels open with sharp wipes (HudPanel).

const SHIP_W := 450.0
## Overlay ring around the locked target: gauge radius, column gap, text widths.
const RING_R := 118.0
const RING_GAP := 16.0
const LINE_H := 17.0
const CENTER_W := 760.0
## Room the overlay needs above and below the ring (enemy block + warnings; tags + abilities).
const TOP_H := 70.0
const BOTTOM_H := 60.0
const HELP_ROWS := [
	["Shift", "Main drive: pushes along the nose"],
	["W A S D", "RCS forward / left / back / right (camera relative)"],
	["E / Q", "RCS up / down"],
	["R (hold)", "Stop: turn and burn your own speed off"],
	["Mouse", "Steer the nose"],
	["LMB (hold)", "Face target and charge the railgun; double-click locks facing"],
	["RMB", "Match target velocity: hold, or double-click to lock (Shift unlocks)"],
	["@abilities", "Abilities: cells, then countermeasure"],
	["T", "Next target"],
	["C", "Camera mode: LOCK on target / FREE (mouse-aim)"],
	["Alt (FREE)", "Look around without steering"],
	["Wheel", "Camera zoom (FREE: field of view)"],
	["Esc", "Pause"],
	["F2", "Post-processing preset (Shift: back)"],
]

var battle: Battle
var show_help := false
## Centre panel button under the mouse (-1 = none).
var _prompt_hover := -1

var _root: Control
var _markers: Control
var _replay_bar: Control
## In the replay's plain mode (tech mode OFF: minimal overlays) the bar fades out and this one-line
## hint at the bottom edge says how to bring it back (2026-12-09, user). 1 = bar fully shown.
var _replay_hint: Control
var _bar_k := 1.0
## The hint fades out after HINT_SHOW s and back in on any key press or mouse click (user,
## 2026-12-09). Seconds left showing it, and its own fade (1 = shown).
const HINT_SHOW := 3.0
var _hint_left := HINT_SHOW
var _hint_k := 1.0
## Smoothed screen centre of the overlay ring (follows the locked target).
var _ring_pos := Vector2.ZERO
var _ring_placed := false
var _help_panel: HudPanel
var _center_panel: HudPanel
## key -> {text, color, p (0..1 appear progress), alive}
var _warn_state: Dictionary = {}
## Event lines seen recently (key -> {t0 msec, frame}) for their one-time accent flash.
var _event_seen: Dictionary = {}
## Last seen values (key -> {v, t0 msec}) for change flashes on Integrity and ability chips.
var _change_seen: Dictionary = {}
var _last_target: Ship
var _target_anim := 1.0


## Damage glitch (2026-12-09, user: the UI glitches when the ship takes damage, scaling with it):
## a canvas shader on the HUD root (its children use the parent material), so only the UI glitches,
## never the 3D view. Bands of UI jump sideways (tearing), colours slip toward red / cyan, elements
## flicker, and the layer shakes. GLITCH_FULL damage = full strength; fades over GLITCH_FADE s.
const GLITCH_FULL := 40.0
const GLITCH_FADE := 0.7
## Any hit glitches at least this much (2026-12-09, user: autocannon rounds, 2 damage, should show
## a little; by damage alone they gave 0.05).
const GLITCH_MIN_HIT := 0.18
const GLITCH_SHADER := """
shader_type canvas_item;
uniform float glitch = 0.0;
uniform float seed = 0.0;

float h(float x) { return fract(sin(x * 91.3458 + seed * 47.853) * 43758.5453); }

void vertex() {
	// Tearing: bands of the UI (in each item's own space) jump sideways.
	float band = floor(VERTEX.y / 18.0);
	if (h(band) < glitch * 0.7) {
		VERTEX.x += (h(band + 13.7) - 0.5) * 90.0 * glitch;
	}
}

void fragment() {
	// COLOR already holds the texture (and the MSDF font coverage): don't sample TEXTURE again.
	vec4 c = COLOR;
	float r = h(floor(FRAGCOORD.y / 6.0) + 3.1);
	// Colour slips toward red or cyan, flicker dims elements.
	vec3 tint = r < 0.5 ? vec3(1.5, 0.55, 0.55) : vec3(0.55, 1.25, 1.4);
	c.rgb = mix(c.rgb, c.rgb * tint, step(1.0 - glitch * 0.8, r) * glitch);
	c.a *= 1.0 - 0.6 * glitch * step(0.82, h(seed + 5.0));
	COLOR = c;
}
"""
var _glitch := 0.0
var _glitch_mat: ShaderMaterial


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiStyle.theme()
	var gsh := Shader.new()
	gsh.code = GLITCH_SHADER
	_glitch_mat = ShaderMaterial.new()
	_glitch_mat.shader = gsh
	_root.material = _glitch_mat
	add_child(_root)

	_markers = _full_rect_canvas(_draw_markers_and_ring)
	_replay_bar = _full_rect_canvas(_draw_replay_bar)
	_replay_hint = _full_rect_canvas(_draw_replay_hint)

	_help_panel = HudPanel.new()
	_help_panel.draw_fn = _draw_help_panel
	_root.add_child(_help_panel)

	_center_panel = HudPanel.new()
	_center_panel.draw_fn = _draw_center_panel
	_center_panel.gui_input.connect(_on_center_input)
	_root.add_child(_center_panel)


func _full_rect_canvas(fn: Callable) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: fn.call(c))
	_root.add_child(c)
	return c


## The watched ship took `amount` damage: glitch harder (Battle.on_ship_hit).
func on_damage(amount: float) -> void:
	if battle.audio and battle.audio.muted():
		return  # rewinding / fast-forwarding / paused
	_glitch = minf(1.0, maxf(_glitch + amount / GLITCH_FULL, GLITCH_MIN_HIT))


func _update_glitch(delta: float) -> void:
	_glitch = move_toward(_glitch, 0.0, delta / GLITCH_FADE)
	_glitch_mat.set_shader_parameter("glitch", _glitch)
	_glitch_mat.set_shader_parameter("seed", floor(Time.get_ticks_msec() / 50.0))  # ~20 jumps a second
	offset = Vector2(Fx.vrand_range(-1.0, 1.0), Fx.vrand_range(-1.0, 1.0)) * 6.0 * _glitch if _glitch > 0.0 else Vector2.ZERO
	if _glitch > 0.0:
		_share_material(_root)


## Children draw with the root's glitch material (set every glitching frame: panels add labels).
func _share_material(n: Node) -> void:
	for c in n.get_children():
		if c is CanvasItem:
			(c as CanvasItem).use_parent_material = true
		_share_material(c)


func _process(delta: float) -> void:
	_update_glitch(delta)
	var vs := _root.size
	var p := battle.view()
	# Layout: panels anchored to edges with GAP margins.
	_update_ring_pos(delta, vs)
	_help_panel.open = show_help
	_help_panel.full_size = Vector2(SHIP_W, UiStyle.HEADER_HEIGHT + UiStyle.PADDING * 2.0 + HELP_ROWS.size() * 20.0)
	_help_panel.anchor_point = Vector2(UiStyle.GAP, UiStyle.GAP)
	_center_panel.open = (battle.paused or battle.result != "") and battle.replay == null
	_center_panel.mouse_filter = Control.MOUSE_FILTER_STOP if _center_panel.open else Control.MOUSE_FILTER_IGNORE
	_center_panel.full_size = Vector2(CENTER_W, 150)
	_center_panel.anchor_point = Vector2(roundf((vs.x - CENTER_W) * 0.5), roundf(vs.y * 0.18))
	# Target switch: the bracket sweeps in.
	if p.target != _last_target:
		_last_target = p.target
		_target_anim = 0.0
	_target_anim = minf(_target_anim + delta / UiStyle.DRAWER_TIME, 1.0)
	_update_warnings(delta)
	var fr := Engine.get_process_frames()
	for k: String in _event_seen.keys():
		if int(_event_seen[k]["frame"]) < fr - 2:
			_event_seen.erase(k)
	_markers.queue_redraw()
	if _replay_bar:
		var plain := battle.tech != null and battle.tech.mode == TechView.Mode.OFF
		_bar_k = move_toward(_bar_k, 0.0 if plain else 1.0, delta / 0.25)
		_replay_bar.visible = battle.replay != null and _bar_k > 0.0
		_replay_bar.modulate.a = _bar_k
		_replay_bar.queue_redraw()
		if not plain:
			_hint_left = HINT_SHOW  # shown afresh each time the plain mode starts
		_hint_left = maxf(_hint_left - delta, 0.0)
		_hint_k = move_toward(_hint_k, 1.0 if _hint_left > 0.0 else 0.0, delta / 0.4)
		_replay_hint.visible = battle.replay != null and _bar_k < 1.0 and _hint_k > 0.0
		_replay_hint.modulate.a = (1.0 - _bar_k) * _hint_k
		_replay_hint.queue_redraw()


# ------------------------------------------------------------------ spectator

## Replay free camera: a neutral spectator view of both sides instead of one ship's cockpit.
func spectator() -> bool:
	return battle.replay != null and battle.camera.freecam


# ------------------------------------------------------------------ ship panel

# ------------------------------------------------------------------ help / centre panels

func _draw_help_panel(c: Control, full: Vector2) -> void:
	UiStyle.draw_panel(c, Rect2(Vector2.ZERO, full))
	UiStyle.draw_title(c, Vector2(UiStyle.PADDING, 20), "Controls")
	UiStyle.draw_label(c, Vector2(UiStyle.PADDING, 19), "F1", UiStyle.TEXT_MUTED, HORIZONTAL_ALIGNMENT_RIGHT, full.x - UiStyle.PADDING * 2.0)
	var y := UiStyle.HEADER_HEIGHT + UiStyle.PADDING + 14.0
	for row: Array in HELP_ROWS:
		var keys := String(row[0])
		if keys == "@abilities":
			var names: Array = []
			for i in Ability.KEYS:
				names.append(Controls.action_text("ability_%d" % (i + 1)))
			keys = " / ".join(names)
		UiStyle.draw_label(c, Vector2(UiStyle.PADDING, y), keys)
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
	# Key prompts as an equal-width row of buttons (clickable since 2026-12-09, user).
	var prompts := _center_prompts()
	for i in prompts.size():
		var r := _prompt_rect(i, prompts.size(), full)
		var hot := i == _prompt_hover
		c.draw_rect(r, Color(0.13, 0.135, 0.13, 0.95) if hot else Color(0.105, 0.110, 0.105, 0.92), true)
		c.draw_rect(r.grow(-0.5), UiStyle.ACCENT if hot else Color(0.27, 0.28, 0.265, 0.95), false, 1.0)
		var text := "%s  |  %s" % [String(prompts[i][0]).to_upper(), String(prompts[i][1]).to_upper()]
		c.draw_string(UiStyle.caps_font(), Vector2(r.position.x, r.position.y + 20), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, UiStyle.ACCENT_TEXT if hot else UiStyle.TEXT)


## The centre panel's buttons: [key, label, action].
func _center_prompts() -> Array:
	if battle.result != "":
		return [[Controls.action_text("watch_replay"), "Watch replay", battle.watch_replay], [Controls.action_text("confirm"), "Return to setup", battle.leave]]
	return [[Controls.action_text("pause"), "Resume", battle.toggle_pause], [Controls.action_text("confirm"), "Abort battle", battle.leave]]


func _prompt_rect(i: int, n: int, full: Vector2) -> Rect2:
	var gap := 6.0
	var bw := (full.x - UiStyle.PADDING * 2.0 - gap * (n - 1)) / n
	return Rect2(UiStyle.PADDING + i * (bw + gap), full.y - UiStyle.PADDING - 30.0, bw, 30.0)


## Hover highlight and clicks on the centre panel's buttons.
func _on_center_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouse):
		return
	var prompts := _center_prompts()
	var hover := -1
	for i in prompts.size():
		if _prompt_rect(i, prompts.size(), _center_panel.full_size).has_point((ev as InputEventMouse).position):
			hover = i
	if hover != _prompt_hover:
		_prompt_hover = hover
		_center_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover >= 0 else Control.CURSOR_ARROW
		if hover >= 0:
			Sfx.play("ui_click", "Ui", Sfx.HOVER_DB, 1.0, 0.0)
	if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and hover >= 0:
		_center_panel.accept_event()
		Sfx.play("ui_click", "Ui", Sfx.CLICK_DB, 1.0, 0.0)
		_prompt_hover = -1
		(prompts[hover][2] as Callable).call()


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
	return out


func _update_warnings(delta: float) -> void:
	var now := {}
	for w: Array in _current_warnings():
		now[w[0]] = true
		if not _warn_state.has(w[0]):
			_warn_state[w[0]] = {"text": w[1], "color": w[2], "p": 0.0, "alive": true, "age": 0.0}
		var st: Dictionary = _warn_state[w[0]]
		st["text"] = w[1]
		st["alive"] = true
	for key: String in _warn_state.keys():
		var st: Dictionary = _warn_state[key]
		st["age"] = float(st.get("age", 0.0)) + delta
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

	for pr in battle.missiles:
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
	if battle.tech != null:
		# Replay view modes (V): off = no overlays at all, schematic = its labels only.
		if battle.tech.mode == TechView.Mode.OFF:
			return
		_draw_tech_labels(c)
		if battle.tech.mode == TechView.Mode.SCHEMATIC:
			return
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
	var lo := Vector2(UiStyle.GAP + HALF_W + RING_GAP + RING_R, UiStyle.GAP + TOP_H + RING_R)
	var hi := Vector2(vs.x - UiStyle.GAP - HALF_W - RING_GAP - RING_R, vs.y - UiStyle.GAP - BOTTOM_H - RING_R)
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
	for pr in battle.missiles:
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
	# (The two side cards were removed 2026-12-08, user.)


## Any key press or mouse click brings the plain-mode hint back for HINT_SHOW s.
func _input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed() and not event.is_echo():
		_hint_left = HINT_SHOW


## Plain replay mode: a small line at the bottom edge in place of the bar.
func _draw_replay_hint(c: Control) -> void:
	var key := Controls.action_text("replay_tech")
	UiStyle.draw_label(c, Vector2(0, c.size.y - 10.0), "%s  show replay controls" % key, UiStyle.TEXT_FAINT, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 10)


## Replay status (docs/replay.md): a panel at the bottom centre with time, speed, pause, the
## followed ship, and the replay keys.
func _draw_replay_bar(c: Control) -> void:
	var rp := battle.replay
	if rp == null:
		return
	var hint := "Space pause  |  hold ← → rewind / fast-forward  |  Tab ship  |  C camera  |  F free cam  |  V mode  |  Bksp restart  |  Esc exit"
	if battle.camera.freecam:
		# Free camera's own wheel controls (2026-12-09, user: show the Alt + wheel zoom somewhere).
		hint = "Space pause  |  hold ← → rewind / fast-forward  |  F exit free cam  |  Wheel speed  |  Alt + wheel zoom  |  V mode  |  Bksp restart  |  Esc exit"
	# Wide enough for the controls hint (it ran past the box's right edge, user 2026-12-09).
	var w := maxf(780.0, ceilf(UiStyle.label_font().get_string_size(hint.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x) + 32.0)
	# Bottom centre: the top is where warnings appear.
	var r := Rect2(roundf((c.size.x - w) * 0.5), c.size.y - 52.0 - UiStyle.GAP * 2.0, w, 52.0)
	c.draw_rect(r, UiStyle.BACKGROUND, true)
	UiStyle.draw_frame(c, r)
	var cur := int(battle.elapsed)
	var tot := int(rp.duration())
	# Speed and Follow readouts removed 2026-12-08 (user); only a PAUSED tag remains.
	UiStyle.draw_title(c, r.position + Vector2(12, 20), "REPLAY", UiStyle.ACCENT_TEXT)
	UiStyle.draw_readouts_left(c, r.position.x + 92, r.position.y + 20, [["Time", "%d:%02d / %d:%02d" % [cur / 60, cur % 60, tot / 60, tot % 60]]])
	# Progress bar.
	var frac := clampf(battle.elapsed / maxf(rp.duration(), 0.01), 0.0, 1.0)
	c.draw_rect(Rect2(r.position + Vector2(12, 28), Vector2(w - 24, 2)), UiStyle.BAR_TRACK, true)
	c.draw_rect(Rect2(r.position + Vector2(12, 28), Vector2((w - 24) * frac, 2)), UiStyle.ACCENT, true)
	var tag: String = "PAUSED" if battle.replay_paused else (TechView.MODE_NAMES[battle.tech.mode] if battle.tech != null else "")
	if battle.rewind_speed > 0.0:
		tag = "<< %.0fx" % battle.rewind_speed
	elif battle.replay_speed > 1.01 and not battle.replay_paused:
		tag = ">> %.0fx" % battle.replay_speed
	if tag != "":
		UiStyle.draw_label(c, r.position + Vector2(12, 20), tag, UiStyle.ACCENT_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w - 24)
	UiStyle.draw_label(c, r.position + Vector2(12, 45), hint, UiStyle.TEXT_MUTED)


## Technical replay mode (TechView): Tacview-style boxed labels on each ship (name, speed in the
## fight's frame, Integrity). (The range / aspect box on the range line was removed 2026-12-08.)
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


## Minimal mirrored halves (2026-12-07): your ship left of the ring, the target right, each
## the mirror of the other, and text only for what needs a decision. The ring arcs carry the
## constant values (Integrity, per side); each half shows a name, Integrity as
## one number, an event list that appears only when something happens, and a row of
## ability chips. The centre shows range and closing, warnings above, tags only while on.
const HALF_IN := RING_R + RING_GAP          # inner edge of a half's columns (134)
const HALF_W := 300.0
const CHIP_W := 68.0
const CHIP_H := 22.0
## Distance from the ring-side edge to the chip column (clears the name and Integrity number).
const CHIP_GAP := 96.0
## Seconds a new warning's accent flash takes to fade.
const WARN_FLASH_TIME := 0.7
## Seconds the key hint shows at the start of a battle.
const HINT_TIME := 8.0


func _draw_ring(c: Control) -> void:
	var p := battle.view()
	if not p.alive:
		return
	var ctr := _ring_pos.round()
	var t := p.target
	var has_t := t != null and t.alive
	_ship_arcs(c, ctr, p, -1.0)
	if has_t:
		_ship_arcs(c, ctr, t, 1.0)
	_draw_shared(c, ctr, p, t if has_t else null)
	_draw_half(c, ctr, p, -1.0)
	if has_t:
		_draw_half(c, ctr, t, 1.0)


func _ship_arcs(c: Control, ctr: Vector2, s: Ship, side: float) -> void:
	# Integrity per side (the inner heat arc went with heat, 2026-12-08).
	var int_r := s.integrity / s.hull.max_integrity
	if side < 0.0:
		_gauge(c, ctr, RING_R, PI * 0.75, PI * 0.5, int_r, UiStyle.health_color(int_r))
	else:
		_gauge(c, ctr, RING_R, PI * 0.25, -PI * 0.5, int_r, UiStyle.health_color(int_r))


## Centre column: range and closing above the ring with warnings over them; below it, only the
## tags that are on, and the key hint for the first seconds of a battle.
func _draw_shared(c: Control, ctr: Vector2, p: Ship, t: Ship) -> void:
	var y := ctr.y - RING_R - 14.0
	if t:
		var d := p.global_position.distance_to(t.global_position)
		var closing := (p.velocity - t.velocity).dot((t.global_position - p.global_position).normalized())
		_centred_row(c, ctr.x, y, [["%.2f km" % (d / 1000.0), UiStyle.TEXT_STRONG, false, 13], ["%+.0f m/s" % closing, UiStyle.TEXT_MUTED, false, 11]], 12.0)
	else:
		_stext(c, Vector2(ctr.x - 150, y), "No target", UiStyle.TEXT_FAINT, 10, true, HORIZONTAL_ALIGNMENT_CENTER, 300)
	y -= 20.0
	var keys := _warn_state.keys()
	for i in range(keys.size() - 1, -1, -1):
		var st: Dictionary = _warn_state[keys[i]]
		var col: Color = st["color"]
		# A new warning flashes the accent colour once (a bright backing band and accent text,
		# fading over WARN_FLASH_TIME), then settles to its own colour.
		var flash := clampf(1.0 - float(st.get("age", 0.0)) / WARN_FLASH_TIME, 0.0, 1.0) if st["alive"] else 0.0
		flash = flash * flash
		if flash > 0.0:
			var tw := UiStyle.label_font().get_string_size(String(st["text"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			c.draw_rect(Rect2(ctr.x - tw * 0.5 - 8.0, y - 11.0, tw + 16.0, 15.0), Color(UiStyle.ACCENT, 0.35 * flash), true)
		col = col.lerp(UiStyle.ACCENT_TEXT.lerp(Color.WHITE, 0.3), flash)
		col.a *= UiStyle.ease_out(float(st["p"]))
		_stext(c, Vector2(ctr.x - 200, y), String(st["text"]), col, 10, true, HORIZONTAL_ALIGNMENT_CENTER, 400)
		y -= 14.0
	var pc := battle.player_controller
	var tags: Array = []
	if p.tracking:
		tags.append("TRACK LOCK" if pc != null and pc.track_locked() else "TRACK")
	if pc != null and pc.matching:
		tags.append("MATCH LOCK" if pc.match_locked() else "MATCH")
	if pc != null and pc.attitude_hold != "":
		tags.append(_hold_tag())
	var ty := ctr.y + RING_R + 10.0
	if not tags.is_empty():
		var tw := 0.0
		for tag: String in tags:
			tw += UiStyle.label_font().get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0 + 4.0
		var tx := ctr.x - (tw - 4.0) * 0.5
		for tag: String in tags:
			tx += UiStyle.draw_tag(c, Vector2(tx, ty), tag, true) + 4.0
	if battle.elapsed < HINT_TIME:
		var hint_col := Color(UiStyle.TEXT_FAINT, clampf(HINT_TIME - battle.elapsed, 0.0, 1.0))
		_stext(c, Vector2(ctr.x - 150, ty + 38.0), "F1 Controls    Esc Pause", hint_col, 9, true, HORIZONTAL_ALIGNMENT_CENTER, 300)


## One half (side -1 = you, aligned against the ring's left; +1 = the target, mirrored).
func _draw_half(c: Control, ctr: Vector2, s: Ship, side: float) -> void:
	var mine := side < 0.0
	var edge := ctr.x + side * HALF_IN
	var align := HORIZONTAL_ALIGNMENT_RIGHT if mine else HORIZONTAL_ALIGNMENT_LEFT
	var x0 := edge - HALF_W if mine else edge
	var name_col := UiStyle.FRIENDLY.lerp(UiStyle.TEXT, 0.3) if mine else UiStyle.ACCENT_TEXT
	# Name, then Integrity as one number (colour follows health). (APS pips removed with APS, 2026-12-09.)
	_stext(c, Vector2(x0, ctr.y - 34.0), s.display_name, name_col, 10, true, align, HALF_W)
	var int_r := s.integrity / s.hull.max_integrity
	var int_txt := UiStyle.fmt_int(s.integrity)
	var int_col := UiStyle.health_color(int_r).lerp(UiStyle.TEXT_STRONG, 0.35)
	# Integrity and ability chips (both halves) flash the accent colour once when they
	# change (a hit, a charge spent or back, an ability used or ready again). User, 2026-12-07.
	var f_int := _flash_change("%s|int" % s.get_instance_id(), int(ceilf(s.integrity)))
	if f_int > 0.0:
		var iw := UiStyle.body_font().get_string_size(int_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		c.draw_rect(Rect2((edge - iw - 6.0) if mine else (edge - 2.0), ctr.y - 28.0, iw + 8.0, 24.0), Color(UiStyle.ACCENT, 0.35 * f_int), true)
		int_col = int_col.lerp(UiStyle.ACCENT_TEXT.lerp(Color.WHITE, 0.3), f_int)
	_stext(c, Vector2(x0, ctr.y - 10.0), int_txt, int_col, 20, false, align, HALF_W)
	# Engine module, readable on both halves (docs/modules.md).
	if s.engine:
		_stext(c, Vector2(x0, ctr.y + 8.0), s.engine.short_name, UiStyle.TEXT_MUTED, 9, true, align, HALF_W)
	# Events: only what needs a decision (below the chip column). A new one flashes the accent
	# colour once, like the warnings.
	var y := ctr.y + 52.0
	for ev: Array in _half_events(s, mine):
		# An enemy ability going off blips heavier (2026-12-09, user); its interceptor launches
		# don't blip at all (user, same day), the line still shows.
		var heavy := not mine and String(ev[2]).begins_with("ability|")
		var snd := "blip_heavy" if heavy else "blip"
		if heavy and String(ev[2]) == "ability|interceptors":
			snd = ""
		var flash := _flash_for("%s|%s" % [s.get_instance_id(), ev[2]], snd)
		var col: Color = ev[1]
		if flash > 0.0:
			var tw := UiStyle.label_font().get_string_size(String(ev[0]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
			var bx := (x0 + HALF_W - tw - 6.0) if mine else (x0 - 6.0)
			c.draw_rect(Rect2(bx, y - 10.0, tw + 12.0, 14.0), Color(UiStyle.ACCENT, 0.35 * flash), true)
			col = col.lerp(UiStyle.ACCENT_TEXT.lerp(Color.WHITE, 0.3), flash)
		_stext(c, Vector2(x0, y), ev[0], col, 9, true, align, HALF_W)
		y += 14.0
	# Ability chips in a vertical column just outside the name / Integrity block, key 1 on top
	# (key numbers only on your side). User layout, 2026-12-07.
	var cx := (edge - CHIP_GAP - CHIP_W) if mine else (edge + CHIP_GAP)
	var cy := ctr.y - 44.0
	for i in s.abilities.size():
		_ability_chip(c, Rect2(cx, cy, CHIP_W, CHIP_H), s.abilities[i], (Controls.action_text("ability_%d" % (i + 1)) + " ") if mine else "", mine)
		cy += CHIP_H + 4.0


## Accent flash (1 -> 0 over WARN_FLASH_TIME) for an event line, by a stable key; a key not
## drawn last frame counts as new. Real time, so it also flashes in a paused or slowed replay view.
func _flash_for(key: String, sound := "blip") -> float:
	var now := Time.get_ticks_msec()
	var frame := Engine.get_process_frames()
	var st: Dictionary = _event_seen.get(key, {})
	if st.is_empty() or int(st["frame"]) < frame - 1:
		st = {"t0": now, "frame": frame}
		# A new event line or warning: a soft blip (docs/audio.md).
		if sound != "" and battle.audio and not battle.audio.muted() and battle.audio.sensors():
			Sfx.play(sound, "Ui", -12.0, 1.0, 0.0)
	st["frame"] = frame
	_event_seen[key] = st
	var f := clampf(1.0 - float(now - int(st["t0"])) / (WARN_FLASH_TIME * 1000.0), 0.0, 1.0)
	return f * f


## Accent flash (1 -> 0 over WARN_FLASH_TIME) when `value` differs from the last one seen
## under `key`. The first sighting doesn't flash (no flashes at battle start).
func _flash_change(key: String, value: Variant) -> float:
	var now := Time.get_ticks_msec()
	if not _change_seen.has(key):
		_change_seen[key] = {"v": value, "t0": -100000}
		return 0.0
	var st: Dictionary = _change_seen[key]
	if st["v"] != value:
		st["v"] = value
		st["t0"] = now
	var f := clampf(1.0 - float(now - int(st["t0"])) / (WARN_FLASH_TIME * 1000.0), 0.0, 1.0)
	return f * f


## The event lines of one half, [text, colour, key] (the key names the event, not its countdown).
## Yours: weapons charging. The target's: threats (railgun charging, ability active) in red.
## (Reloading / empty lines went with magazines, 2026-12-09.)
func _half_events(s: Ship, mine: bool) -> Array:
	var out: Array = []
	for m in s.mounts:
		var st := m.status_text()
		var nm := m.def.display_name
		if m.charging:
			out.append(["%s  %s" % [nm, st], UiStyle.ACCENT_TEXT if mine else UiStyle.HOSTILE, m.id + "|charge"])
	if not mine:
		# Any activation (2026-12-09, user): active ones while they last, instant ones (interceptors)
		# for Ability.ANNOUNCE_TIME; a new line blips, so every enemy ability use pings.
		var seen: Array = []
		for a: Ability in s.abilities:
			if (a.active() or a.announce_left > 0.0) and not seen.has(a.id):
				seen.append(a.id)
				out.append(["%s  %s" % [a.display_name(), "active" if a.active() else "launched"], UiStyle.HOSTILE, "ability|" + a.id])
	return out


## Compact ability chip: key and short name, state at the right (READY, seconds, or charges),
## a hairline progress bar. For the target, ready reads as a threat (amber), a cooldown as an
## opening (green).
func _ability_chip(c: Control, r: Rect2, a: Ability, key: String, mine: bool) -> void:
	var state := "RDY"
	var col := UiStyle.GOOD if mine else UiStyle.WARNING
	var ratio := 1.0
	if a.charges >= 0.0:
		# Charges are pips beside the chip (2026-12-07, user mock-up); the chip says RDY when
		# full, else the seconds to the next charge, and its bar fills with that charge.
		var whole := int(a.charges)
		var full := whole >= a.max_charges()
		var next := (1.0 - (a.charges - float(whole))) * float(a.def().get("recharge", 10.0))
		state = "RDY" if full else "%.0fs" % ceilf(next)
		col = (UiStyle.GOOD if whole > 0 else UiStyle.TEXT_MUTED) if mine else (UiStyle.WARNING if whole > 0 else UiStyle.GOOD)
		ratio = 1.0 if full else a.charges - float(whole)
	elif a.active():
		state = "ON"
		col = UiStyle.ACCENT_TEXT if mine else UiStyle.HOSTILE
		ratio = a.active_left / maxf(float(a.def().get("duration", 1.0)), 0.01)
	elif not a.ready():
		state = "%.0fs" % ceilf(a.cooldown_left)
		col = UiStyle.TEXT_MUTED if mine else UiStyle.GOOD
		ratio = 1.0 - a.cooldown_left / maxf(float(a.def().get("cooldown", 1.0)), 0.01)
	c.draw_rect(r, Color(0.06, 0.065, 0.06, 0.55), true)
	c.draw_rect(r.grow(-0.5), Color(UiStyle.FRAME, 0.6), false, 1.0)
	# Flash on a state change (both halves): used, ready again, a charge spent or back.
	if a != null:
		var phase := "c%d" % int(a.charges) if a.charges >= 0.0 else ("on" if a.active() else ("rdy" if a.ready() else "cd"))
		var f := _flash_change("chip|%s|%s|%s" % ["mine" if mine else "target", key, a.id], phase)
		if f > 0.0:
			c.draw_rect(r, Color(UiStyle.ACCENT, 0.4 * f), true)
			c.draw_rect(r.grow(-0.5), Color(UiStyle.ACCENT_TEXT, f), false, 1.0)
			col = col.lerp(UiStyle.ACCENT_TEXT.lerp(Color.WHITE, 0.3), f)
	_stext(c, r.position + Vector2(5, 14), key + a.abbr(), UiStyle.TEXT if a.ready() or a.active() else UiStyle.TEXT_MUTED, 8, true, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30.0)
	_stext(c, r.position + Vector2(5, 14), state, col, 10, false, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 9.0)
	c.draw_rect(Rect2(r.position.x + 1, r.end.y - 2, (r.size.x - 2) * clampf(ratio, 0.0, 1.0), 1), col, true)
	if a.charges >= 0.0:
		_charge_pips(c, r, a, mine, col)


## Charge pips on the chip's outer side (left of yours, right of the target's, mirrored): slim
## bars filled per charge held, the one refilling filled from the bottom, the rest outlined.
## They drain from the outer end toward the chip: left to right on yours, right to left on the
## target's (user, 2026-12-07).
func _charge_pips(c: Control, r: Rect2, a: Ability, mine: bool, col: Color) -> void:
	var n := a.max_charges()
	var pw := 4.0
	var gap := 3.0
	var ph := r.size.y - 8.0
	var y := r.position.y + 4.0
	for i in n:
		var k := i  # slot from the chip outward: the first charge sits next to the chip
		var off := 6.0 + k * (pw + gap)
		var x := (r.position.x - off - pw) if mine else (r.end.x + off)
		var pr := Rect2(x, y, pw, ph)
		var fill := clampf(a.charges - float(i), 0.0, 1.0)
		if fill >= 1.0:
			c.draw_rect(pr, col, true)
		else:
			c.draw_rect(pr.grow(-0.5), Color(UiStyle.TEXT_FAINT, 0.9), false, 1.0)
			if fill > 0.0:
				c.draw_rect(Rect2(x, y + ph * (1.0 - fill), pw, ph * fill), Color(col, 0.45), true)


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
	if st.begins_with("CHARGING") or st.begins_with("PD"):
		return UiStyle.HOSTILE
	return UiStyle.TEXT_MUTED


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
