class_name SkirmishMenu
extends Control
## Temporary combat test bench (until the map layer exists): pick the loadout for each
## hardpoint, PD modes, and the enemy group, then launch a battle. See docs/skirmish.md.

signal launch_requested(config: Dictionary)

const GROUP_KEYS := ["LMB", "RMB", "R", "F"]

var config: Dictionary = {}
var _weapon_opts: Dictionary = {}  # hardpoint id -> OptionButton
var _weapon_ids: Dictionary = {}   # hardpoint id -> Array of weapon ids (index matches option)
var _pd_checks: Dictionary = {}    # hardpoint id -> CheckBox
var _enemy_spins: Dictionary = {}  # enemy id -> SpinBox
var _launch: Button


static func default_config() -> Dictionary:
	var hull := GameDB.get_hull("harrow")
	var pd := {}
	for hp: Dictionary in hull.hardpoints:
		var w := GameDB.get_weapon(String(hull.default_loadout.get(hp["id"], "")))
		if w and w.pd_capable:
			pd[hp["id"]] = w.pd_default
	return {"hull": "harrow", "loadout": hull.default_loadout.duplicate(), "pd_modes": pd, "enemies": {"kite": 1, "mauler": 1}}


func _ready() -> void:
	# Parent is a plain Node, so anchors have nothing to stretch against: size to the viewport.
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func() -> void: size = get_viewport_rect().size)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(820, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	var title := Label.new()
	title.text = "COMBAT SKIRMISH — TEST BENCH"
	title.add_theme_font_size_override("font_size", 26)
	vb.add_child(title)

	var hull := GameDB.get_hull(String(config.get("hull", "harrow")))
	var hl := Label.new()
	hl.text = "%s\n%s" % [hull.class_label, hull.description]
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hl.modulate = Color(0.75, 0.85, 1.0)
	vb.add_child(hl)

	vb.add_child(_header("LOADOUT"))
	var loadout: Dictionary = config.get("loadout", {})
	var pd_modes: Dictionary = config.get("pd_modes", {})
	for hp: Dictionary in hull.hardpoints:
		var hid: String = hp["id"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var lab := Label.new()
		var key: String = GROUP_KEYS[int(hp.get("group", 0))]
		lab.text = "%s  (%s, fires on %s)" % [hid.to_upper(), String(hp["type"]), key]
		lab.custom_minimum_size = Vector2(300, 0)
		row.add_child(lab)
		var opt := OptionButton.new()
		opt.custom_minimum_size = Vector2(240, 0)
		var ids: Array = [""]
		opt.add_item("(empty)")
		for w in GameDB.weapons_for_slot(String(hp["type"])):
			opt.add_item(w.display_name)
			ids.append(w.id)
		var cur := ids.find(String(loadout.get(hid, "")))
		opt.select(maxi(cur, 0))
		row.add_child(opt)
		var pd := CheckBox.new()
		pd.text = "PD mode"
		pd.button_pressed = bool(pd_modes.get(hid, false))
		row.add_child(pd)
		opt.item_selected.connect(func(_i: int) -> void: _refresh_pd(hid))
		_weapon_opts[hid] = opt
		_weapon_ids[hid] = ids
		_pd_checks[hid] = pd
		vb.add_child(row)
		_refresh_pd(hid, false)

	vb.add_child(_header("OPPOSITION"))
	var enemies: Dictionary = config.get("enemies", {})
	var eids := GameDB.enemies.keys()
	eids.sort()
	for eid: String in eids:
		var def := GameDB.get_enemy(eid)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var spin := SpinBox.new()
		spin.min_value = 0
		spin.max_value = 5
		spin.value = int(enemies.get(eid, 0))
		spin.value_changed.connect(func(_v: float) -> void: _refresh_launch())
		row.add_child(spin)
		var lab := Label.new()
		lab.text = "%s — %s" % [def.hull.class_label, def.description]
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		_enemy_spins[eid] = spin
		vb.add_child(row)

	var hint := Label.new()
	hint.text = "In battle: F1 shows all controls. Mouse steers the nose, W/S close/open range, A/D/Space/Ctrl strafe, LMB/RMB/R/F fire."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = Color(0.6, 0.7, 0.8)
	vb.add_child(hint)

	_launch = Button.new()
	_launch.text = "LAUNCH"
	_launch.custom_minimum_size = Vector2(0, 44)
	_launch.pressed.connect(_on_launch)
	vb.add_child(_launch)
	_refresh_launch()
	_launch.grab_focus()


func _header(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 18)
	l.modulate = Color(0.45, 0.85, 1.0)
	return l


func _selected_weapon(hid: String) -> String:
	var opt: OptionButton = _weapon_opts[hid]
	return String(_weapon_ids[hid][opt.selected])


func _refresh_pd(hid: String, reset := true) -> void:
	var w := GameDB.get_weapon(_selected_weapon(hid))
	var cb: CheckBox = _pd_checks[hid]
	cb.disabled = w == null or not w.pd_capable
	if cb.disabled:
		cb.button_pressed = false
	elif reset:
		cb.button_pressed = w.pd_default


func _refresh_launch() -> void:
	var total := 0
	for eid: String in _enemy_spins:
		total += int((_enemy_spins[eid] as SpinBox).value)
	_launch.disabled = total == 0


func _on_launch() -> void:
	var loadout := {}
	var pd := {}
	for hid: String in _weapon_opts:
		var wid := _selected_weapon(hid)
		if wid != "":
			loadout[hid] = wid
		var cb: CheckBox = _pd_checks[hid]
		if not cb.disabled:
			pd[hid] = cb.button_pressed
	var enemies := {}
	for eid: String in _enemy_spins:
		var n := int((_enemy_spins[eid] as SpinBox).value)
		if n > 0:
			enemies[eid] = n
	launch_requested.emit({"hull": config.get("hull", "harrow"), "loadout": loadout, "pd_modes": pd, "enemies": enemies})
