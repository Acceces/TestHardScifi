class_name TargetingWindow
extends Control
## Telescope panel: a picture-in-picture view of the locked target as seen from the
## player's ship, in a Field Console panel (bottom-right). The crosshair is the aim
## point every weapon's targeting computer steers toward. Hold Alt and move the mouse
## to drag it; keys 1-5 snap it to the hull's aim presets. The aim point is stored in
## the target's local space, so it sticks to that part of the hull as the target
## rotates. See docs/targeting.md.

const VIEW := Vector2(400, 240)
const W := 420.0
const INFO_H := 54.0
const H := 30.0 + 10.0 + 240.0 + INFO_H + 10.0
const VIEW_POS := Vector2(10, 40)

var battle: Battle
var aim_label := "CENTER"
var viewport: SubViewport
var cam: Camera3D
var _markers: Control
var _view_dist := 1000.0
var _has_target := false
var _container: SubViewportContainer
## Screen pixels per UI pixel. The view renders at native resolution and is drawn
## scaled back down, so the UI stretch doesn't blur it.
var _px := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -W - UiStyle.GAP
	offset_right = -UiStyle.GAP
	offset_top = -H - UiStyle.GAP
	offset_bottom = -UiStyle.GAP

	_container = SubViewportContainer.new()
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.stretch = false
	_container.position = VIEW_POS
	add_child(_container)
	viewport = SubViewport.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_2X
	_container.add_child(viewport)
	_fit_resolution()
	cam = Camera3D.new()
	cam.fov = 9.0
	cam.near = 1.0
	cam.far = 60000.0
	# Skip beams and own tracers: they pass right past this camera (see Fx.LAYER_NO_TELESCOPE).
	cam.cull_mask = 0xFFFFF & ~Fx.LAYER_NO_TELESCOPE
	viewport.add_child(cam)
	cam.current = true

	_markers = Control.new()
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_markers.size = Vector2(W, H)
	add_child(_markers)
	_markers.draw.connect(_draw_markers)


func _fit_resolution() -> void:
	_px = maxf(get_viewport().get_final_transform().get_scale().x, 0.25)
	var px_size := Vector2i((VIEW * _px).round())
	if viewport.size != px_size:
		viewport.size = px_size
		_container.size = Vector2(px_size)
		_container.scale = Vector2.ONE / _px


## Viewport pixel position -> UI position inside this panel.
func _to_ui(world: Vector3) -> Vector2:
	return (cam.unproject_position(world) / _px + VIEW_POS).round()


var _view_ship: Ship


func update_view() -> void:
	_fit_resolution()
	var p := battle.player
	var t := p.target
	_has_target = t != null and t.alive and p.alive
	if t != null:
		_view_ship = t
	# Keep following the last viewed ship after it dies: its wreck coasts on, and a frozen
	# camera would have the chunks fly straight through it.
	var v := _view_ship
	if v != null and is_instance_valid(v) and p.alive:
		var to := v.global_position - p.global_position
		var dist := to.length()
		var dir := to / maxf(dist, 0.01)
		var size_m := v.hull.half_extents.length()
		# Pull back on a wreck as its chunks spread.
		if not v.alive:
			size_m *= 1.0 + clampf((battle.elapsed - v.death_time) * 0.6, 0.0, 3.0)
		# Same line of sight as from the player's ship, just magnified (camera slid along it).
		_view_dist = minf(size_m * 1.6 / tan(deg_to_rad(cam.fov * 0.5)), dist)
		cam.global_position = v.global_position - dir * _view_dist
		cam.global_basis = FireControl.look_basis(dir, p.global_basis.y)
	queue_redraw()
	_markers.queue_redraw()


func move_marker(rel: Vector2) -> void:
	var p := battle.player
	var t := p.target
	if t == null or not t.alive:
		return
	var wpp := 2.0 * _view_dist * tan(deg_to_rad(cam.fov * 0.5)) / VIEW.y
	var world := t.global_transform * p.aim_local
	world += cam.global_basis.x * rel.x * wpp - cam.global_basis.y * rel.y * wpp
	var local := t.global_transform.affine_inverse() * world
	var lim := t.hull.half_extents * 1.25
	p.aim_local = local.clamp(-lim, lim)
	aim_label = "MANUAL"


