class_name GroupEditor
extends VBoxContainer
## Editor for the six fire groups, used in the loadout screen and the pause menu.
## One row per group: fire key and fire-at-will key (click, then press the new input),
## name, a membership toggle per mount, trigger mode, fire at will, sequence.
## Edits the FireGroup objects in place and emits `changed`. See docs/weapon_groups.md.

signal changed

const W_FIRE := 52.0
const W_AUTO := 44.0
const W_NAME := 112.0
const W_MEMBER := 58.0
const W_TRIG := 72.0
const W_FAW := 48.0
const W_SEQ := 72.0
const SEP := 6

var groups: Array[FireGroup] = []
## [{id, weapon}] — one column per mount; weapon "" = empty mount.
var mounts: Array = []

var _capture_action := ""
var _capture_button: Button
var _status: Label
var _rows: VBoxContainer


func setup(p_groups: Array[FireGroup], p_mounts: Array) -> void:
	groups = p_groups
	mounts = p_mounts
	if is_inside_tree():
		_rebuild()


func set_mounts(p_mounts: Array) -> void:
	mounts = p_mounts
	_rebuild()


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	_rebuild()


func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	_capture_action = ""
	add_child(_header_row())
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	add_child(_rows)
	for i in groups.size():
		_rows.add_child(_group_row(i))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", SEP)
	_status = UiStyle.body_label("", 11, UiStyle.TEXT_FAINT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.text = "Click a key to rebind it."
	foot.add_child(_status)
	var reset_keys := Button.new()
	reset_keys.text = "RESET KEYS"
	reset_keys.custom_minimum_size = Vector2(130, 26)
	Tooltips.attach(reset_keys, Tooltips.compose("Restore the default group keys.", [], ["LMB, RMB, R, F, G, X; fire at will 6-0 and -"]))
	reset_keys.pressed.connect(func() -> void:
		Controls.reset_group_bindings()
		_rebuild())
	foot.add_child(reset_keys)
	var reset_groups := Button.new()
	reset_groups.text = "CLEAR GROUPS"
	reset_groups.custom_minimum_size = Vector2(130, 26)
	Tooltips.attach(reset_groups, Tooltips.compose("Remove every mount from every group.", [], ["Names and settings are kept"]))
	reset_groups.pressed.connect(func() -> void:
		for g in groups:
			g.members.clear()
		_rebuild()
		changed.emit())
	foot.add_child(reset_groups)
	add_child(foot)


func _header_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SEP)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(11 - SEP, 0)
	row.add_child(pad)
	row.add_child(_caption("Fire", W_FIRE, Tooltips.compose("Key that fires the group.", [], ["Hold, or press to latch in toggle mode"])))
	row.add_child(_caption("Auto", W_AUTO, Tooltips.compose("Key that toggles fire at will.", [])))
	row.add_child(_caption("Name", W_NAME, ""))
	for m: Dictionary in mounts:
		var w := String(m.get("weapon", ""))
		row.add_child(_caption(String(m["id"]), W_MEMBER, Tooltips.compose(w if w != "" else "Empty mount.", [], ["Toggle to add this mount to a group"]), 9))
	row.add_child(_caption("Trigger", W_TRIG, Tooltips.compose("How the fire key works.", [], ["Hold: fires while held", "Toggle: a press latches firing on or off"])))
	row.add_child(_caption("FAW", W_FAW, Tooltips.compose("Fire at will.", ["The targeting computer fires on its own when hit odds are good"], ["Odds weigh dispersion at range and how far the target can dodge in the round's flight time"])))
	row.add_child(_caption("Sequence", W_SEQ, Tooltips.compose("How members fire together.", [], ["Salvo: all at once", "Ripple: one after another, 0.3 s apart"])))
	return row


func _caption(text: String, width: float, tooltip: String, font_size := 10) -> Label:
	var l := UiStyle.caps_label(text, font_size)
	l.custom_minimum_size = Vector2(width, 0)
	l.clip_text = true
	if tooltip != "":
		Tooltips.attach(l, tooltip)
		l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


