class_name GroupEditor
extends VBoxContainer
## Editor for the fire groups, used in the loadout screen and the pause menu.
## A loadout starts with one unbound group; ADD GROUP adds more (up to FireGroup.MAX) and
## each row's red remove button deletes one (at least one always stays).
## Row: fire key and fire-at-will key (click, then press the new input; Esc cancels;
## the second button on a bound key unbinds), name, a membership toggle per mount,
## trigger mode, fire at will, sequence, remove.
## Edits the FireGroup objects in place and emits `changed`. See docs/weapon_groups.md.

signal changed

const W_FIRE := 52.0
const W_AUTO := 44.0
const W_NAME := 112.0
const W_MEMBER := 58.0
const W_TRIG := 72.0
const W_FAW := 48.0
const W_SEQ := 72.0
const W_DEL := 26.0
const SEP := 6

var groups: Array[FireGroup] = []
## [{id, weapon}] — one column per mount; weapon "" = empty mount.
var mounts: Array = []

## What is being rebound: group index and "fire" / "faw".
var _capture_group := -1
var _capture_kind := ""
var _capture_button: Button
var _status: Label
var _status_text := "Click a key slot, then press a key or mouse button."
var _status_color := UiStyle.TEXT_FAINT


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
		remove_child(c)
		c.queue_free()
	_capture_group = -1
	_capture_button = null
	add_child(_header_row())
	for i in groups.size():
		add_child(_group_row(i))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", SEP)
	_status = UiStyle.body_label(_status_text, 11, _status_color)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_status)
	var add := Button.new()
	add.text = "ADD GROUP"
	add.custom_minimum_size = Vector2(130, 26)
	add.disabled = groups.size() >= FireGroup.MAX
	if add.disabled:
		Tooltips.attach(add, Tooltips.compose("Add another fire group.", [], [], ["At most %d groups" % FireGroup.MAX]))
	else:
		Tooltips.attach(add, Tooltips.compose("Add another fire group.", [], ["New groups start empty and unbound"]))
	add.pressed.connect(func() -> void:
		groups.append(FireGroup.new_group(groups.size() + 1))
		_after_edit(true))
	foot.add_child(add)
	var clear := Button.new()
	clear.text = "CLEAR GROUPS"
	clear.custom_minimum_size = Vector2(130, 26)
	Tooltips.attach(clear, Tooltips.compose("Remove every mount from every group.", [], ["Names, keys and settings are kept"]))
	clear.pressed.connect(func() -> void:
		for g in groups:
			g.members.clear()
		_after_edit(true))
	foot.add_child(clear)
	add_child(foot)


## Applies key bindings, optionally rebuilds the rows, and tells listeners.
func _after_edit(rebuild: bool) -> void:
	Controls.apply_groups(groups)
	if rebuild:
		_rebuild()
	changed.emit()


func _header_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SEP)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(11 - SEP, 0)
	row.add_child(pad)
	row.add_child(_caption("Fire", W_FIRE, Tooltips.compose("Key that fires the group.", [], ["Unbound by default", "Hold, or press to latch in toggle mode"])))
	row.add_child(_caption("Auto", W_AUTO, Tooltips.compose("Key that toggles fire at will.", [], ["Unbound by default"])))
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

	row.add_child(_key_button(i, "fire", W_FIRE))
	row.add_child(_key_button(i, "faw", W_AUTO))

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

	var del := Button.new()
	del.custom_minimum_size = Vector2(W_DEL, 0)
	del.disabled = groups.size() <= 1
	del.draw.connect(func() -> void:
		# A line-drawn cross, in the button's current text colour.
		var col := UiStyle.TEXT_FAINT if del.disabled else UiStyle.HOSTILE
		var c := del.size * 0.5
		del.draw_line(c + Vector2(-4, -4), c + Vector2(4, 4), col, 1.2, true)
		del.draw_line(c + Vector2(-4, 4), c + Vector2(4, -4), col, 1.2, true))
	if del.disabled:
		del.tooltip_text = Tooltips.compose("Remove this group.", [], [], ["At least one group is needed"])
	else:
		UiStyle.make_red(del, self)
		del.tooltip_text = Tooltips.compose("Remove this group.", [], ["Groups below it move up, keeping their keys"])
	del.pressed.connect(func() -> void:
		groups.remove_at(i)
		_after_edit(true))
	row.add_child(del)
	return card


