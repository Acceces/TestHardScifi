extends Node
## Registers every input action in code so bindings live in one readable place, and
## handles rebinding the weapon-group keys (saved to user://settings.cfg).
## docs/controls.md mirrors this table — keep them in sync.

const SETTINGS_PATH := "user://settings.cfg"
const GROUP_COUNT := 6

const KEYS := {
	"thrust_forward": [KEY_W],
	"thrust_back": [KEY_S],
	"thrust_left": [KEY_A],
	"thrust_right": [KEY_D],
	"thrust_up": [KEY_SPACE],
	"thrust_down": [KEY_CTRL],
	"boost": [KEY_SHIFT],
	"quick_boost": [KEY_V],
	"roll_left": [KEY_Q],
	"roll_right": [KEY_E],
	"nose_to_target": [KEY_C],
	"flight_assist": [KEY_Z],
	"cycle_target": [KEY_TAB],
	"marker_mode": [KEY_ALT],
	"aim_preset_1": [KEY_1],
	"aim_preset_2": [KEY_2],
	"aim_preset_3": [KEY_3],
	"aim_preset_4": [KEY_4],
	"aim_preset_5": [KEY_5],
	"pd_toggle": [KEY_B],
	"pause": [KEY_ESCAPE],
	"confirm": [KEY_ENTER, KEY_KP_ENTER],
	"help": [KEY_F1],
}

const MOUSE := {
	"zoom_in": [MOUSE_BUTTON_WHEEL_UP],
	"zoom_out": [MOUSE_BUTTON_WHEEL_DOWN],
}

## Default fire keys for groups 1-6: [is_mouse, code].
const GROUP_FIRE_DEFAULTS := [[true, MOUSE_BUTTON_LEFT], [true, MOUSE_BUTTON_RIGHT], [false, KEY_R], [false, KEY_F], [false, KEY_G], [false, KEY_X]]
## Default fire-at-will toggle keys for groups 1-6.
const GROUP_FAW_DEFAULTS := [KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS]

## Compact names for keys whose OS names are long words.
const SHORT_KEYS := {
	KEY_MINUS: "-", KEY_EQUAL: "=", KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_SEMICOLON: ";",
	KEY_APOSTROPHE: "'", KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/", KEY_BACKSLASH: "\\",
	KEY_QUOTELEFT: "`", KEY_SPACE: "SPC", KEY_SHIFT: "SHFT", KEY_CTRL: "CTRL", KEY_CAPSLOCK: "CAPS",
	KEY_BACKSPACE: "BKSP", KEY_INSERT: "INS", KEY_DELETE: "DEL", KEY_PAGEUP: "PGUP", KEY_PAGEDOWN: "PGDN",
}

const LABELS := {
	"thrust_forward": "Thrust toward target", "thrust_back": "Thrust away", "thrust_left": "Strafe left",
	"thrust_right": "Strafe right", "thrust_up": "Strafe up", "thrust_down": "Strafe down",
	"boost": "Boost", "quick_boost": "Quick boost", "roll_left": "Roll left", "roll_right": "Roll right",
	"nose_to_target": "Nose to target", "flight_assist": "Flight assist", "cycle_target": "Next target",
	"marker_mode": "Aim point drag", "pd_toggle": "Point defense", "pause": "Pause", "confirm": "Confirm",
	"help": "Controls", "zoom_in": "Zoom in", "zoom_out": "Zoom out",
}


static func fire_action(group: int) -> String:
	return "group_fire_%d" % (group + 1)


static func faw_action(group: int) -> String:
	return "group_faw_%d" % (group + 1)


func _ready() -> void:
	for action: String in KEYS:
		_ensure(action)
		for code in KEYS[action]:
			InputMap.action_add_event(action, _key_event(code))
	for action: String in MOUSE:
		_ensure(action)
		for button in MOUSE[action]:
			InputMap.action_add_event(action, _mouse_event(button))
	_apply_group_defaults()
	_load_overrides()


# ------------------------------------------------------------------ rebinding

func rebindable_actions() -> Array[String]:
	var out: Array[String] = []
	for i in GROUP_COUNT:
		out.append(fire_action(i))
		out.append(faw_action(i))
	return out


func label(action: String) -> String:
	if action.begins_with("group_fire_"):
		return "Fire group %s" % action.trim_prefix("group_fire_")
	if action.begins_with("group_faw_"):
		return "Fire at will, group %s" % action.trim_prefix("group_faw_")
	if action.begins_with("aim_preset_"):
		return "Aim preset %s" % action.trim_prefix("aim_preset_")
	return String(LABELS.get(action, action.capitalize()))