func _group_row(i: int) -> ConsoleCard:
	var g := groups[i]
	var card := ConsoleCard.new(UiStyle.FRIENDLY if not g.members.is_empty() else UiStyle.TEXT_FAINT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SEP)
	card.add_child(row)

	row.add_child(_key_button(Controls.fire_action(i), W_FIRE))
	row.add_child(_key_button(Controls.faw_action(i), W_AUTO))

	var name_edit := LineEdit.new()
	name_edit.text = g.name
	name_edit.max_length = 14
	name_edit.custom_minimum_size = Vector2(W_NAME, 0)
	name_edit.placeholder_text = "Group %d" % (i + 1)
	name_edit.text_changed.connect(func(t: String) -> void:
		g.name = t
		changed.emit())
	row.add_child(name_edit)

	for m: Dictionary in mounts:
		var mid := String(m["id"])
		var weapon := String(m.get("weapon", ""))
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(W_MEMBER, 0)
		b.button_pressed = g.has_member(mid)
		b.text = "IN" if b.button_pressed else ""
		b.disabled = weapon == ""
		if weapon == "":
			b.tooltip_text = Tooltips.compose("", [], [], ["Empty mount"])
		b.toggled.connect(func(on: bool) -> void:
			g.set_member(mid, on)
			b.text = "IN" if on else ""
			card.stripe = UiStyle.FRIENDLY if not g.members.is_empty() else UiStyle.TEXT_FAINT
			card.queue_redraw()
			changed.emit())
		row.add_child(b)

	var trig := Button.new()
	trig.custom_minimum_size = Vector2(W_TRIG, 0)
	trig.text = "TOGGLE" if g.trigger_toggle else "HOLD"
	trig.pressed.connect(func() -> void:
		g.trigger_toggle = not g.trigger_toggle
		g.latched = false
		trig.text = "TOGGLE" if g.trigger_toggle else "HOLD"
		changed.emit())
	row.add_child(trig)

	var faw := Button.new()
	faw.toggle_mode = true
	faw.text = "FAW"
	faw.custom_minimum_size = Vector2(W_FAW, 0)
	faw.button_pressed = g.fire_at_will
	faw.toggled.connect(func(on: bool) -> void:
		g.fire_at_will = on
		changed.emit())
	row.add_child(faw)

	var seq := Button.new()
	seq.custom_minimum_size = Vector2(W_SEQ, 0)
	seq.text = "RIPPLE" if g.ripple else "SALVO"
	seq.pressed.connect(func() -> void:
		g.ripple = not g.ripple
		seq.text = "RIPPLE" if g.ripple else "SALVO"
		changed.emit())
	row.add_child(seq)
	return card


func _key_button(action: String, width: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(width, 0)
	b.clip_text = true
	b.text = Controls.binding_text(action)
	b.set_meta("action", action)
	Tooltips.attach(b, Tooltips.compose(Controls.label(action) + ".", [], ["Click, then press a key or mouse button", "Esc cancels"]))
	b.pressed.connect(func() -> void: _start_capture(action, b))
	return b


func _start_capture(action: String, b: Button) -> void:
	_end_capture()
	_capture_action = action
	_capture_button = b
	b.text = "..."
	b.add_theme_color_override("font_color", UiStyle.ACCENT_TEXT)
	_set_status("Press a key or mouse button for %s." % Controls.label(action).to_lower(), UiStyle.ACCENT_TEXT)


func _end_capture() -> void:
	if _capture_button and is_instance_valid(_capture_button):
		_capture_button.remove_theme_color_override("font_color")
		_capture_button.text = Controls.binding_text(String(_capture_button.get_meta("action")))
	_capture_action = ""
	_capture_button = null


func _input(event: InputEvent) -> void:
	if _capture_action == "":
		return
	if event is InputEventKey and event.is_pressed() and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_end_capture()
		_set_status("Rebind cancelled.", UiStyle.TEXT_FAINT)
		get_viewport().set_input_as_handled()
		return
	if not Controls.capturable(event):
		return
	get_viewport().set_input_as_handled()
	var action := _capture_action
	var err: String = Controls.rebind(action, event)
	_end_capture()
	if err != "":
		_set_status(err + ".", UiStyle.HOSTILE)
		return
	_set_status("%s bound to %s." % [Controls.label(action), Controls.binding_text(action)], UiStyle.GOOD)
	_refresh_keys(self)
	changed.emit()


## Swaps can change two buttons, so refresh every key button.
func _refresh_keys(node: Node) -> void:
	for c in node.get_children():
		if c is Button and c.has_meta("action"):
			(c as Button).text = Controls.binding_text(String(c.get_meta("action")))
		_refresh_keys(c)


func _set_status(text: String, color: Color) -> void:
	if _status:
		_status.text = text
		_status.add_theme_color_override("font_color", color)