func _key_dict(i: int, kind: String) -> Dictionary:
	return groups[i].fire_key if kind == "fire" else groups[i].faw_key


func _key_button(i: int, kind: String, width: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(width, 0)
	b.clip_text = true
	var text := Controls.key_text(_key_dict(i, kind))
	b.text = text if text != "" else "--"
	if text == "":
		b.add_theme_color_override("font_color", UiStyle.TEXT_FAINT)
	var what := "Fire key" if kind == "fire" else "Fire-at-will key"
	var notes: Array = ["Click, then press a key or mouse button", "Esc cancels, Backspace unbinds"]
	Tooltips.attach(b, Tooltips.compose("%s for this group." % what, [], notes))
	b.pressed.connect(func() -> void: _start_capture(i, kind, b))
	return b


func _start_capture(i: int, kind: String, b: Button) -> void:
	_end_capture()
	_capture_group = i
	_capture_kind = kind
	_capture_button = b
	b.text = "..."
	b.add_theme_color_override("font_color", UiStyle.ACCENT_TEXT)
	_set_status("Press a key or mouse button. Esc cancels, Backspace unbinds.", UiStyle.ACCENT_TEXT)


func _end_capture() -> void:
	if _capture_button and is_instance_valid(_capture_button):
		var text := Controls.key_text(_key_dict(_capture_group, _capture_kind)) if _capture_group >= 0 else ""
		_capture_button.text = text if text != "" else "--"
		if text == "":
			_capture_button.add_theme_color_override("font_color", UiStyle.TEXT_FAINT)
		else:
			_capture_button.remove_theme_color_override("font_color")
	_capture_group = -1
	_capture_button = null


func _input(event: InputEvent) -> void:
	if _capture_group < 0:
		return
	if event is InputEventKey and event.is_pressed():
		var code := (event as InputEventKey).physical_keycode
		if code == KEY_ESCAPE:
			_end_capture()
			_set_status("Rebind cancelled.", UiStyle.TEXT_FAINT)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_BACKSPACE:
			get_viewport().set_input_as_handled()
			_bind(_capture_group, _capture_kind, {})
			return
	if not Controls.capturable(event):
		return
	get_viewport().set_input_as_handled()
	var used := Controls.fixed_action_using(event)
	if used != "":
		_end_capture()
		_set_status("Already used by %s." % Controls.label(used), UiStyle.HOSTILE)
		return
	_bind(_capture_group, _capture_kind, Controls.event_to_dict(event))


## Sets a binding. If another group slot already has that input, the two swap.
func _bind(i: int, kind: String, d: Dictionary) -> void:
	var old := _key_dict(i, kind).duplicate()
	if not d.is_empty():
		for j in groups.size():
			for k: String in ["fire", "faw"]:
				if (j != i or k != kind) and _key_dict(j, k) == d:
					_set_key(j, k, old)
	_set_key(i, kind, d)
	var what := "fire key" if kind == "fire" else "fire-at-will key"
	var gname := groups[i].name if groups[i].name != "" else "Group %d" % (i + 1)
	if d.is_empty():
		_set_status("%s %s unbound." % [gname, what], UiStyle.TEXT_MUTED)
	else:
		_set_status("%s %s: %s." % [gname, what, Controls.key_text(d)], UiStyle.GOOD)
	_after_edit(true)


func _set_key(i: int, kind: String, d: Dictionary) -> void:
	if kind == "fire":
		groups[i].fire_key = d.duplicate()
	else:
		groups[i].faw_key = d.duplicate()


func _set_status(text: String, color: Color) -> void:
	_status_text = text
	_status_color = color
	if _status and is_instance_valid(_status):
		_status.text = text
		_status.add_theme_color_override("font_color", color)
