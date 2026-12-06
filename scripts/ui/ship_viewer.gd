class_name ShipViewer
extends Control
## Battle-prep centrepiece stage: the player's hull in 3D, slowly turning, with a callout
## on every hardpoint (mount name, fitted weapon, PD). Click a callout or its marker to pick
## a weapon for that mount; drag to turn the ship, mouse wheel to zoom. Fitted weapons are
## built on the model with ShipModelBuilder.add_weapon_module, the same parts the battle
## ship uses. See docs/skirmish.md.

signal hardpoint_clicked(hid: String, screen_pos: Vector2)
signal hardpoint_hovered(hid: String)

const AUTO_SPIN := 0.15          # rad/s while idle
const DRAG_SENS := 0.007         # rad per UI pixel
const HIT_RADIUS := 14.0         # marker pick radius, UI pixels
const COLUMN_PAD := 28.0         # callout columns sit this far in from the stage edge
const ROW_GAP := 56.0            # minimum vertical spacing between callouts in a column
const TOP_RESERVED := 96.0       # title block
const BOTTOM_RESERVED := 40.0    # hint line
const GRID_STEP := 48.0

var hull: HullDef
var loadout: Dictionary = {}     # hardpoint id -> weapon id
var pd_modes: Dictionary = {}    # hardpoint id -> bool
var hovered := ""
## Display-only mode (main menu backdrop): no frame, grid, title or callouts, no input,
## and the ship framed larger.
var showcase := false

var _container: SubViewportContainer
var _viewport: SubViewport
var _cam: Camera3D
var _pivot: Node3D
var _model: Node3D
var _overlay: Control
var _px := 1.0
var _yaw := 0.7
var _pitch := -0.32
var _zoom := 1.0
var _dragging := false
var _drag_moved := 0.0
var _idle := 10.0
var _fit_radius := 20.0
var _label_rects: Dictionary = {}  # hid -> Rect2 of its callout (UI space)


func setup(p_hull: HullDef, p_loadout: Dictionary) -> void:
	hull = p_hull
	loadout = p_loadout.duplicate()


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE if showcase else Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_MOVE
	_container = SubViewportContainer.new()
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.stretch = false
	add_child(_container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_container.add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.55)
	env.ambient_light_energy = 0.55
	env.glow_enabled = true
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.7
	key.shadow_enabled = true
	key.rotation = Vector3(deg_to_rad(-45), deg_to_rad(35), 0)
	_viewport.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.6
	rim.light_color = Color(0.6, 0.7, 0.9)
	rim.rotation = Vector3(deg_to_rad(20), deg_to_rad(200), 0)
	_viewport.add_child(rim)

	_pivot = Node3D.new()
	_viewport.add_child(_pivot)
	_cam = Camera3D.new()
	_cam.fov = 26.0
	_cam.near = 0.5
	_cam.far = 4000.0
	_viewport.add_child(_cam)
	_cam.current = true

	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)
	rebuild()


## Rebuilds the model when the loadout changed (call after a weapon changes).
func set_loadout(p_loadout: Dictionary) -> void:
	if p_loadout == loadout and _model != null:
		return
	loadout = p_loadout.duplicate()
	rebuild()


func rebuild() -> void:
	if _pivot == null or hull == null:
		return
	if _model:
		_model.queue_free()
	_model = ShipModelBuilder.build(hull, 0)
	for hp: Dictionary in hull.hardpoints:
		ShipModelBuilder.add_weapon_module(_model, hp, GameDB.get_weapon(String(loadout.get(hp["id"], ""))))
	_pivot.add_child(_model)
	# Frame the real model (hull parts + modules), turning about its centre.
	var box := AABB()
	var first := true
	for c in _model.get_children():
		if c is MeshInstance3D:
			var b := (c as MeshInstance3D).transform * (c as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b)
			first = false
	_fit_radius = maxf(box.size.length() * 0.5, 1.0)
	_model.position = -box.get_center()
	queue_redraw()


func _process(delta: float) -> void:
	if hull == null:
		return
	_fit_resolution()
	_idle += delta
	if not _dragging and hovered == "" and _idle > 2.0:
		_yaw += AUTO_SPIN * delta
	_pivot.basis = Basis(Vector3.UP, _yaw)
	# Fit the model's bounding sphere into the area between the callout columns.
	var aspect := size.x / maxf(size.y, 1.0)
	var half_v := deg_to_rad(_cam.fov * 0.5)
	var half_h := atan(tan(half_v) * aspect)
	var usable := minf(half_v * 1.15, half_h * 0.88)
	if showcase:
		usable = minf(half_v * 1.05, half_h * 0.8)
	var dist := _fit_radius / sin(usable) * _zoom
	var dir := Vector3(0, sin(-_pitch), cos(_pitch)).normalized()
	_cam.position = dir * dist + Vector3(0, -_fit_radius * 0.04, 0)
	_cam.look_at(Vector3(0, -_fit_radius * 0.04, 0), Vector3.UP)
	_overlay.queue_redraw()


