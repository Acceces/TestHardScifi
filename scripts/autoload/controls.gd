extends Node
## Registers every input action in code so bindings live in one readable place.
## Fire groups carry their own key bindings (FireGroup.fire_key / faw_key); `apply_groups`
## copies them onto the per-slot actions group_fire_N / group_faw_N that input code reads.
## docs/controls.md mirrors this table — keep them in sync.

## Action slots for fire groups (FireGroup.MAX groups).
const GROUP_COUNT := 6

const KEYS := {
	"main_drive": [KEY_SHIFT],
	"thrust_forward": [KEY_W],
	"thrust_back": [KEY_S],
	"thrust_left": [KEY_A],
	"thrust_right": [KEY_D],
	"thrust_up": [KEY_E],
	"thrust_down": [KEY_Q],
	"cycle_target": [KEY_T],
	"match_velocity": [KEY_SPACE],
	"hold_retro": [KEY_R],
	"marker_mode": [KEY_ALT],
	"camera_mode": [KEY_C],
	"watch_replay": [KEY_R],
	"replay_pause": [KEY_SPACE],
	"replay_faster": [KEY_RIGHT],
	"replay_slower": [KEY_LEFT],
	"replay_focus": [KEY_TAB],
	"replay_restart": [KEY_BACKSPACE],
	"replay_freecam": [KEY_F],
	"ability_1": [KEY_1],
	"ability_2": [KEY_2],
	"ability_3": [KEY_3],
	"pause": [KEY_ESCAPE],
	"confirm": [KEY_ENTER, KEY_KP_ENTER],
	"help": [KEY_F1],
}

const MOUSE := {
	"nose_track": [MOUSE_BUTTON_MIDDLE],
	"missile_hold": [MOUSE_BUTTON_RIGHT],
	"zoom_in": [MOUSE_BUTTON_WHEEL_UP],
	"zoom_out": [MOUSE_BUTTON_WHEEL_DOWN],
}

## Compact names for keys whose OS names are long words.
const SHORT_KEYS := {
	KEY_MINUS: "-", KEY_EQUAL: "=", KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_SEMICOLON: ";",
	KEY_APOSTROPHE: "'", KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/", KEY_BACKSLASH: "\\",
	KEY_QUOTELEFT: "`", KEY_SPACE: "SPC", KEY_SHIFT: "SHFT", KEY_CTRL: "CTRL", KEY_CAPSLOCK: "CAPS",
	KEY_BACKSPACE: "BKSP", KEY_INSERT: "INS", KEY_DELETE: "DEL", KEY_PAGEUP: "PGUP", KEY_PAGEDOWN: "PGDN",
}

const LABELS := {
	"main_drive": "Main drive", "thrust_forward": "RCS forward", "thrust_back": "RCS back",
	"thrust_left": "RCS left", "thrust_right": "RCS right", "thrust_up": "RCS up", "thrust_down": "RCS down", "nose_track": "Nose tracking", "cycle_target": "Next target", "match_velocity": "Match velocity",
	"hold_retro": "Hold retrograde",
	"marker_mode": "Look around (FREE)", "camera_mode": "Camera mode", "watch_replay": "Watch replay", "replay_pause": "Replay pause",
	"replay_faster": "Replay faster", "replay_slower": "Replay slower", "replay_focus": "Replay: next ship",
	"replay_restart": "Replay: restart", "replay_freecam": "Replay: free camera", "pause": "Pause", "confirm": "Confirm",
	"help": "Controls", "zoom_in": "Zoom in", "zoom_out": "Zoom out",
	"ability_1": "Ability 1", "ability_2": "Ability 2", "ability_3": "Ability 3", "missile_hold": "Hold / release missile salvos",
}


func _ready() -> void:
	for action: String in KEYS:
		_ensure(action)
		for code in KEYS[action]:
			InputMap.action_add_event(action, _key_event(code))
	for action: String in MOUSE:
		_ensure(action)
		for button in MOUSE[action]:
			InputMap.action_add_event(action, _mouse_event(button))
	for i in GROUP_COUNT:
		_ensure(fire_action(i))
		_ensure(faw_action(i))


# ------------------------------------------------------------------ group bindings

## Copies each group's keys onto its slot actions; slots without a group are cleared.
func apply_groups(groups: Array) -> void:
	for i in GROUP_COUNT:
		InputMap.action_erase_events(fire_action(i))
		InputMap.action_erase_events(faw_action(i))
		if i >= groups.size():
			continue
		var g: FireGroup = groups[i]
		var fe := event_from_dict(g.fire_key)
		if fe:
			InputMap.action_add_event(fire_action(i), fe)
		var we := event_from_dict(g.faw_key)
		if we:
			InputMap.action_add_event(faw_action(i), we)


## The fixed (non-group) action already using this input, or "".
func fixed_action_using(ev: InputEvent) -> String:
	for action in InputMap.get_actions():
		var a := String(action)
		if a.begins_with("ui_") or a.begins_with("group_"):
			continue
		for e in InputMap.action_get_events(a):
			if _same(e, ev):
				return a
	return ""


func label(action: String) -> String:
	return String(LABELS.get(action, action.capitalize()))


## Short text for a stored binding ({} = unbound -> "").
static func key_text(d: Dictionary) -> String:
	var ev := event_from_dict(d)
	return event_text(ev) if ev else ""


static func event_to_dict(ev: InputEvent) -> Dictionary:
	if ev is InputEventMouseButton:
		return {"mouse": (ev as InputEventMouseButton).button_index}
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return {"key": int(code)} if code != KEY_NONE else {}
	return {}


static func event_from_dict(d: Dictionary) -> InputEvent:
	if d.has("mouse"):
		return _mouse_event(int(d["mouse"]))
	if d.has("key"):
		return _key_event(int(d["key"]))
	return null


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


static func _same(a: InputEvent, b: InputEvent) -> bool:
	return not event_to_dict(a).is_empty() and event_to_dict(a) == event_to_dict(b)


static func fire_action(group: int) -> String:
	return "group_fire_%d" % (group + 1)


static func faw_action(group: int) -> String:
	return "group_faw_%d" % (group + 1)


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
