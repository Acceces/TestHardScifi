class_name TargetingWindow
extends Control
## Picture-in-picture telescope view of the locked target, as seen from the player's ship.
## The crosshair is the aim point every weapon's targeting computer steers toward.
## Hold Alt and move the mouse to drag it; keys 1-5 snap it to the hull's aim presets.
## The aim point is stored in the target's local space, so it sticks to that part of the
## hull as the target rotates. See docs/targeting.md.

const W := 400
const H := 260
const HEADER := 22
const MARGIN := 20

var battle: Battle
var aim_label := "CENTER"
var viewport: SubViewport
var cam: Camera3D
var _markers: Control
var _view_dist := 1000.0
var _has_target := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -W - MARGIN
	offset_right = -MARGIN
	offset_top = -H - HEADER - MARGIN
	offset_bottom = -MARGIN

	var container := SubViewportContainer.new()
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.stretch = true
	container.position = Vector2(0, HEADER)
	container.size = Vector2(W, H)
	add_child(container)
	viewport = SubViewport.new()
	viewport.size = Vector2i(W, H)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_2X
	container.add_child(viewport)
	cam = Camera3D.new()
	cam.fov = 9.0
	cam.near = 1.0
	cam.far = 60000.0
	viewport.add_child(cam)
	cam.current = true

	_markers = Control.new()
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_markers.position = Vector2.ZERO
	_markers.size = Vector2(W, H + HEADER)
	add_child(_markers)
	_markers.draw.connect(_draw_markers)


func update_view() -> void:
	var p := battle.player
	var t := p.target
	_has_target = t != null and t.alive and p.alive
	if _has_target:
		var to := t.global_position - p.global_position
		var dist := to.length()
		var dir := to / maxf(dist, 0.01)
		var size := t.hull.half_extents.length()
		# Same line of sight as the player's ship, just magnified (camera slid along it).
		_view_dist = minf(size * 1.6 / tan(deg_to_rad(cam.fov * 0.5)), dist)
		cam.global_position = t.global_position - dir * _view_dist
		cam.global_basis = FireControl.look_basis(dir, p.global_basis.y)
	queue_redraw()
	_markers.queue_redraw()


func move_marker(rel: Vector2) -> void:
	var p := battle.player
	var t := p.target
	if t == null or not t.alive:
		return
	var wpp := 2.0 * _view_dist * tan(deg_to_rad(cam.fov * 0.5)) / float(H)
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
	draw_rect(Rect2(Vector2.ZERO, Vector2(W, H + HEADER)), Color(0.0, 0.03, 0.05, 0.9))
	var font := ThemeDB.fallback_font
	var header := "TELESCOPE — NO TARGET"
	if _has_target:
		var p := battle.player
		var t := p.target
		header = "%s   %.2f km   AIM: %s" % [t.display_name, p.global_position.distance_to(t.global_position) / 1000.0, aim_label]
	draw_string(font, Vector2(8, 16), header, HORIZONTAL_ALIGNMENT_LEFT, W - 16, 13, BattleHUD.C_TEXT)


func _draw_markers() -> void:
	var o := _markers
	var col := BattleHUD.C_FRIEND
	o.draw_rect(Rect2(Vector2.ZERO, Vector2(W, H + HEADER)), BattleHUD.C_DIM, false, 1.0)
	o.draw_line(Vector2(0, HEADER), Vector2(W, HEADER), BattleHUD.C_DIM, 1.0)
	if not _has_target:
		return
	var p := battle.player
	var t := p.target
	var font := ThemeDB.fallback_font
	# preset dots
	for i in t.hull.aim_points.size():
		var ap: Dictionary = t.hull.aim_points[i]
		var w := t.global_transform * (ap.get("pos", Vector3.ZERO) as Vector3)
		if cam.is_position_behind(w):
			continue
		var sp := cam.unproject_position(w) + Vector2(0, HEADER)
		o.draw_circle(sp, 2.0, BattleHUD.C_DIM)
		o.draw_string(font, sp + Vector2(4, -3), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, BattleHUD.C_DIM)
	# aim crosshair
	var world := t.global_transform * p.aim_local
	if cam.is_position_behind(world):
		return
	var c := cam.unproject_position(world) + Vector2(0, HEADER)
	var active := Input.is_action_pressed("marker_mode")
	var cc := BattleHUD.C_WARN if active else col
	o.draw_arc(c, 9.0, 0.0, TAU, 24, cc, 1.5)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		o.draw_line(c + d * 5.0, c + d * 16.0, cc, 1.5)
	var hint := "ALT+MOUSE: drag aim   1-5: presets"
	o.draw_string(font, Vector2(8, H + HEADER - 8), hint, HORIZONTAL_ALIGNMENT_LEFT, W - 16, 11, BattleHUD.C_DIM)