func _fit_resolution() -> void:
	_px = maxf(get_viewport().get_final_transform().get_scale().x, 0.25)
	var px_size := Vector2i((size * _px).round())
	if px_size.x < 2 or px_size.y < 2:
		return
	if _viewport.size != px_size:
		_viewport.size = px_size
		_container.size = Vector2(px_size)
		_container.scale = Vector2.ONE / _px


func _hp_world(hp: Dictionary) -> Vector3:
	return _pivot.basis * (_model.position + (hp.get("pos", Vector3.ZERO) as Vector3))


func _hp_screen(hp: Dictionary) -> Vector2:
	return _cam.unproject_position(_hp_world(hp)) / _px


## True when the mount faces away from the camera (drawn dimmer).
func _hp_hidden(hp: Dictionary) -> bool:
	var axis: Vector3 = _pivot.basis * (hp.get("axis", Vector3.UP) as Vector3)
	return axis.dot(_cam.position - _hp_world(hp)) < 0.0


## Callout anchors: two columns (stage edges), each mount on the side its marker is on,
## ordered by height and spread so callouts never overlap. hid -> [anchor, right_side].
func _layout() -> Dictionary:
	var cols := {false: [], true: []}
	for hp: Dictionary in hull.hardpoints:
		var p := _hp_screen(hp)
		cols[p.x >= size.x * 0.5].append([String(hp["id"]), p])
	var out := {}
	for right: bool in [false, true]:
		var items: Array = cols[right]
		items.sort_custom(func(x: Array, y: Array) -> bool: return (x[1] as Vector2).y < (y[1] as Vector2).y)
		var top := TOP_RESERVED + 30.0
		var bottom := size.y - BOTTOM_RESERVED - 10.0
		var ys: Array[float] = []
		for it: Array in items:
			ys.append(clampf((it[1] as Vector2).y, top, bottom))
		for i in range(1, ys.size()):
			ys[i] = maxf(ys[i], ys[i - 1] + ROW_GAP)
		for i in range(ys.size() - 1, -1, -1):
			var limit := bottom if i == ys.size() - 1 else ys[i + 1] - ROW_GAP
			ys[i] = minf(ys[i], limit)
		for i in items.size():
			var x := size.x - COLUMN_PAD if right else COLUMN_PAD
			out[items[i][0]] = [Vector2(x, ys[i]), right]
	return out


func _pick(at: Vector2) -> String:
	for hid: String in _label_rects:
		if (_label_rects[hid] as Rect2).grow(4).has_point(at):
			return hid
	var best := ""
	var best_d := HIT_RADIUS
	for hp: Dictionary in hull.hardpoints:
		var d := _hp_screen(hp).distance_to(at)
		if d < best_d:
			best_d = d
			best = String(hp["id"])
	return best


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_moved = 0.0
			else:
				_dragging = false
				if _drag_moved < 4.0:
					var hid := _pick(mb.position)
					if hid != "":
						hardpoint_clicked.emit(hid, get_global_transform_with_canvas() * mb.position)
			accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom * 0.9, 0.55, 1.6)
			accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom / 0.9, 0.55, 1.6)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_idle = 0.0
		if _dragging:
			_drag_moved += mm.relative.length()
			_yaw += mm.relative.x * DRAG_SENS
			_pitch = clampf(_pitch - mm.relative.y * DRAG_SENS, -1.2, 1.2)
		var h := "" if _dragging else _pick(mm.position)
		if h != hovered:
			hovered = h
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_MOVE
			hardpoint_hovered.emit(h)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hovered != "":
		hovered = ""
		hardpoint_hovered.emit("")


## External highlight (e.g. the matching hardpoint card is hovered).
func set_highlight(hid: String) -> void:
	hovered = hid


