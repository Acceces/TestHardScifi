class_name SkirmishMenu
extends Control
## Temporary combat test bench (until the map layer exists): pick the loadout for each
## hardpoint, PD modes, and the enemy group, then launch a battle. Layout (re-designed
## 2026-12-06): the ship viewer is the centrepiece stage; specification + hardpoints on the
## left, opposition + launch on the right (the weapon-groups strip under the stage was removed
## 2026-12-07 with fire groups).
## Field Console style (docs/ui_style.md). See docs/skirmish.md.

signal launch_requested(config: Dictionary)
## MAIN MENU button or Esc: back to the title screen, keeping this configuration.
signal back_requested(config: Dictionary)

const SHIP_WIDTH := 400.0
const OPPOSITION_WIDTH := 380.0
const MARGIN := 16.0
const MOUNT_INFO := {
	"spinal": "Spinal mount. Fires along the nose only.",
	"turret": "Turret mount. Covers a wide arc around its axis.",
	"launcher": "Launch cells. Fires along its axis; missiles steer themselves.",
}

var config: Dictionary = {}
var _hull: HullDef
var _weapon_opts: Dictionary = {}  # hardpoint id -> OptionButton
var _weapon_ids: Dictionary = {}   # hardpoint id -> Array of weapon ids, index = option index
var _pd_buttons: Dictionary = {}   # hardpoint id -> Button (toggle)
## Duels (docs/duels.md): exactly one opponent is picked (enemy id, "" = none yet).
var _opponent := ""
var _opp_cards: Dictionary = {}    # enemy id -> ConsoleCard
var _opp_tags: Dictionary = {}     # enemy id -> Label
var _hardpoint_section: ConsoleSection
var _ship_section: ConsoleSection
var _launch: Button
var _viewer: ShipViewer
var _picker: PopupMenu
var _picker_hid := ""
var _cards: Dictionary = {}        # hardpoint id -> ConsoleCard
var _hp_sizes: Dictionary = {}     # hardpoint id -> WeaponDef.Size index
## Module slots (docs/modules.md): group -> [OptionButton per slot]; group -> option ids.
var _module_opts: Dictionary = {}
var _module_ids: Dictionary = {}
## Profile values that modules change: caption -> value Label.
var _profile_vals: Dictionary = {}
## Ability slots (docs/abilities.md), in key order: the picker, its option ids, its category.
var _ability_opts: Array[OptionButton] = []
var _ability_ids: Array = []
var _ability_cats: Array[String] = []
## Ability key buttons (index = key slot), the category sections showing their keys
## ([section, first key, count]), and the key slot waiting for a new binding (-1 = none).
var _key_buttons: Array[Button] = []
var _key_sections: Array = []
var _capturing := -1


## Blank slate: nothing fitted, no enemies (the starting menu state).
static func default_config() -> Dictionary:
	return {"hull": "harrow", "loadout": {}, "pd_modes": {}, "enemies": {},
		"abilities": {}}


## The hull's default loadout in a duel against the Rival, for --autostart tests.
static func test_config() -> Dictionary:
	var hull := GameDB.get_hull("harrow")
	return {"hull": "harrow", "loadout": hull.default_loadout.duplicate(), "pd_modes": default_pd(hull, hull.default_loadout), "enemies": {"rival": 1}, "abilities": {}}


static func default_pd(hull: HullDef, loadout: Dictionary) -> Dictionary:
	var pd := {}
	for hp: Dictionary in hull.hardpoints:
		var w := GameDB.get_weapon(String(loadout.get(hp["id"], "")))
		if w and w.pd_capable:
			pd[hp["id"]] = bool(hull.default_pd_modes.get(hp["id"], w.pd_default))
	return pd