func set_preset(i: int) -> void:
	var p := battle.player
	var t := p.target
	if t == null or i >= t.hull.aim_points.size():
		return
	var ap: Dictionary = t.hull.aim_points[i]
	p.aim_local = ap.get("pos", Vector3.ZERO)
	aim_label = String(ap.get("name", "PRESET %d" % (i + 1)))


func _draw() -> void:
	UiStyle.draw_panel(self, Rect2(0, 0, W, H))
	UiStyle.draw_title(self, Vector2(UiStyle.PADDING, 20), "Telescope")
	# Backing for the view, in case the target is lost.
	draw_rect(Rect2(VIEW_POS, VIEW), Color(0, 0, 0, 0.6), true)
	var right := W - UiStyle.PADDING * 2.0
	if not _has_target:
		UiStyle.draw_label(self, Vector2(UiStyle.PADDING, 19), "No lock", UiStyle.TEXT_FAINT, HORIZONTAL_ALIGNMENT_RIGHT, right)
		return
	var p := battle.player
	var t := p.target
	UiStyle.draw_label(self, Vector2(UiStyle.PADDING, 19), t.display_name, UiStyle.ACCENT_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, right)
	# Target status: two caption/value/bar columns.
	var y := VIEW_POS.y + VIEW.y + 8.0
	var col_w := (right - 14.0) * 0.5
	var cols: Array = [
		["APS", "%s / %s" % [UiStyle.fmt_int(t.aps), UiStyle.fmt_int(t.hull.max_aps)], t.aps / t.hull.max_aps, UiStyle.COVER],
		["Integrity", "%s / %s" % [UiStyle.fmt_int(t.integrity), UiStyle.fmt_int(t.hull.max_integrity)], t.integrity / t.hull.max_integrity, UiStyle.health_color(t.integrity / t.hull.max_integrity)],
	]
	for i in cols.size():
		var x := UiStyle.PADDING + i * (col_w + 14.0)
		UiStyle.draw_label(self, Vector2(x, y + 11), cols[i][0])
		UiStyle.draw_text(self, Vector2(x, y + 12), cols[i][1], UiStyle.TEXT_STRONG, 12, HORIZONTAL_ALIGNMENT_RIGHT, col_w)
		UiStyle.draw_bar(self, Rect2(x, y + 17, col_w, 3), cols[i][2], cols[i][3])
	y += 28.0
	UiStyle.draw_readouts_left(self, UiStyle.PADDING, y + 12, [["Aim", aim_label.capitalize()], ["Range", "%.2f km" % (p.global_position.distance_to(t.global_position) / 1000.0)]])
	UiStyle.draw_readouts_right(self, W - UiStyle.PADDING, y + 12, [["Alt", "Drag"], ["1-5", "Presets"]], UiStyle.TEXT_MUTED)


func _draw_markers() -> void:
	var o := _markers
	# Frame the view with a hairline so it reads as an inset.
	o.draw_rect(Rect2(VIEW_POS + Vector2(0.5, 0.5), VIEW - Vector2.ONE), UiStyle.FRAME, false, 1.0)
	if not _has_target:
		UiStyle.draw_label(o, VIEW_POS + Vector2(0, VIEW.y * 0.5), "No target lock", UiStyle.TEXT_FAINT, HORIZONTAL_ALIGNMENT_CENTER, VIEW.x)
		return
	var p := battle.player
	var t := p.target
	for i in t.hull.aim_points.size():
		var ap: Dictionary = t.hull.aim_points[i]
		var w := t.global_transform * (ap.get("pos", Vector3.ZERO) as Vector3)
		if cam.is_position_behind(w):
			continue
		var sp := _to_ui(w)
		o.draw_rect(Rect2(sp - Vector2(1, 1), Vector2(2, 2)), UiStyle.TEXT_MUTED, true)
		UiStyle.draw_label(o, sp + Vector2(4, -3), str(i + 1), UiStyle.TEXT_MUTED, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
	var world := t.global_transform * p.aim_local
	if cam.is_position_behind(world):
		return
	var c := _to_ui(world)
	var active := Input.is_action_pressed("marker_mode")
	var cc := UiStyle.ACCENT if active else UiStyle.TEXT_STRONG
	o.draw_arc(c, 8.0, 0.0, TAU, 24, cc, 1.0, true)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		o.draw_line(c + d * 4.0, c + d * 14.0, cc, 1.0)
