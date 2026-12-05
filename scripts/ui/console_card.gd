class_name ConsoleCard
extends MarginContainer
## A list row / card: CARD fill, 1 px frame, a 3 px coloured stripe on the left edge
## (ownership/type, never a coloured outline), lighter while hovered.

var stripe := UiStyle.FRIENDLY
var _hovered := false


func _init(p_stripe := UiStyle.FRIENDLY) -> void:
	stripe = p_stripe
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(0, UiStyle.ROW_HEIGHT)
	add_theme_constant_override("margin_left", 11)
	add_theme_constant_override("margin_right", 6)
	add_theme_constant_override("margin_top", 4)
	add_theme_constant_override("margin_bottom", 4)


func _process(_delta: float) -> void:
	var h := is_visible_in_tree() and get_global_rect().has_point(get_global_mouse_position())
	if h != _hovered:
		_hovered = h
		queue_redraw()


func _draw() -> void:
	UiStyle.draw_card(self, Rect2(Vector2.ZERO, size), stripe, _hovered)
