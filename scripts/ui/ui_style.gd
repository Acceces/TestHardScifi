class_name UiStyle
extends RefCounted
## The interface look: the "Field Console" style ported from Riven Meridian.
## A serious, low-contrast military field console: square corners, dark warm greys,
## soft off-white text, colour only where things must be told apart, and ONE bright
## accent (orange-red) for what is active or chosen. Full spec: docs/ui_style.md.

# Surfaces -----------------------------------------------------------------------
const PANEL := Color(0.058, 0.062, 0.060, 0.93)
const RIBBON := Color(0.040, 0.043, 0.041, 0.97)
const HEADER := Color(0.088, 0.093, 0.089, 0.97)
const CARD := Color(0.095, 0.100, 0.096, 0.90)
const CARD_HOVER := Color(0.125, 0.130, 0.124, 0.92)
const FRAME := Color(0.255, 0.265, 0.250, 0.95)
const TICK := Color(0.47, 0.48, 0.45, 0.95)
const RULE := Color(0.80, 0.80, 0.74, 0.08)
const TRACK := Color(0.80, 0.80, 0.74, 0.07)
const THUMB := Color(0.38, 0.39, 0.37, 0.85)
const BACKGROUND := Color(0.050, 0.053, 0.051)
const BAR_TRACK := Color(0.0, 0.0, 0.0, 0.35)

# Text ---------------------------------------------------------------------------
const TEXT_STRONG := Color("#d8d5ca")
const TEXT := Color("#b9b7ad")
const TEXT_MUTED := Color("#80847d")
const TEXT_FAINT := Color("#5a5e58")

# Meaning ------------------------------------------------------------------------
const ACCENT := Color("#ff4500")
const ACCENT_TEXT := Color("#ff6a33")
const GOOD := Color("#87a07d")
const WARNING := Color("#b98d55")
const HOSTILE := Color("#a8625b")
const FRIENDLY := Color("#6d8aa3")
const STAT := Color("#d9b971")
## Special-purpose azure used over bars. Here: the APS bar (it sits "over" Integrity).
const COVER := Color("#6aa2ea")

# Metrics / motion ---------------------------------------------------------------
const TICK_LENGTH := 5.0
const HEADER_HEIGHT := 30.0
const PADDING := 10.0
const ROW_HEIGHT := 26.0
const GAP := 8.0
const SWEEP_TIME := 0.05
const DRAWER_TIME := 0.15
const TOOLTIP_FADE := 0.15
const TAB_TIME := 0.22
const NOTIFY_TIME := 0.25
const VIEW_SWITCH_TIME := 0.3
const EDGE_LINE := Color(1.0, 1.0, 1.0, 0.95)

static var _theme: Theme
static var _caps: FontVariation
static var _caps_wide: FontVariation
static var _dropdown_marks: Dictionary = {}


# ------------------------------------------------------------------ fonts

static func body_font() -> Font:
	return ThemeDB.fallback_font


## Letter-spaced (+1) for titles and buttons.
static func caps_font() -> Font:
	if _caps == null:
		_caps = FontVariation.new()
		_caps.base_font = ThemeDB.fallback_font
		_caps.spacing_glyph = 1
	return _caps


## Letter-spaced (+2) for small labels and captions.
static func label_font() -> Font:
	if _caps_wide == null:
		_caps_wide = FontVariation.new()
		_caps_wide.base_font = ThemeDB.fallback_font
		_caps_wide.spacing_glyph = 2
	return _caps_wide


# ------------------------------------------------------------------ formatting

## 1234567 -> "1,234,567"
static func fmt_int(value: float) -> String:
	var n := int(roundf(absf(value)))
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if value < 0.0 and n != 0 else "") + s + out


## Modifiers are multipliers: 1.5x, 0.8x.
static func fmt_mult(value: float) -> String:
	return "%.1fx" % value