func _draw() -> void:
	if showcase:
		return
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.035, 0.038, 0.037), true)
	# Faint drafting grid, brighter toward the centre (fades by distance).
	var c := size * 0.5
	var maxd := c.length()
	var x := fmod(c.x, GRID_STEP)
	while x < size.x:
		var a := 0.05 * (1.0 - absf(x - c.x) / c.x)
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.8, 0.8, 0.74, a), 1.0)
		x += GRID_STEP
	var y := fmod(c.y, GRID_STEP)
	while y < size.y:
		var a := 0.05 * (1.0 - absf(y - c.y) / c.y)
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.8, 0.8, 0.74, a), 1.0)
		y += GRID_STEP
	# Centre crosshair ticks.
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * 6.0, c + d * 14.0, Color(0.8, 0.8, 0.74, 0.12), 1.0)
	UiStyle.draw_frame(self, r.grow(-0.5))
	if maxd <= 0.0 or hull == null:
		return
	# Title block.
	UiStyle.draw_title(self, Vector2(COLUMN_PAD, 44), hull.display_name.to_upper(), UiStyle.TEXT_STRONG, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
	UiStyle.draw_label(self, Vector2(COLUMN_PAD, 66), "%s  |  Player" % hull.class_label, UiStyle.FRIENDLY.lerp(UiStyle.TEXT, 0.4), HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	var filled := 0
	for hp: Dictionary in hull.hardpoints:
		if GameDB.get_weapon(String(loadout.get(hp["id"], ""))):
			filled += 1
	UiStyle.draw_readouts_right(self, size.x - COLUMN_PAD, 44, [["Mounts", "%d / %d" % [filled, hull.hardpoints.size()]]], UiStyle.TEXT_STRONG, 14)
	UiStyle.draw_label(self, Vector2(COLUMN_PAD, size.y - 16), "Drag to turn  |  wheel to zoom  |  click a mount to fit it", UiStyle.TEXT_FAINT, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)


func _draw_overlay() -> void:
	_label_rects.clear()
	if _model == null or showcase:
		return
	var o := _overlay
	var lay := _layout()
	for hp: Dictionary in hull.hardpoints:
		var hid := String(hp["id"])
		var w := GameDB.get_weapon(String(loadout.get(hid, "")))
		var p := _hp_screen(hp)
		var hot := hid == hovered
		var a := 1.0 if (hot or not _hp_hidden(hp)) else 0.4
		var col := UiStyle.ACCENT_TEXT if hot else (UiStyle.FRIENDLY if w else UiStyle.TEXT_MUTED)
		col.a *= a
		var anchor: Vector2 = lay[hid][0]
		var right_side: bool = lay[hid][1]
		var name := "%s  %s" % [hid.to_upper(), WeaponDef.SIZE_NAMES[WeaponDef.hp_size(hp)]]
		var wname := w.display_name if w else "Empty mount"
		var pd_on := w != null and w.pd_capable and bool(pd_modes.get(hid, false))
		var tw := maxf(UiStyle.text_width(name, 11, true) + (34.0 if pd_on else 0.0), UiStyle.text_width(wname, 16)) + 6.0
		var x0 := anchor.x - tw if right_side else anchor.x
		var inner := Vector2(x0 if right_side else x0 + tw, anchor.y)
		var elbow := Vector2(inner.x + (-18.0 if right_side else 18.0), anchor.y)
		o.draw_line(p, elbow, col, 1.0, true)
		o.draw_line(elbow, Vector2(x0 + tw, anchor.y) if right_side else Vector2(x0, anchor.y), col, 1.0, true)
		var m := Rect2(p - Vector2(5, 5), Vector2(10, 10))
		if w:
			o.draw_rect(m, col, true)
		else:
			o.draw_rect(m, col, false, 1.0)
		if hot:
			o.draw_rect(m.grow(5), col, false, 1.0)
		var cap := UiStyle.ACCENT_TEXT if hot else UiStyle.TEXT_MUTED
		cap.a *= a
		var val := UiStyle.ACCENT_TEXT if hot else (UiStyle.TEXT_STRONG if w else UiStyle.TEXT_FAINT)
		val.a *= a
		var align := HORIZONTAL_ALIGNMENT_RIGHT if right_side else HORIZONTAL_ALIGNMENT_LEFT
		UiStyle.draw_label(o, Vector2(x0, anchor.y - 24.0), name, cap, align, tw, 11)
		if pd_on:
			var tag_x := x0 + tw - UiStyle.text_width(name, 11, true) - 34.0 if right_side else x0 + UiStyle.text_width(name, 11, true) + 8.0
			UiStyle.draw_label(o, Vector2(tag_x, anchor.y - 24.0), "PD", UiStyle.ACCENT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		UiStyle.draw_text(o, Vector2(x0, anchor.y - 5.0), wname, val, 16, align, tw)
		_label_rects[hid] = Rect2(Vector2(x0, anchor.y - 40.0), Vector2(tw, 42.0))
