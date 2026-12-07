class_name Tooltips
extends RefCounted
## Tooltip text format and the dotted underline every tooltip-bearing element gets.
## Ported from Riven Meridian's TooltipZones. Tooltips are drawn by TooltipView.
##
## Format: a short description, then one item per line:
##   "[+] "  pro  (green plus)
##   "[~] "  note (grey dash)
##   "[x] "  con  (red cross; also where a disabled reason goes)

const PRO := "[+] "
const NOTE := "[~] "
const CON := "[x] "
const UNDERLINE_OFFSET := 3.0
const UNDERLINE_ALPHA := 0.6
const UNDERLINE_DOT := 1.0


static func compose(description: String, pros: Array = [], notes: Array = [], cons: Array = []) -> String:
	var lines: PackedStringArray = []
	if not description.is_empty():
		lines.append(description)
	for line in pros:
		lines.append(PRO + String(line))
	for line in notes:
		lines.append(NOTE + String(line))
	for line in cons:
		lines.append(CON + String(line))
	return "\n".join(lines)


## ["pro"|"note"|"con"|"text", text without marker]
static func line_kind(line: String) -> Array:
	for marker: Array in [[PRO, "pro"], [NOTE, "note"], [CON, "con"]]:
		if line.begins_with(marker[0]):
			return [marker[1], line.substr((marker[0] as String).length())]
	return ["text", line]


## Gives a Label or Button a tooltip and the dotted underline that goes with it.
static func attach(control: Control, tooltip: String) -> void:
	control.tooltip_text = tooltip
	if control is Label and control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		control.mouse_filter = Control.MOUSE_FILTER_PASS
	if not control.has_meta("tooltip_underline"):
		control.set_meta("tooltip_underline", true)
		control.draw.connect(func() -> void: _underline_control(control))
	control.queue_redraw()


## Dotted underline under one drawn line of text. Returns (left, width).
static func underline(canvas: CanvasItem, font: Font, baseline: Vector2, text: String, font_size: int, color: Color, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> Vector2:
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if width > 0.0:
		tw = minf(tw, width)
	var left := baseline.x
	if width > 0.0 and alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		left = baseline.x + width - tw
	elif width > 0.0 and alignment == HORIZONTAL_ALIGNMENT_CENTER:
		left = baseline.x + (width - tw) * 0.5
	_draw_dots(canvas, Vector2(left, baseline.y + UNDERLINE_OFFSET), tw, Color(color, color.a * UNDERLINE_ALPHA))
	return Vector2(left, tw)


## Square dots one dot apart, snapped to whole screen pixels.
static func _draw_dots(canvas: CanvasItem, start: Vector2, length: float, color: Color) -> void:
	var to_screen := canvas.get_viewport().get_final_transform() * canvas.get_global_transform_with_canvas()
	var to_local := to_screen.affine_inverse()
	var scale := to_screen.get_scale().x
	var dot := maxf(1.0, roundf(UNDERLINE_DOT * scale))
	var thickness := maxf(1.0, roundf(scale))
	var s := (to_screen * start).round()
	var end_x := roundf((to_screen * (start + Vector2(length, 0.0))).x)
	var x := s.x
	while x + dot <= end_x + 0.5:
		var tl := to_local * Vector2(x, s.y)
		var br := to_local * Vector2(x + dot, s.y + thickness)
		canvas.draw_rect(Rect2(tl, br - tl), color, true)
		x += dot * 2.0


static func _underline_control(control: Control) -> void:
	var raw: Variant = control.get("text")
	if not (raw is String):
		return  # only text controls get the underline
	var text: String = raw
	if text.is_empty() or control.tooltip_text.is_empty():
		return
	var font := control.get_theme_font("font")
	var font_size := control.get_theme_font_size("font_size")
	var alignment := HORIZONTAL_ALIGNMENT_CENTER
	var vertical := VERTICAL_ALIGNMENT_CENTER
	var color := control.get_theme_color("font_color")
	var style := "normal"
	if control is Label:
		var label := control as Label
		alignment = label.horizontal_alignment
		vertical = label.vertical_alignment
		if label.uppercase:
			text = text.to_upper()
	elif control is Button:
		var button := control as Button
		alignment = button.alignment
		if button.disabled:
			color = button.get_theme_color("font_disabled_color")
			style = "disabled"
		elif button.button_pressed and button.toggle_mode:
			color = button.get_theme_color("font_pressed_color")
			style = "pressed"
		elif button.is_hovered():
			color = button.get_theme_color("font_hover_color")
			style = "hover"
	var box := control.get_theme_stylebox(style) if control is Button else null
	var content := Rect2(Vector2.ZERO, control.size)
	if box != null:
		content = Rect2(Vector2(box.get_margin(SIDE_LEFT), box.get_margin(SIDE_TOP)),
			control.size - Vector2(box.get_margin(SIDE_LEFT) + box.get_margin(SIDE_RIGHT), box.get_margin(SIDE_TOP) + box.get_margin(SIDE_BOTTOM)))
	if control is OptionButton:
		# Leave room for the chevron on the right.
		content.size.x -= 16.0
	var baseline_y := content.position.y + (content.size.y + font.get_height(font_size)) * 0.5 - font.get_descent(font_size)
	if vertical == VERTICAL_ALIGNMENT_TOP:
		baseline_y = content.position.y + font.get_ascent(font_size)
	elif vertical == VERTICAL_ALIGNMENT_BOTTOM:
		baseline_y = content.end.y - font.get_descent(font_size)
	underline(control, font, Vector2(content.position.x, baseline_y), text, font_size, color, alignment, content.size.x)