## Short text for an action's first binding ("LMB", "R", "6").
func binding_text(action: String) -> String:
	var events := InputMap.action_get_events(action)
	return event_text(events[0]) if not events.is_empty() else "--"


static func event_text(ev: InputEvent) -> String:
	if ev is InputEventMouseButton:
		match (ev as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT: return "LMB"
			MOUSE_BUTTON_RIGHT: return "RMB"
			MOUSE_BUTTON_MIDDLE: return "MMB"
			MOUSE_BUTTON_XBUTTON1: return "M4"
			MOUSE_BUTTON_XBUTTON2: return "M5"
			_: return "M%d" % (ev as InputEventMouseButton).button_index
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return String(SHORT_KEYS.get(code, OS.get_keycode_string(code)))
	return "?"


## Whether an event can be captured as a new binding.
static func capturable(ev: InputEvent) -> bool:
	if ev is InputEventKey:
		return ev.is_pressed() and not ev.is_echo()
	if ev is InputEventMouseButton:
		var b := (ev as InputEventMouseButton).button_index
		return ev.is_pressed() and b != MOUSE_BUTTON_WHEEL_UP and b != MOUSE_BUTTON_WHEEL_DOWN \
			and b != MOUSE_BUTTON_WHEEL_LEFT and b != MOUSE_BUTTON_WHEEL_RIGHT
	return false


## Binds `ev` to a group action. If another group action had it, the two swap keys.
## Returns "" on success, or why it was refused.
func rebind(action: String, ev: InputEvent) -> String:
	var clean := _clean(ev)
	if clean == null:
		return "That input cannot be bound"
	var other := _action_using(clean, action)
	if other != "" and not rebindable_actions().has(other):
		return "Already used by %s" % label(other)
	var old := InputMap.action_get_events(action)
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, clean)
	if other != "":
		InputMap.action_erase_events(other)
		for e in old:
			InputMap.action_add_event(other, e)
	_save_overrides()
	return ""


func reset_group_bindings() -> void:
	_apply_group_defaults()
	_save_overrides()


func _apply_group_defaults() -> void:
	for i in GROUP_COUNT:
		var fa := fire_action(i)
		_ensure(fa)
		InputMap.action_erase_events(fa)
		var d: Array = GROUP_FIRE_DEFAULTS[i]
		InputMap.action_add_event(fa, _mouse_event(d[1]) if d[0] else _key_event(d[1]))
		var wa := faw_action(i)
		_ensure(wa)
		InputMap.action_erase_events(wa)
		InputMap.action_add_event(wa, _key_event(GROUP_FAW_DEFAULTS[i]))


func _action_using(ev: InputEvent, except: String) -> String:
	for action in InputMap.get_actions():
		var a := String(action)
		if a == except or a.begins_with("ui_"):
			continue
		for e in InputMap.action_get_events(a):
			if _same(e, ev):
				return a
	return ""


static func _same(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return (a as InputEventMouseButton).button_index == (b as InputEventMouseButton).button_index
	if a is InputEventKey and b is InputEventKey:
		var ka := a as InputEventKey
		var kb := b as InputEventKey
		var ca: int = ka.physical_keycode if ka.physical_keycode != KEY_NONE else ka.keycode
		var cb: int = kb.physical_keycode if kb.physical_keycode != KEY_NONE else kb.keycode
		return ca == cb
	return false


static func _clean(ev: InputEvent) -> InputEvent:
	if ev is InputEventMouseButton:
		return _mouse_event((ev as InputEventMouseButton).button_index)
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return _key_event(code) if code != KEY_NONE else null
	return null


static func _key_event(code: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	return ev


static func _mouse_event(button: int) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	return ev


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)


# ------------------------------------------------------------------ persistence

func _save_overrides() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	for action in rebindable_actions():
		var list: Array = []
		for e in InputMap.action_get_events(action):
			if e is InputEventMouseButton:
				list.append({"mouse": (e as InputEventMouseButton).button_index})
			elif e is InputEventKey:
				list.append({"key": (e as InputEventKey).physical_keycode})
		cfg.set_value("bindings", action, list)
	cfg.save(SETTINGS_PATH)


func _load_overrides() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	for action in rebindable_actions():
		if not cfg.has_section_key("bindings", action):
			continue
		var list: Array = cfg.get_value("bindings", action, [])
		if list.is_empty():
			continue
		InputMap.action_erase_events(action)
		for d: Dictionary in list:
			if d.has("mouse"):
				InputMap.action_add_event(action, _mouse_event(int(d["mouse"])))
			elif d.has("key"):
				InputMap.action_add_event(action, _key_event(int(d["key"])))