## Muted health colour: GOOD at full, through WARNING, to HOSTILE.
static func health_color(ratio: float) -> Color:
	if ratio > 0.5:
		return WARNING.lerp(GOOD, (ratio - 0.5) * 2.0)
	return HOSTILE.lerp(WARNING, ratio * 2.0)


# ------------------------------------------------------------------ drawing

## Panel body, optional header band with its hairline, and the frame with corner ticks.
static func draw_panel(canvas: CanvasItem, rect: Rect2, header_height := HEADER_HEIGHT) -> void:
	canvas.draw_rect(rect, PANEL, true)
	if header_height > 0.0:
		canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, header_height)), HEADER, true)
		canvas.draw_rect(Rect2(rect.position.x, rect.position.y + header_height - 1.0, rect.size.x, 1.0), RULE, true)
	draw_frame(canvas, rect)


## 1 px frame inside `rect` with an L-bracket tick at each corner.
static func draw_frame(canvas: CanvasItem, rect: Rect2, frame := FRAME, tick := TICK, width := 1.0) -> void:
	var inner := Rect2(rect.position + Vector2(width, width) * 0.5, rect.size - Vector2(width, width))
	canvas.draw_rect(inner, frame, false, width)
	for corner: Vector2 in [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]:
		var xd := 1.0 if corner.x < inner.get_center().x else -1.0
		var yd := 1.0 if corner.y < inner.get_center().y else -1.0
		canvas.draw_line(corner, corner + Vector2(TICK_LENGTH * xd, 0.0), tick, width)
		canvas.draw_line(corner, corner + Vector2(0.0, TICK_LENGTH * yd), tick, width)


static func draw_rule(canvas: CanvasItem, start: Vector2, width: float) -> void:
	canvas.draw_rect(Rect2(start, Vector2(width, 1.0)), RULE, true)


## Small spaced caps label (captions, section names).
static func draw_label(canvas: CanvasItem, baseline: Vector2, text: String, color := TEXT_MUTED, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, font_size := 10) -> void:
	canvas.draw_string(label_font(), baseline + Vector2(0, 1), text.to_upper(), alignment, width, font_size, Color(0, 0, 0, 0.35))
	canvas.draw_string(label_font(), baseline, text.to_upper(), alignment, width, font_size, color)


## Panel title in a header band.
static func draw_title(canvas: CanvasItem, baseline: Vector2, text: String, color := TEXT_STRONG, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, font_size := 13) -> void:
	canvas.draw_string(caps_font(), baseline, text.to_upper(), alignment, width, font_size, color)


