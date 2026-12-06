class_name MainMenu
extends Control
## Title screen: NEW GAME and LOAD GAME (greyed out until the campaign exists) and SKIRMISH
## (the combat test bench). The player's hull turns slowly on the right as a backdrop.
## Field Console style (docs/ui_style.md). See docs/main_menu.md.

signal skirmish_requested

const ENTRY_SIZE := Vector2(440, 64)
const LEFT := 120.0

var _ship: ShipViewer


func _ready() -> void:
	theme = UiStyle.theme()
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func() -> void: size = get_viewport_rect().size)

	var bg := ColorRect.new()
	bg.color = UiStyle.BACKGROUND
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var deco := Control.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(_draw_backdrop.bind(deco))
	add_child(deco)

	# Backdrop: the player's hull with its default loadout, turning slowly on the right.
	var hull := GameDB.get_hull("harrow")
	_ship = ShipViewer.new()
	_ship.showcase = true
	_ship.setup(hull, hull.default_loadout)
	_ship.anchor_left = 0.36
	_ship.anchor_right = 1.0
	_ship.anchor_top = 0.08
	_ship.anchor_bottom = 0.92
	add_child(_ship)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.position = Vector2(LEFT, 0)
	col.anchor_top = 0.5
	col.anchor_bottom = 0.5
	col.offset_left = LEFT
	col.offset_top = -40
	col.offset_bottom = 260
	col.offset_right = LEFT + ENTRY_SIZE.x
	add_child(col)
	var soon := Tooltips.compose("The campaign is not built yet.", [], ["Only the combat layer exists for now"])
	col.add_child(_entry("New game", "Start a campaign across the orbital chart", false, soon))
	col.add_child(_entry("Load game", "Continue a saved campaign", false, soon))
	col.add_child(_entry("Skirmish", "Combat test bench: fit the ship, pick the opposition, fight", true, ""))


func _entry(title: String, caption: String, enabled: bool, tooltip: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = ENTRY_SIZE
	b.disabled = not enabled
	b.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	# Text is drawn by hand (title + caption); the theme supplies the box per state.
	b.draw.connect(func() -> void:
		var hot := enabled and (b.is_hovered() or b.has_focus())
		var stripe := UiStyle.ACCENT if hot else (UiStyle.FRIENDLY if enabled else UiStyle.FRAME)
		b.draw_rect(Rect2(0, 0, 3, b.size.y), stripe, true)
		var tcol := UiStyle.TEXT_STRONG if enabled else UiStyle.TEXT_FAINT
		UiStyle.draw_title(b, Vector2(20, 28), title.to_upper(), UiStyle.ACCENT_TEXT if hot else tcol, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		UiStyle.draw_text(b, Vector2(20, 50), caption, UiStyle.TEXT_MUTED if enabled else UiStyle.TEXT_FAINT, 12)
		if not enabled:
			UiStyle.draw_label(b, Vector2(0, 28), "Not available yet", UiStyle.TEXT_FAINT, HORIZONTAL_ALIGNMENT_RIGHT, b.size.x - 16.0, 10))
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	b.focus_entered.connect(b.queue_redraw)
	b.focus_exited.connect(b.queue_redraw)
	if enabled:
		b.pressed.connect(func() -> void: skirmish_requested.emit())
		b.ready.connect(b.grab_focus)
	if tooltip != "":
		Tooltips.attach(b, tooltip)
	return b


func _draw_backdrop(c: Control) -> void:
	var s := c.size
	# Drafting grid, fading toward the left where the menu sits.
	var step := 48.0
	var x := 0.0
	while x < s.x:
		c.draw_line(Vector2(x, 0), Vector2(x, s.y), Color(0.8, 0.8, 0.74, 0.04 * clampf(x / s.x * 1.6, 0.0, 1.0)), 1.0)
		x += step
	var y := 0.0
	while y < s.y:
		c.draw_line(Vector2(s.x * 0.3, y), Vector2(s.x, y), Color(0.8, 0.8, 0.74, 0.025), 1.0)
		y += step
	var top := s.y * 0.5 - 150.0
	UiStyle.draw_label(c, Vector2(LEFT, top - 54.0), "Hard sci-fi space combat", UiStyle.TEXT_MUTED, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	UiStyle.draw_title(c, Vector2(LEFT, top), "TESTHARDSCIFI", UiStyle.TEXT_STRONG, HORIZONTAL_ALIGNMENT_LEFT, -1, 54)
	c.draw_rect(Rect2(LEFT, top + 22.0, 64.0, 3.0), UiStyle.ACCENT, true)
	UiStyle.draw_label(c, Vector2(LEFT, s.y - 32.0), "Prototype  |  combat layer only", UiStyle.TEXT_FAINT, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
