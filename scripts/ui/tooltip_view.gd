class_name TooltipView
extends CanvasLayer
## Draws every tooltip in place of Godot's own (switched off in project.godot via
## gui/timers/tooltip_delay_sec), so tooltips can be structured: description, then
## pros (+), notes (-) and cons (x). Controls still give their text the normal way
## (tooltip_text / _get_tooltip); this reads it from the control under the pointer.
## Ported from Riven Meridian, without nested links (no linkable game terms yet).

const SHOW_DELAY := 0.5
const MAX_WIDTH := 340.0
const POINTER_OFFSET := Vector2(14.0, 18.0)
const ICON_SIZE := 9.0
const ICON_GAP := 7.0
const SECTION_GAP := 4.0

var _theme: Theme
var _panel: PanelContainer
var _text := ""
var _pending := ""
var _waited := 0.0
var _dismissed := ""
var _anchor: Control
var _anchor_local := Vector2.ZERO
var _anchor_screen := Vector2.ZERO


func setup(interface_theme: Theme) -> void:
	name = "TooltipView"
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_theme = interface_theme


func _process(delta: float) -> void:
	_follow_anchor()
	var text := ""
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		text = _text_under_pointer()
	if text != _dismissed:
		_dismissed = ""
	if text.is_empty() or text == _dismissed:
		_pending = ""
		_waited = 0.0
		_close()
		return
	if text != _pending:
		_pending = text
		_waited = 0.0
	_waited += delta
	if (_panel != null or _waited >= SHOW_DELAY) and text != _text:
		_open(text)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and _panel != null:
		_dismissed = _text
		_close()


func _text_under_pointer() -> String:
	var control := get_viewport().gui_get_hovered_control()
	while control != null:
		var t := control.get_tooltip(control.get_local_mouse_position())
		if not t.is_empty():
			_anchor = control
			return t
		if control.mouse_filter == Control.MOUSE_FILTER_STOP or control.top_level:
			break
		control = control.get_parent_control()
	return ""


func _follow_anchor() -> void:
	if _panel == null or _anchor == null or not is_instance_valid(_anchor):
		return
	var now := _anchor.get_global_transform_with_canvas() * _anchor_local
	var moved := now - _anchor_screen
	if moved.length_squared() > 0.0001:
		_anchor_screen = now
		_panel.position = (_panel.position + moved).round()


func _close() -> void:
	if _panel == null:
		return
	var p := _panel
	_panel = null
	_text = ""
	var tw := p.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(p, "modulate:a", 0.0, UiStyle.TOOLTIP_FADE * p.modulate.a)
	tw.tween_callback(p.queue_free)


func _open(text: String) -> void:
	var fade_in := _panel == null
	if _panel != null:
		_panel.queue_free()
	_text = text
	_panel = PanelContainer.new()
	_panel.theme = _theme
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", _theme.get_stylebox("panel", "TooltipPanel"))
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 3)
	_panel.add_child(rows)
	add_child(_panel)
	var plain: PackedStringArray = []
	var had_description := false
	for line in text.split("\n"):
		var kind: Array = Tooltips.line_kind(line)
		if kind[0] == "text":
			plain.append(kind[1])
			continue
		if not plain.is_empty():
			rows.add_child(_label("\n".join(plain), UiStyle.TEXT, MAX_WIDTH))
			had_description = true
			plain = []
		if had_description:
			var spacer := Control.new()
			spacer.custom_minimum_size = Vector2(0.0, SECTION_GAP)
			rows.add_child(spacer)
			had_description = false
		rows.add_child(_item(kind[0], kind[1]))
	if not plain.is_empty():
		rows.add_child(_label("\n".join(plain), UiStyle.TEXT, MAX_WIDTH))
	_panel.reset_size()
	var pointer := get_viewport().get_mouse_position()
	_place(pointer + POINTER_OFFSET, pointer)
	if _anchor:
		_anchor_local = _anchor.get_local_mouse_position()
		_anchor_screen = _anchor.get_global_transform_with_canvas() * _anchor_local
	if fade_in:
		_panel.modulate.a = 0.0
		var tw := _panel.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(_panel, "modulate:a", 1.0, UiStyle.TOOLTIP_FADE)


func _label(text: String, colour: Color, width: float) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", colour)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var w := UiStyle.body_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	l.custom_minimum_size = Vector2(minf(ceilf(w) + 2.0, width), 0.0)
	return l


func _item(kind: String, text: String) -> HBoxContainer:
	var colour: Color = {"pro": UiStyle.GOOD, "note": UiStyle.TEXT_MUTED, "con": UiStyle.HOSTILE}[kind]
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", int(ICON_GAP))
	var icon := TooltipIcon.new()
	icon.kind = kind
	icon.colour = colour
	icon.custom_minimum_size = Vector2(ICON_SIZE, UiStyle.body_font().get_height(12))
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	row.add_child(_label(text, UiStyle.TEXT if kind == "note" else colour.lerp(UiStyle.TEXT, 0.35), MAX_WIDTH - ICON_SIZE - ICON_GAP))
	return row


func _place(at: Vector2, pointer: Vector2) -> void:
	var vs := get_viewport().get_visible_rect().size
	var ts := _panel.get_combined_minimum_size()
	_panel.size = ts
	if at.x + ts.x > vs.x:
		at.x = maxf(vs.x - ts.x, pointer.x - POINTER_OFFSET.x - ts.x)
	if at.y + ts.y > vs.y:
		at.y = pointer.y - POINTER_OFFSET.y * 0.5 - ts.y
	_panel.position = Vector2(maxf(at.x, 0.0), maxf(at.y, 0.0)).round()


## The mark before a pro (plus), note (dash) or con (cross).
class TooltipIcon:
	extends Control
	var kind := "note"
	var colour := Color.WHITE

	func _draw() -> void:
		var half := TooltipView.ICON_SIZE * 0.5
		var c := Vector2(half, size.y * 0.5 + 1.0)
		match kind:
			"pro":
				draw_line(c - Vector2(half, 0), c + Vector2(half, 0), colour, 1.5)
				draw_line(c - Vector2(0, half), c + Vector2(0, half), colour, 1.5)
			"note":
				draw_line(c - Vector2(half, 0), c + Vector2(half, 0), colour, 1.5)
			"con":
				var k := Vector2(half, half) * 0.85
				draw_line(c - k, c + k, colour, 1.5, true)
				draw_line(c + Vector2(-k.x, k.y), c + Vector2(k.x, -k.y), colour, 1.5, true)