func _ready() -> void:
	Controls.bindings_changed.connect(_refresh_keys)
	theme = UiStyle.theme()
	# Parent is a plain Node, so anchors have nothing to stretch against: size to the viewport.
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func() -> void: size = get_viewport_rect().size)
	_hull = GameDB.get_hull(String(config.get("hull", "harrow")))
	for eid: String in (config.get("enemies", {}) as Dictionary):
		if int(config["enemies"][eid]) > 0 and GameDB.get_enemy(eid) != null:
			_opponent = eid
			break

	var bg := ColorRect.new()
	bg.color = UiStyle.BACKGROUND
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# No top ribbon (removed 2026-12-08, user); Esc still goes back to the main menu.
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, int(MARGIN))
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(UiStyle.GAP))
	margin.add_child(row)
	var left := _build_ship_panel()
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", int(UiStyle.GAP))
	row.add_child(middle)
	middle.add_child(_build_stage())
	var right := _build_opposition_panel()
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	_refresh_all()


# ------------------------------------------------------------------ ship panel

func _build_ship_panel() -> ConsolePanel:
	var panel := ConsolePanel.new("Specification", "PLAYER", UiStyle.FRIENDLY.lerp(UiStyle.TEXT, 0.4))
	panel.custom_minimum_size = Vector2(SHIP_WIDTH, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)

	var desc := UiStyle.body_label(_hull.description, 12, UiStyle.TEXT_MUTED)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)

	vb.add_child(ConsoleSection.new("Profile"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)
	var h := _hull
	_field(grid, "Integrity", UiStyle.fmt_int(h.max_integrity), Tooltips.compose("Hull strength. Thin: avoid hits, don't absorb them.", [], ["Carries over between battles", "No APS: fit point defense (PD toggle) to stop missiles"]))
	_field(grid, "Main drive", "%s m/s²" % UiStyle.fmt_int(h.main_accel), Tooltips.compose("Thrust along the nose only, while lit.", [], ["Unlimited propellant"]))
	_field(grid, "RCS", "%s m/s²" % UiStyle.fmt_int(h.rcs_accel), Tooltips.compose("Translation thrusters in any direction.", [], ["W A S D, E up, Q down", "Adds to the main drive"]))
	_field(grid, "Turn accel", "%s°/s²" % UiStyle.fmt_int(h.turn_accel), Tooltips.compose("How fast the hull starts and stops a turn.", [], ["To change course, turn the nose and burn"]))
	_field(grid, "Turn rate", "%s°/s" % UiStyle.fmt_int(h.max_turn_rate), Tooltips.compose("Fastest rotation of the hull.", [], ["Angular acceleration %s°/s²" % UiStyle.fmt_int(h.turn_accel)]))

	# Modules (docs/modules.md): one picker per fixed slot; the profile above follows them.
	var mod_section := ConsoleSection.new("Modules")
	vb.add_child(mod_section)
	var fitted_mods: Dictionary = config.get("modules", {})
	for group: String in h.module_slots:
		var ids: Array = fitted_mods.get(group, h.default_modules.get(group, []))
		for i in int(h.module_slots[group]):
			vb.add_child(_module_row(group, i, String(ids[i]) if i < ids.size() else ""))
	_update_profile()

	_hardpoint_section = ConsoleSection.new("Hardpoints")
	vb.add_child(_hardpoint_section)
	var loadout: Dictionary = config.get("loadout", {})
	var pd_modes: Dictionary = config.get("pd_modes", {})
	for hp: Dictionary in h.hardpoints:
		vb.add_child(_hardpoint_row(hp, String(loadout.get(hp["id"], "")), bool(pd_modes.get(hp["id"], false))))

	# Ability slots by category (2026-12-09): one section each, keys numbered across them.
	var fitted: Dictionary = config.get("abilities", {})
	var key := 0
	for cat: Dictionary in Ability.CATEGORIES:
		var cid: String = cat["id"]
		var n := int(h.ability_slots.get(cid, 0))
		if n <= 0:
			continue
		var sec := ConsoleSection.new(String(cat["name"]))
		_key_sections.append([sec, key, n])
		Tooltips.attach(sec, Tooltips.compose(String(cat["desc"])))
		vb.add_child(sec)
		var ids: Array = fitted.get(cid, h.default_abilities.get(cid, []))
		for i in n:
			if key >= Ability.KEYS:
				break
			vb.add_child(_ability_row(cid, i, n, key, String(ids[i]) if i < ids.size() else ""))
			key += 1
	_refresh_keys()
	return panel


## One module slot: the group's name and a picker of its modules. docs/modules.md.
func _module_row(group: String, slot: int, module_id: String) -> ConsoleCard:
	var card := ConsoleCard.new(UiStyle.ACCENT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var key := UiStyle.caps_label(group.replace("_", " ") + ("  %d" % (slot + 1) if int(_hull.module_slots[group]) > 1 else ""), 11, UiStyle.TEXT_STRONG, false)
	key.custom_minimum_size = Vector2(96, 0)
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(key)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.fit_to_longest_item = false
	UiStyle.style_dropdown(opt)
	var ids: Array = []
	for m: ModuleDef in GameDB.modules_in_group(group):
		ids.append(m.id)
		opt.add_item(m.display_name)
	_module_ids[group] = ids
	opt.select(maxi(ids.find(module_id), 0))
	opt.item_selected.connect(func(_i: int) -> void:
		_update_profile()
		_refresh_all())
	row.add_child(opt)
	if not _module_opts.has(group):
		_module_opts[group] = []
	(_module_opts[group] as Array).append(opt)
	return card


func _current_modules() -> Dictionary:
	var out := {}
	for group: String in _module_opts:
		var ids: Array = []
		for opt: OptionButton in _module_opts[group]:
			ids.append(String(_module_ids[group][opt.selected]))
		out[group] = ids
	return out


## The profile values with the chosen modules applied, and each picker's tooltip.
func _update_profile() -> void:
	var h: HullDef = _hull.duplicate()
	for group: String in _module_opts:
		for opt: OptionButton in _module_opts[group]:
			var m := GameDB.get_module(String(_module_ids[group][opt.selected]))
			if m == null:
				continue
			for k: Variant in m.hull_overrides:
				h.set(String(k), m.hull_overrides[k])
			Tooltips.attach(opt, Tooltips.compose(m.description, Array(m.pros), [], Array(m.cons)))
	var vals := {"Main drive": "%s m/s²" % UiStyle.fmt_int(h.main_accel), "RCS": "%s m/s²" % UiStyle.fmt_int(h.rcs_accel),
		"Turn accel": "%s°/s²" % UiStyle.fmt_int(h.turn_accel), "Turn rate": "%s°/s" % UiStyle.fmt_int(h.max_turn_rate)}
	for cap: String in vals:
		if _profile_vals.has(cap):
			(_profile_vals[cap] as Label).text = vals[cap]


## One ability slot of category `cid`: its key and a picker of that category's abilities (the
## same one may fill several slots). docs/abilities.md.
func _ability_row(cid: String, slot: int, slots: int, key_i: int, ability_id: String) -> ConsoleCard:
	var card := ConsoleCard.new(UiStyle.ACCENT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	# Key button (2026-12-09, user): click, then press the new key; Esc cancels; right-click resets.
	var kb := Button.new()
	kb.custom_minimum_size = Vector2(56, 0)
	kb.focus_mode = Control.FOCUS_NONE
	kb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	kb.pressed.connect(func() -> void: _start_capture(key_i))
	kb.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
			_capturing = -1
			Controls.reset("ability_%d" % (key_i + 1)))
	Tooltips.attach(kb, Tooltips.compose("The key that fires this slot.", [], ["Click, then press a key or mouse button (Esc cancels)", "Right-click: back to the default", "Slots may share a key: one press fires them all"]))
	row.add_child(kb)
	_key_buttons.append(kb)
	var cap := cid.trim_suffix("s").to_upper() + ("  %d" % (slot + 1) if slots > 1 else "")
	var key := UiStyle.caps_label(cap, 11, UiStyle.TEXT_STRONG, false)
	key.custom_minimum_size = Vector2(130, 0)
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Tooltips.attach(key, Tooltips.compose("In-battle ability slot.", [], ["Each ability has a cooldown or charges"]))
	row.add_child(key)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.fit_to_longest_item = false
	UiStyle.style_dropdown(opt)
	var ids := Ability.ids_in(cid)
	for aid in ids:
		opt.add_item(String(Ability.DEFS[aid]["name"]))
	opt.select(maxi(ids.find(ability_id), 0))
	opt.item_selected.connect(func(_i: int) -> void: _refresh_all())
	row.add_child(opt)
	_ability_opts.append(opt)
	_ability_ids.append(ids)
	_ability_cats.append(cid)
	return card


func _start_capture(key_i: int) -> void:
	_capturing = key_i
	_refresh_keys()


## Key texts on the ability key buttons and the category sections ("KEYS 1, 2").
func _refresh_keys(note := "") -> void:
	for i in _key_buttons.size():
		var b: Button = _key_buttons[i]
		if i == _capturing:
			b.text = "..."
		else:
			b.text = Controls.action_text("ability_%d" % (i + 1))
	for e: Array in _key_sections:
		var names: Array = []
		for k in range(int(e[1]), int(e[1]) + int(e[2])):
			names.append(Controls.action_text("ability_%d" % (k + 1)))
		(e[0] as ConsoleSection).set_count(note if note != "" else ("KEY " if names.size() == 1 else "KEYS ") + ", ".join(names))


## While a key button waits for input: the next key or mouse button becomes its binding.
func _input(event: InputEvent) -> void:
	if _capturing < 0 or not Controls.capturable(event):
		return
	get_viewport().set_input_as_handled()
	var key_i := _capturing
	_capturing = -1
	if event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		_refresh_keys()
		return
	var clash: String = Controls.bind("ability_%d" % (key_i + 1), event)
	if clash != "":
		_refresh_keys("TAKEN: " + clash.to_upper())
		get_tree().create_timer(2.0).timeout.connect(func() -> void:
			if is_instance_valid(self):
				_refresh_keys())


func _ability_id(i: int) -> String:
	var ids: Array = _ability_ids[i]
	return String(ids[_ability_opts[i].selected]) if not ids.is_empty() else ""


## category -> [ability ids], in slot order (config["abilities"]).
func _current_abilities() -> Dictionary:
	var out := {}
	for i in _ability_opts.size():
		var cid: String = _ability_cats[i]
		if not out.has(cid):
			out[cid] = []
		(out[cid] as Array).append(_ability_id(i))
	return out


func _field(grid: GridContainer, caption: String, value: String, tooltip: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(UiStyle.caps_label(caption))
	var v := UiStyle.body_label(value, 12, UiStyle.TEXT_STRONG)
	if tooltip != "":
		Tooltips.attach(v, tooltip)
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(v)
	grid.add_child(box)
	_profile_vals[caption] = v


func _hardpoint_row(hp: Dictionary, weapon_id: String, pd_on: bool) -> ConsoleCard:
	var hid: String = hp["id"]
	var card := ConsoleCard.new(UiStyle.FRIENDLY)
	_cards[hid] = card
	card.mouse_entered.connect(func() -> void: if _viewer: _viewer.set_highlight(hid))
	card.mouse_exited.connect(func() -> void: if _viewer and _viewer.hovered == hid: _viewer.set_highlight(""))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var hsize := WeaponDef.hp_size(hp)
	_hp_sizes[hid] = hsize
	var name_label := UiStyle.caps_label("%s  %s" % [hid, WeaponDef.SIZE_NAMES[hsize]], 11, UiStyle.TEXT_STRONG, false)
	name_label.custom_minimum_size = Vector2(96, 0)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var arc := float(hp.get("arc", 180.0))
	var mount_type := String(hp["type"])
	var arc_note := "Arc %s° from the nose" % InfoText._num(arc) if mount_type == "spinal" else ("Arc %s° from its axis" % InfoText._num(arc) if mount_type == "turret" else "Any orientation")
	var fits_note := "Size %s: takes %s weapons, and missiles" % [WeaponDef.SIZE_NAMES[hsize], " / ".join(WeaponDef.SIZE_NAMES.slice(0, hsize + 1))]
	Tooltips.attach(name_label, Tooltips.compose(MOUNT_INFO.get(mount_type, ""), [], [fits_note, arc_note]))
	row.add_child(name_label)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.fit_to_longest_item = false
	UiStyle.style_dropdown(opt)
	var ids: Array = [""]
	opt.add_item("Empty slot")
	for w in GameDB.weapons_for_hardpoint(hp):
		opt.add_item(w.display_name)
		ids.append(w.id)
	opt.select(maxi(ids.find(weapon_id), 0))
	opt.item_selected.connect(func(_i: int) -> void: _on_weapon_changed(hid))
	row.add_child(opt)
	_weapon_opts[hid] = opt
	_weapon_ids[hid] = ids

	var pd := Button.new()
	pd.text = "PD"
	pd.toggle_mode = true
	pd.button_pressed = pd_on
	pd.custom_minimum_size = Vector2(48, 0)
	pd.toggled.connect(func(_on: bool) -> void: _refresh_all())
	row.add_child(pd)
	_pd_buttons[hid] = pd
	return card


## Weapon picker for a mount, opened from the 3D viewer. Same choices as the card's dropdown.
func _open_picker(hid: String, at: Vector2) -> void:
	_picker_hid = hid
	_picker.clear()
	var opt: OptionButton = _weapon_opts[hid]
	for i in opt.item_count:
		_picker.add_radio_check_item(opt.get_item_text(i), i)
		_picker.set_item_checked(i, i == opt.selected)
	_picker.reset_size()
	_picker.popup(Rect2i(Vector2i(at), Vector2i.ZERO))


func _on_picker(idx: int) -> void:
	if _picker_hid == "" or not _weapon_opts.has(_picker_hid):
		return
	(_weapon_opts[_picker_hid] as OptionButton).select(idx)
	_on_weapon_changed(_picker_hid)


## Hovering a mount in the viewer lights up its card.
func _highlight_card(hid: String) -> void:
	for k: String in _cards:
		(_cards[k] as ConsoleCard).modulate = Color(1.25, 1.2, 1.15) if k == hid else Color.WHITE


func _current_loadout() -> Dictionary:
	var lo := {}
	for hid: String in _weapon_opts:
		var wid := _selected_weapon(hid)
		if wid != "":
			lo[hid] = wid
	return lo


# ------------------------------------------------------------------ stage

## The centrepiece: the hull in 3D with clickable hardpoint callouts (docs/skirmish.md).
func _build_stage() -> ShipViewer:
	_viewer = ShipViewer.new()
	_viewer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewer.setup(_hull, config.get("loadout", {}))
	_viewer.pd_modes = config.get("pd_modes", {})
	_viewer.hardpoint_clicked.connect(_open_picker)
	_viewer.hardpoint_hovered.connect(_highlight_card)
	_picker = PopupMenu.new()
	UiStyle.style_popup(_picker)
	_picker.min_size = Vector2i(200, 0)
	_picker.id_pressed.connect(_on_picker)
	add_child(_picker)
	return _viewer


# ------------------------------------------------------------------ opposition panel

func _build_opposition_panel() -> ConsolePanel:
	var panel := ConsolePanel.new("Opponent", "DUEL", UiStyle.HOSTILE.lerp(UiStyle.TEXT, 0.4))
	panel.custom_minimum_size = Vector2(OPPOSITION_WIDTH, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	_ship_section = ConsoleSection.new("Pick one")
	vb.add_child(_ship_section)
	var eids := GameDB.enemies.keys()
	eids.sort()
	for eid: String in eids:
		vb.add_child(_enemy_row(GameDB.get_enemy(eid)))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	var hint := UiStyle.body_label("F1 in battle lists every control.", 11, UiStyle.TEXT_FAINT)
	vb.add_child(hint)
	var rule := ConsoleSection.new("")
	rule.custom_minimum_size = Vector2(0, 6)
	vb.add_child(rule)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	vb.add_child(grid)
	var reset := Button.new()
	reset.text = "CLEAR LOADOUT"
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.custom_minimum_size = Vector2(0, 30)
	reset.pressed.connect(_on_reset)
	grid.add_child(reset)
	_launch = Button.new()
	_launch.text = "LAUNCH"
	_launch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_launch.custom_minimum_size = Vector2(0, 30)
	_launch.pressed.connect(_on_launch)
	grid.add_child(_launch)
	return panel


## One selectable opponent card: name, pilot style + hull class, weapons, pilot description.
func _enemy_row(def: EnemyDef) -> ConsoleCard:
	var eid := def.id
	var card := ConsoleCard.new(UiStyle.HOSTILE)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_select_opponent(eid))
	card.tooltip_text = InfoText.enemy(def)
	_opp_cards[eid] = card
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)
	var n := UiStyle.body_label(def.display_name, 15, UiStyle.TEXT_STRONG)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(n)
	var tag := UiStyle.caps_label("", 10, UiStyle.ACCENT_TEXT)
	top.add_child(tag)
	_opp_tags[eid] = tag
	var pilot_name: String = def.pilot.display_name if def.pilot else "Pilot"
	vb.add_child(UiStyle.caps_label("%s  |  %s" % [pilot_name, def.hull.class_label]))
	vb.add_child(UiStyle.body_label(_weapon_summary(def), 12, UiStyle.TEXT))
	if def.pilot and def.pilot.description != "":
		var d := UiStyle.body_label(def.pilot.description, 11, UiStyle.TEXT_MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(d)
	for c in vb.find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return card


## "Railgun, Autocannon, Missiles" (+ " | or: ..." for loadout variants).
func _weapon_summary(def: EnemyDef) -> String:
	if def.randomized:
		return "Random weapons and abilities every battle"
	var lines: Array[String] = []
	for lo: Dictionary in [def.loadout] + def.loadout_variants:
		var names: Array[String] = []
		for hp: Dictionary in def.hull.hardpoints:
			var w := GameDB.get_weapon(String(lo.get(hp["id"], "")))
			if w and not names.has(w.display_name):
				names.append(w.display_name)
		lines.append(", ".join(names))
	return "  or  ".join(lines)


func _select_opponent(eid: String) -> void:
	_opponent = "" if _opponent == eid else eid
	_refresh_all()


# ------------------------------------------------------------------ state

func _selected_weapon(hid: String) -> String:
	var opt: OptionButton = _weapon_opts[hid]
	return String(_weapon_ids[hid][opt.selected])


func _on_weapon_changed(hid: String) -> void:
	var w := GameDB.get_weapon(_selected_weapon(hid))
	(_pd_buttons[hid] as Button).set_pressed_no_signal(w != null and w.pd_capable and w.pd_default)
	_refresh_all()


## Back to the blank slate: every mount empty.
func _on_reset() -> void:
	for hid: String in _weapon_opts:
		(_weapon_opts[hid] as OptionButton).select(0)
		(_pd_buttons[hid] as Button).set_pressed_no_signal(false)
	_refresh_all()


func _refresh_pd(hid: String) -> void:
	var w := GameDB.get_weapon(_selected_weapon(hid))
	var b: Button = _pd_buttons[hid]
	b.disabled = w == null or not w.pd_capable
	if b.disabled:
		b.set_pressed_no_signal(false)
		Tooltips.attach(b, Tooltips.compose("Point-defense mode.", [], [], ["This weapon cannot engage missiles" if w else "No weapon in this mount"]))
	else:
		if w.pd_variant:
			Tooltips.attach(b, Tooltips.compose("Point-defense mode.", ["Turns it into an %s launcher: fires at incoming missiles" % w.pd_variant.display_name.to_lower()], ["Off: it fires at the enemy ship"]))
		else:
			Tooltips.attach(b, Tooltips.compose("Point-defense mode.", ["Engages incoming missiles automatically"], ["Falls back to the locked target when no missiles fly"]))


func _refresh_all() -> void:
	var filled := 0
	for hid: String in _weapon_opts:
		var opt: OptionButton = _weapon_opts[hid]
		var w := GameDB.get_weapon(_selected_weapon(hid))
		if w:
			filled += 1
			opt.add_theme_color_override("font_color", UiStyle.TEXT)
			Tooltips.attach(opt, InfoText.weapon(w, int(_hp_sizes.get(hid, -1))))
		else:
			opt.add_theme_color_override("font_color", UiStyle.TEXT_FAINT)
			opt.tooltip_text = ""
		_refresh_pd(hid)
	for ai in _ability_opts.size():
		var opt := _ability_opts[ai]
		var aid := _ability_id(ai)
		if aid == "":
			opt.add_theme_color_override("font_color", UiStyle.TEXT_FAINT)
			opt.tooltip_text = ""
		else:
			opt.add_theme_color_override("font_color", UiStyle.TEXT)
			var d: Dictionary = Ability.DEFS[aid]
			Tooltips.attach(opt, Tooltips.compose(String(d["desc"]), d["pros"], ["Lasts %s s, cooldown %s s" % [InfoText._num(float(d["duration"])), InfoText._num(float(d["cooldown"]))]], d["cons"]))
	_hardpoint_section.set_count("FILLED %d / %d" % [filled, _weapon_opts.size()])
	for eid: String in _opp_cards:
		var on := eid == _opponent
		var card: ConsoleCard = _opp_cards[eid]
		card.stripe = UiStyle.ACCENT if on else UiStyle.HOSTILE
		card.queue_redraw()
		(_opp_tags[eid] as Label).text = "SELECTED" if on else ""
	var total := 1 if _opponent != "" else 0
	_ship_section.set_count(GameDB.get_enemy(_opponent).display_name.to_upper() if _opponent != "" else "NONE")
	if _viewer:
		var pd := {}
		for hid: String in _pd_buttons:
			pd[hid] = (_pd_buttons[hid] as Button).button_pressed
		_viewer.pd_modes = pd
		_viewer.set_loadout(_current_loadout())
	_launch.disabled = total == 0
	if total == 0:
		Tooltips.attach(_launch, Tooltips.compose("Start the duel.", [], [], ["Pick an opponent first"]))
	else:
		var cons: Array = []
		if filled == 0:
			cons.append("No weapons fitted")
		Tooltips.attach(_launch, Tooltips.compose("Start the duel.", [], ["Against %s, %d of %d mounts filled" % [GameDB.get_enemy(_opponent).display_name, filled, _weapon_opts.size()]], cons))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		back_requested.emit(_current_config())


func _on_launch() -> void:
	launch_requested.emit(_current_config())


func _current_config() -> Dictionary:
	var loadout := {}
	var pd := {}
	for hid: String in _weapon_opts:
		var wid := _selected_weapon(hid)
		if wid != "":
			loadout[hid] = wid
		var b: Button = _pd_buttons[hid]
		if not b.disabled:
			pd[hid] = b.button_pressed
	var enemies := {}
	if _opponent != "":
		enemies[_opponent] = 1
	return {"hull": config.get("hull", "harrow"), "loadout": loadout, "pd_modes": pd,
		"enemies": enemies, "abilities": _current_abilities(), "modules": _current_modules()}
