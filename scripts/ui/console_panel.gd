class_name ConsolePanel
extends Container
## A Field Console panel as a container: PANEL body, 30 px header band with a caps
## title on the left and an optional tag on the right, 1 px frame with corner ticks.
## Children are laid out in the body below the header, with 10 px padding.

var title := ""
var title_color := UiStyle.TEXT_STRONG
var tag := ""
var tag_color := UiStyle.TEXT_MUTED
## Paint an opaque backing first, for panels floating over busy content.
var opaque := false


func _init(p_title := "", p_tag := "", p_tag_color := UiStyle.TEXT_MUTED) -> void:
	title = p_title
	tag = p_tag
	tag_color = p_tag_color
	mouse_filter = Control.MOUSE_FILTER_PASS


func _get_minimum_size() -> Vector2:
	var m := Vector2.ZERO
	for c in get_children():
		if c is Control and (c as Control).visible:
			m = m.max((c as Control).get_combined_minimum_size())
	return m + Vector2(UiStyle.PADDING * 2.0, UiStyle.HEADER_HEIGHT + UiStyle.PADDING * 2.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		var r := Rect2(UiStyle.PADDING, UiStyle.HEADER_HEIGHT + UiStyle.PADDING,
			size.x - UiStyle.PADDING * 2.0, size.y - UiStyle.HEADER_HEIGHT - UiStyle.PADDING * 2.0)
		for c in get_children():
			if c is Control:
				fit_child_in_rect(c, r)


func _draw() -> void:
	if opaque:
		draw_rect(Rect2(Vector2.ZERO, size), UiStyle.BACKGROUND, true)
	UiStyle.draw_panel(self, Rect2(Vector2.ZERO, size))
	UiStyle.draw_title(self, Vector2(UiStyle.PADDING, 20.0), title, title_color)
	if tag != "":
		UiStyle.draw_label(self, Vector2(UiStyle.PADDING, 19.0), tag, tag_color, HORIZONTAL_ALIGNMENT_RIGHT, size.x - UiStyle.PADDING * 2.0)
