class_name SkirmishMenu
extends Control
## Temporary combat test bench (until the map layer exists): pick the loadout for each
## hardpoint, PD modes, and the enemy group, then launch a battle. Layout (re-designed
## 2026-12-06): the ship viewer is the centrepiece stage; specification + hardpoints on the
## left, opposition + launch on the right, weapon groups in a strip under the stage.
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
var _ribbon: Control
var _launch: Button
var _groups: Array[FireGroup] = []
var _group_editor: GroupEditor
var _viewer: ShipViewer
var _picker: PopupMenu
var _picker_hid := ""
var _cards: Dictionary = {}        # hardpoint id -> ConsoleCard
var _hp_sizes: Dictionary = {}     # hardpoint id -> WeaponDef.Size index
var _groups_panel: ConsolePanel
## Ability slots (docs/abilities.md): slot index -> OptionButton; option index -> ability id.
var _ability_opts: Array[OptionButton] = []
var _ability_ids: Array = [""]


## Blank slate: nothing fitted, no groups filled, no enemies (the starting menu state).
static func default_config() -> Dictionary:
	return {"hull": "harrow", "loadout": {}, "pd_modes": {}, "groups": FireGroup.list_to_dicts(FireGroup.list_from_dicts([])), "enemies": {},
		"abilities": Ability.DEFAULT_LOADOUT.duplicate()}


## The hull's default loadout in a duel against the Rival, for --autostart tests.
static func test_config() -> Dictionary:
	var hull := GameDB.get_hull("harrow")
	return {"hull": "harrow", "loadout": hull.default_loadout.duplicate(), "pd_modes": default_pd(hull, hull.default_loadout),
		"groups": FireGroup.defaults(hull, hull.default_loadout), "enemies": {"rival": 1}, "abilities": Ability.DEFAULT_LOADOUT.duplicate()}


static func default_pd(hull: HullDef, loadout: Dictionary) -> Dictionary:
	var pd := {}
	for hp: Dictionary in hull.hardpoints:
		var w := GameDB.get_weapon(String(loadout.get(hp["id"], "")))
		if w and w.pd_capable:
			pd[hp["id"]] = w.pd_default
	return pd


