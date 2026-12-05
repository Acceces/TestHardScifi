class_name HudPanel
extends Control
## An immediate-mode drawn panel that opens with a sharp wipe: it clips to a growing
## height over DRAWER_TIME (quadratic ease-out) with a bright line on its moving edge,
## and closes the same way in reverse. `draw_fn(canvas: Control, full_size: Vector2)`
## draws the full panel; the clip does the reveal.

var full_size := Vector2(100, 100)
var open := false
## Bottom-anchored panels grow upward (moving edge on top).
var grow_up := false
## Where the panel's anchor edge sits: its top-left, or bottom-left when grow_up.
var anchor_point := Vector2.ZERO
var draw_fn: Callable
var _t := 0.0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func reveal() -> float:
	return UiStyle.ease_out(_t)


func _process(delta: float) -> void:
	_t = move_toward(_t, 1.0 if open else 0.0, delta / UiStyle.DRAWER_TIME)
	visible = _t > 0.0
	var h := roundf(full_size.y * reveal())
	size = Vector2(full_size.x, h)
	position = Vector2(anchor_point.x, anchor_point.y - h if grow_up else anchor_point.y)
	queue_redraw()


func _draw() -> void:
	if grow_up:
		draw_set_transform(Vector2(0, size.y - full_size.y))
	if draw_fn.is_valid():
		draw_fn.call(self, full_size)
	draw_set_transform(Vector2.ZERO)
	if _t > 0.0 and _t < 1.0:
		UiStyle.draw_edge_line(self, 1.0 if grow_up else size.y, size.x)