## Normal-case body text / values.
static func draw_text(canvas: CanvasItem, baseline: Vector2, text: String, color := TEXT, font_size := 14, alignment := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	canvas.draw_string(body_font(), baseline, text, alignment, width, font_size, color)


static func text_width(text: String, font_size := 14, caps := false) -> float:
	var f := label_font() if caps else body_font()
	return f.get_string_size(text.to_upper() if caps else text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Caption-value pairs ("RANGE 3.40 km  CLOSING +12 m/s") drawn left to right from `x`.
## Returns the x after the last pair.
static func draw_readouts_left(canvas: CanvasItem, x: float, baseline: float, pairs: Array, value_color := TEXT_STRONG, font_size := 12) -> float:
	for pair: Array in pairs:
		var caption := String(pair[0]).to_upper()
		draw_label(canvas, Vector2(x, baseline), caption)
		x += label_font().get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 5.0
		var col: Color = pair[2] if pair.size() > 2 else value_color
		canvas.draw_string(body_font(), Vector2(x, baseline), String(pair[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
		x += body_font().get_string_size(String(pair[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 14.0
	return x - 14.0


## Same, right-aligned so the last pair ends at `right_x`. Returns the start x.
static func draw_readouts_right(canvas: CanvasItem, right_x: float, baseline: float, pairs: Array, value_color := TEXT_STRONG, font_size := 12) -> float:
	var x := right_x
	for i in range(pairs.size() - 1, -1, -1):
		var caption := String(pairs[i][0]).to_upper()
		var value := String(pairs[i][1])
		var col: Color = pairs[i][2] if pairs[i].size() > 2 else value_color
		var vw := body_font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		x -= vw
		canvas.draw_string(body_font(), Vector2(x, baseline), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
		var cw := label_font().get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		x -= cw + 5.0
		draw_label(canvas, Vector2(x, baseline), caption)
		x -= 14.0
	return x + 14.0


## Thin vertical separator for ribbons.
static func draw_vbar(canvas: CanvasItem, x: float, top: float, height: float) -> void:
	canvas.draw_rect(Rect2(x, top, 1.0, height), FRAME, true)


## Slim bar: black-35% track, muted fill.
static func draw_bar(canvas: CanvasItem, rect: Rect2, ratio: float, fill: Color) -> void:
	canvas.draw_rect(rect, BAR_TRACK, true)
	canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), fill, true)


## A card / list row: CARD fill, 1 px frame, 3 px stripe on the left, optional 2 px bar at the bottom.
static func draw_card(canvas: CanvasItem, rect: Rect2, stripe: Color, hovered := false, progress := -1.0, progress_color := TEXT_MUTED) -> void:
	canvas.draw_rect(rect, CARD_HOVER if hovered else CARD, true)
	canvas.draw_rect(Rect2(rect.position + Vector2(0.5, 0.5), rect.size - Vector2.ONE), THUMB if hovered else FRAME, false, 1.0)
	canvas.draw_rect(Rect2(rect.position, Vector2(3.0, rect.size.y)), stripe, true)
	if progress >= 0.0:
		draw_bar(canvas, Rect2(rect.position.x + 3.0, rect.end.y - 2.0, rect.size.x - 3.0, 2.0), progress, progress_color)


## A small framed caps tag ("FA", "PD"). `on` = accent-tinted (active), otherwise quiet.
## Returns its width.
static func draw_tag(canvas: CanvasItem, pos: Vector2, text: String, on: bool, enabled := true, font_size := 10) -> float:
	var w := label_font().get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 12.0
	var r := Rect2(pos, Vector2(w, 18.0))
	if on:
		canvas.draw_rect(r, Color(0.22, 0.11, 0.08, 0.96), true)
		canvas.draw_rect(r.grow(-0.5), Color(ACCENT, 0.8), false, 1.0)
	else:
		canvas.draw_rect(r, Color(0.105, 0.110, 0.105, 0.92), true)
		canvas.draw_rect(r.grow(-0.5), Color(0.27, 0.28, 0.265, 0.95), false, 1.0)
	var col := ACCENT_TEXT if on else (TEXT if enabled else TEXT_FAINT)
	canvas.draw_string(label_font(), pos + Vector2(6.0, 13.0), text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
	return w


## The bright line on the moving edge of a panel while it opens.
static func draw_edge_line(canvas: CanvasItem, y: float, width: float) -> void:
	canvas.draw_rect(Rect2(0.0, y - 1.0, width, 1.0), EDGE_LINE, true)


## Quadratic ease-out.
static func ease_out(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return 1.0 - (1.0 - t) * (1.0 - t)


# ------------------------------------------------------------------ controls

## Caps label as a Label node.
static func caps_label(text: String, font_size := 10, color := TEXT_MUTED, wide := true) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", label_font() if wide else caps_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


static func body_label(text: String, font_size := 14, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


## The shared interface Theme (built once). Theme inheritance stops at non-Control
## parents (Main is a Node, Battle a Node3D), so every view's root Control sets
## `theme = UiStyle.theme()` itself.
static func theme() -> Theme:
	if _theme == null:
		_theme = create_theme()
	return _theme


## The interface Theme: buttons, panels, tooltips, scrollbars, dropdown buttons.
static func create_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14
	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_shadow_color", "Label", Color(0.0, 0.0, 0.0, 0.35))
	theme.set_constant("shadow_offset_x", "Label", 0)
	theme.set_constant("shadow_offset_y", "Label", 1)

	var panel := _box(PANEL, FRAME)
	panel.set_content_margin_all(PADDING)
	theme.set_stylebox("panel", "PanelContainer", panel)

	var normal := _box(Color(0.105, 0.110, 0.105, 0.92), Color(0.27, 0.28, 0.265, 0.95))
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.140, 0.146, 0.138, 0.96)
	hover.border_color = Color(0.43, 0.44, 0.41, 0.95)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.22, 0.11, 0.08, 0.96)
	pressed.border_color = Color(ACCENT, 0.80)
	var hover_pressed := pressed.duplicate() as StyleBoxFlat
	hover_pressed.bg_color = Color(0.27, 0.13, 0.09, 0.97)
	hover_pressed.border_color = ACCENT
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.075, 0.078, 0.075, 0.85)
	disabled.border_color = Color(0.20, 0.205, 0.195, 0.9)
	for type: String in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type, normal)
		theme.set_stylebox("hover", type, hover)
		theme.set_stylebox("pressed", type, pressed if type == "Button" else hover)
		theme.set_stylebox("hover_pressed", type, hover_pressed if type == "Button" else hover)
		theme.set_stylebox("disabled", type, disabled)
		theme.set_stylebox("focus", type, StyleBoxEmpty.new())
		theme.set_color("font_color", type, TEXT)
		theme.set_color("font_hover_color", type, TEXT_STRONG)
		theme.set_color("font_focus_color", type, TEXT)
		theme.set_color("font_pressed_color", type, ACCENT_TEXT if type == "Button" else TEXT_STRONG)
		theme.set_color("font_hover_pressed_color", type, ACCENT_TEXT.lightened(0.1) if type == "Button" else TEXT_STRONG)
		theme.set_color("font_disabled_color", type, TEXT_FAINT)
	theme.set_font("font", "Button", caps_font())
	theme.set_font_size("font_size", "Button", 12)
	theme.set_font("font", "OptionButton", body_font())
	theme.set_font_size("font_size", "OptionButton", 13)
	theme.set_icon("arrow", "OptionButton", _chevron_icon())

	# Text fields: card fill, 1 px frame, brighter frame while editing.
	var edit := _box(Color(0.075, 0.078, 0.075, 0.92), Color(0.27, 0.28, 0.265, 0.95))
	edit.content_margin_left = 8.0
	edit.content_margin_right = 8.0
	edit.content_margin_top = 3.0
	edit.content_margin_bottom = 3.0
	var edit_focus := edit.duplicate() as StyleBoxFlat
	edit_focus.border_color = Color(0.43, 0.44, 0.41, 0.95)
	theme.set_stylebox("normal", "LineEdit", edit)
	theme.set_stylebox("focus", "LineEdit", edit_focus)
	theme.set_stylebox("read_only", "LineEdit", edit)
	theme.set_font_size("font_size", "LineEdit", 12)
	theme.set_color("font_color", "LineEdit", TEXT_STRONG)
	theme.set_color("font_placeholder_color", "LineEdit", TEXT_FAINT)
	theme.set_color("caret_color", "LineEdit", ACCENT_TEXT)
	theme.set_color("selection_color", "LineEdit", Color(0.22, 0.11, 0.08, 0.96))

	var tooltip := _box(Color(0.045, 0.048, 0.046, 0.97), Color(0.34, 0.35, 0.33, 0.95))
	tooltip.content_margin_left = 9.0
	tooltip.content_margin_right = 9.0
	tooltip.content_margin_top = 6.0
	tooltip.content_margin_bottom = 6.0
	theme.set_stylebox("panel", "TooltipPanel", tooltip)
	theme.set_color("font_color", "TooltipLabel", TEXT)
	theme.set_font_size("font_size", "TooltipLabel", 12)

	var track := StyleBoxFlat.new()
	track.bg_color = TRACK
	track.content_margin_left = 2.0
	track.content_margin_right = 2.0
	for state: String in ["scroll", "scroll_focus"]:
		theme.set_stylebox(state, "VScrollBar", track)
	for entry: Array in [["grabber", THUMB], ["grabber_highlight", THUMB.lightened(0.15)], ["grabber_pressed", THUMB.lightened(0.3)]]:
		var thumb := StyleBoxFlat.new()
		thumb.bg_color = entry[1]
		theme.set_stylebox(entry[0], "VScrollBar", thumb)
	var no_icon := ImageTexture.new()
	for icon: String in ["increment", "increment_highlight", "increment_pressed", "decrement", "decrement_highlight", "decrement_pressed"]:
		theme.set_icon(icon, "VScrollBar", no_icon)
	theme.set_constant("scrollbar_h_separation", "ScrollContainer", 6)
	return theme


static func _box(background: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(0)
	return box


## A thin line chevron for dropdown buttons (line icons only).
static func _chevron_icon() -> Texture2D:
	var img := Image.create(10, 6, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in 5:
		img.set_pixel(i, i, TEXT_MUTED)
		img.set_pixel(9 - i, i, TEXT_MUTED)
	return ImageTexture.create_from_image(img)


## Dropdown list in this style: flat panel, hovered item on CARD_HOVER, the chosen item
## marked by a 3x12 accent bar instead of a radio circle.
static func style_dropdown(option: OptionButton, font_size := 12) -> void:
	style_popup(option.get_popup(), font_size)


## Dropdown-list look for any PopupMenu (radio items show the accent bar when chosen).
static func style_popup(popup: PopupMenu, font_size := 12) -> void:
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(PANEL, 0.98)
	panel.border_color = FRAME
	panel.set_border_width_all(1)
	panel.set_content_margin_all(4.0)
	var hover := StyleBoxFlat.new()
	hover.bg_color = CARD_HOVER
	popup.add_theme_stylebox_override("panel", panel)
	popup.add_theme_stylebox_override("hover", hover)
	for icon_name in ["radio_checked", "radio_checked_disabled"]:
		popup.add_theme_icon_override(icon_name, _dropdown_mark(true))
	for icon_name in ["radio_unchecked", "radio_unchecked_disabled", "checked", "unchecked"]:
		popup.add_theme_icon_override(icon_name, _dropdown_mark(false))
	popup.add_theme_color_override("font_color", TEXT)
	popup.add_theme_color_override("font_hover_color", TEXT_STRONG)
	popup.add_theme_font_size_override("font_size", font_size)
	popup.add_theme_constant_override("v_separation", 8)
	popup.add_theme_constant_override("h_separation", 8)
	popup.add_theme_constant_override("item_start_padding", 6)
	popup.add_theme_constant_override("item_end_padding", 14)


static func _dropdown_mark(chosen: bool) -> Texture2D:
	if not _dropdown_marks.has(chosen):
		var image := Image.create(3, 12, false, Image.FORMAT_RGBA8)
		image.fill(ACCENT if chosen else Color(0.0, 0.0, 0.0, 0.0))
		_dropdown_marks[chosen] = ImageTexture.create_from_image(image)
	return _dropdown_marks[chosen]


## Destructive look: dark red fill, red frame and text.
static func make_red(button: Button, source: Control) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var base := source.get_theme_stylebox(state, "Button")
		if not base is StyleBoxFlat:
			continue
		var red := base.duplicate() as StyleBoxFlat
		if state != "disabled":
			red.border_color = Color(HOSTILE, 0.85 if state == "normal" else 1.0)
			red.bg_color = Color(HOSTILE.darkened(0.7), 0.95) if state != "hover" else Color(HOSTILE.darkened(0.55), 0.97)
		button.add_theme_stylebox_override(state, red)
	button.add_theme_color_override("font_color", HOSTILE)
	button.add_theme_color_override("font_hover_color", HOSTILE.lightened(0.25))
	button.add_theme_color_override("font_pressed_color", HOSTILE.lightened(0.25))