func _ready() -> void:
	theme = UiStyle.theme()
	# Parent is a plain Node, so anchors have nothing to stretch against: size to the viewport.
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func() -> void: size = get_viewport_rect().size)
	_hull = GameDB.get_hull(String(config.get("hull", "harrow")))
	for eid: String in (config.get("enemies", {}) as Dictionary):
		if int(config["enemies"][eid]) > 0 and GameDB.get_enemy(eid) != null:
			_opponent = eid
			break
	_groups = FireGroup.list_from_dicts(config.get("groups", []))

	var bg := ColorRect.new()
	bg.color = UiStyle.BACKGROUND
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_ribbon = Control.new()
	_ribbon.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_ribbon.custom_minimum_size = Vector2(0, UiStyle.HEADER_HEIGHT)
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.draw.connect(_draw_ribbon)
	add_child(_ribbon)
	var back := Button.new()
	back.text = "<  MAIN MENU  (ESC)"
	back.flat = true
	back.add_theme_font_override("font", UiStyle.caps_font())
	back.add_theme_font_size_override("font_size", 10)
	back.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	back.add_theme_color_override("font_hover_color", UiStyle.ACCENT_TEXT)
	back.add_theme_color_override("font_pressed_color", UiStyle.ACCENT_TEXT)
	back.add_theme_color_override("font_focus_color", UiStyle.TEXT_MUTED)
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.position = Vector2(314, 0)
	back.size = Vector2(170, UiStyle.HEADER_HEIGHT - 4)
	back.focus_mode = Control.FOCUS_NONE
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back.pressed.connect(func() -> void: back_requested.emit(_current_config()))
	add_child(back)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.offset_top = UiStyle.HEADER_HEIGHT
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
	_groups_panel = _build_groups_panel()
	middle.add_child(_groups_panel)
	var right := _build_opposition_panel()
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	_refresh_all()
	_reserve_group_rows.call_deferred()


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
	if Ship.UNLIMITED_PROPELLANT:
		_field(grid, "Propellant", "Unlimited", Tooltips.compose("Delta-v budget is switched off for now.", [], ["Normal budget: %s m/s per battle" % UiStyle.fmt_int(h.propellant_dv)]))
	else:
		_field(grid, "Propellant", "%s m/s" % UiStyle.fmt_int(h.propellant_dv), Tooltips.compose("Delta-v budget for one battle.", [], ["The main drive spends it"]))
	_field(grid, "Main drive", "%s m/s²" % UiStyle.fmt_int(h.main_accel), Tooltips.compose("Thrust along the nose only, while lit.", [], ["Heat %s per second of burn" % UiStyle.fmt_int(h.drive_heat_per_second)]))
	_field(grid, "RCS", "%s m/s²" % UiStyle.fmt_int(h.rcs_accel), Tooltips.compose("Translation thrusters in any direction.", [], ["W A S D, E up, Q down", "Adds to the main drive"]))
	_field(grid, "Turn accel", "%s°/s²" % UiStyle.fmt_int(h.turn_accel), Tooltips.compose("How fast the hull starts and stops a turn.", [], ["To change course, turn the nose and burn"]))
	_field(grid, "Turn rate", "%s°/s" % UiStyle.fmt_int(h.max_turn_rate), Tooltips.compose("Fastest rotation of the hull.", [], ["Angular acceleration %s°/s²" % UiStyle.fmt_int(h.turn_accel)]))
	_field(grid, "Radiators", "%s/s" % UiStyle.fmt_int(h.heat_dissipation), Tooltips.compose("Heat shed every second.", [], ["Weapons and the main drive add heat"]))
	_field(grid, "Heat sink", UiStyle.fmt_int(h.heat_capacity), Tooltips.compose("Heat stored before weapons shut down.", [], ["Radiators shed %s per second" % UiStyle.fmt_int(h.heat_dissipation)], ["Overheat locks weapons until 40%"]))

	_hardpoint_section = ConsoleSection.new("Hardpoints")
	vb.add_child(_hardpoint_section)
	var loadout: Dictionary = config.get("loadout", {})
	var pd_modes: Dictionary = config.get("pd_modes", {})
	for hp: Dictionary in h.hardpoints:
		vb.add_child(_hardpoint_row(hp, String(loadout.get(hp["id"], "")), bool(pd_modes.get(hp["id"], false))))

	var ab_section := ConsoleSection.new("Abilities")
	ab_section.set_count("KEYS 1-%d" % Ability.SLOTS)
	vb.add_child(ab_section)
	var fitted: Array = config.get("abilities", Ability.DEFAULT_LOADOUT)
	for i in Ability.SLOTS:
		vb.add_child(_ability_row(i, String(fitted[i]) if i < fitted.size() else ""))
	return panel


## One ability slot: its key and a picker. docs/abilities.md.
func _ability_row(slot: int, ability_id: String) -> ConsoleCard:
	var card := ConsoleCard.new(UiStyle.ACCENT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var key := UiStyle.caps_label("SLOT  %d" % (slot + 1), 11, UiStyle.TEXT_STRONG, false)
	key.custom_minimum_size = Vector2(96, 0)
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Tooltips.attach(key, Tooltips.compose("In-battle ability slot.", [], ["Key %d activates it" % (slot + 1), "Each ability has a cooldown"]))
	row.add_child(key)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.fit_to_longest_item = false
	UiStyle.style_dropdown(opt)
	if _ability_ids.size() == 1:
		for aid: String in Ability.DEFS:
			_ability_ids.append(aid)
	opt.add_item("Empty slot")
	for i in range(1, _ability_ids.size()):
		opt.add_item(String(Ability.DEFS[_ability_ids[i]]["name"]))
	opt.select(maxi(_ability_ids.find(ability_id), 0))
	opt.item_selected.connect(func(_i: int) -> void: _refresh_all())
	row.add_child(opt)
	_ability_opts.append(opt)
	return card


func _current_abilities() -> Array:
	var out: Array = []
	for opt in _ability_opts:
		out.append(String(_ability_ids[opt.selected]))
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


# ------------------------------------------------------------------ groups panel

func _build_groups_panel() -> ConsolePanel:
	var panel := ConsolePanel.new("Weapon groups", "UP TO %d" % FireGroup.MAX)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	var desc := UiStyle.body_label("Weapons fire on their own; the railgun fires from its group (LMB by default). Groups can also force-fire any mount. Also editable from the pause menu.", 12, UiStyle.TEXT_MUTED)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)
	vb.add_child(ConsoleSection.new("Groups"))
	_group_editor = GroupEditor.new()
	_group_editor.setup(_groups, _mount_list())
	vb.add_child(_group_editor)
	return panel


