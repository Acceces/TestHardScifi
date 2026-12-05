class_name ConsoleSection
extends Control
## A section heading inside a panel: caps label on the left, caps count on the right,
## a hairline rule underneath. No boxes around sections.

var label := ""
var count := ""
var count_color := UiStyle.TEXT_MUTED


func _init(p_label := "", p_count := "") -> void:
	label = p_label
	count = p_count
	custom_minimum_size = Vector2(0, 24)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_count(text: String, color := UiStyle.TEXT_MUTED) -> void:
	count = text
	count_color = color
	queue_redraw()


func _draw() -> void:
	UiStyle.draw_label(self, Vector2(0, 15), label)
	if count != "":
		UiStyle.draw_label(self, Vector2(0, 15), count, count_color, HORIZONTAL_ALIGNMENT_RIGHT, size.x)
	UiStyle.draw_rule(self, Vector2(0, size.y - 3.0), size.x)