## Fix the groups panel at the height it needs for FireGroup.MAX rows, so adding or removing
## groups never resizes the ship stage above it (user request 2026-12-06). Measured from a
## real row once the layout has settled.
func _reserve_group_rows() -> void:
	await get_tree().process_frame
	if _group_editor.get_child_count() < 2:
		return
	var row_h := (_group_editor.get_child(1) as Control).size.y + float(_group_editor.get_theme_constant("separation"))
	var base := _groups_panel.get_combined_minimum_size().y - row_h * _groups.size()
	_groups_panel.custom_minimum_size.y = ceilf(base + row_h * FireGroup.MAX)


## One entry per hardpoint for the group editor's columns.
func _mount_list() -> Array:
	var out: Array = []
	for hp: Dictionary in _hull.hardpoints:
		var hid := String(hp["id"])
		var w: WeaponDef = null
		if _weapon_opts.has(hid):
			w = GameDB.get_weapon(_selected_weapon(hid))
		else:
			w = GameDB.get_weapon(String((config.get("loadout", {}) as Dictionary).get(hid, "")))
		out.append({"id": hid, "weapon": w.display_name if w else ""})
	return out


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


## "Railgun, Guided Missiles, Flak Cannon" (+ " | or: ..." for loadout variants).
func _weapon_summary(def: EnemyDef) -> String:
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
	_auto_group(hid, w)
	if _group_editor:
		_group_editor.set_mounts(_mount_list())
	_refresh_all()


## A newly fitted manual weapon (the railgun) in no group joins the first group, so binding one
## key is enough to fire it; every other weapon fires on its own (auto-fire). Removing a weapon
## leaves the groups alone.
func _auto_group(hid: String, w: WeaponDef) -> void:
	if w == null or w.charge_time <= 0.0:
		return
	for g in _groups:
		if g.has_member(hid):
			return
	_groups[0].members.append(hid)



## Back to the blank slate: every mount empty.
func _on_reset() -> void:
	for hid: String in _weapon_opts:
		(_weapon_opts[hid] as OptionButton).select(0)
		(_pd_buttons[hid] as Button).set_pressed_no_signal(false)
	_group_editor.set_mounts(_mount_list())
	_refresh_all()


func _refresh_pd(hid: String) -> void:
	var w := GameDB.get_weapon(_selected_weapon(hid))
	var b: Button = _pd_buttons[hid]
	b.disabled = w == null or not w.pd_capable
	if b.disabled:
		b.set_pressed_no_signal(false)
		Tooltips.attach(b, Tooltips.compose("Point-defense mode.", [], [], ["This weapon cannot engage missiles" if w else "No weapon in this mount"]))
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
	for opt in _ability_opts:
		var aid := String(_ability_ids[opt.selected])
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
	_ribbon.queue_redraw()


func _draw_ribbon() -> void:
	var r := _ribbon
	var w := r.size.x
	r.draw_rect(Rect2(0, 0, w, UiStyle.HEADER_HEIGHT), UiStyle.RIBBON, true)
	r.draw_rect(Rect2(0, UiStyle.HEADER_HEIGHT - 1.0, w, 1.0), UiStyle.FRAME, true)
	UiStyle.draw_title(r, Vector2(14, 20), "TestHardScifi")
	var x := 14.0 + UiStyle.caps_font().get_string_size("TESTHARDSCIFI", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14.0
	UiStyle.draw_vbar(r, x, 8, 14)
	UiStyle.draw_label(r, Vector2(x + 14.0, 19), "Duel test bench")
	UiStyle.draw_vbar(r, 306.0, 8, 14)
	var opp := GameDB.get_enemy(_opponent).display_name if _opponent != "" else "None"
	UiStyle.draw_readouts_right(r, w - 14.0, 19, [["Hull", _hull.display_name], ["Opponent", opp]])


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
		"groups": FireGroup.list_to_dicts(_groups), "enemies": enemies, "abilities": _current_abilities()}
