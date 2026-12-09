extends Node
## Registers every input action in code so bindings live in one readable place.
## docs/controls.md mirrors this table — keep them in sync.
## The ability keys can be rebound by the player (2026-12-09, loadout menu): REBINDABLE, saved
## to SAVE_PATH and applied over these defaults at start.

signal bindings_changed

const SAVE_PATH := "user://controls.cfg"
## Actions the player may rebind.
const REBINDABLE := ["ability_1", "ability_2", "ability_3"]

const KEYS := {
	"main_drive": [KEY_SHIFT],
	"thrust_forward": [KEY_W],
	"thrust_back": [KEY_S],
	"thrust_left": [KEY_A],
	"thrust_right": [KEY_D],
	"thrust_up": [KEY_E],
	"thrust_down": [KEY_Q],
	"cycle_target": [KEY_T],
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
	"replay_tech": [KEY_V],
	"ability_1": [KEY_1],
	"ability_2": [KEY_2],
	"ability_3": [KEY_3],
	"pause": [KEY_ESCAPE],
	"confirm": [KEY_ENTER, KEY_KP_ENTER],
	"help": [KEY_F1],
	"post_fx": [KEY_F2],
}

const MOUSE := {
	"nose_track": [MOUSE_BUTTON_LEFT],
	"match_velocity": [MOUSE_BUTTON_RIGHT],
	"zoom_in": [MOUSE_BUTTON_WHEEL_UP],
	"zoom_out": [MOUSE_BUTTON_WHEEL_DOWN],
}

## Compact names for keys whose OS names are long words.
const SHORT_KEYS := {
	KEY_MINUS: "-", KEY_EQUAL: "=", KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_SEMICOLON: ";",
	KEY_APOSTROPHE: "'", KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/", KEY_BACKSLASH: "\\",
	KEY_QUOTELEFT: "`", KEY_SPACE: "SPC", KEY_ESCAPE: "ESC", KEY_SHIFT: "SHFT", KEY_CTRL: "CTRL", KEY_CAPSLOCK: "CAPS",
	KEY_BACKSPACE: "BKSP", KEY_INSERT: "INS", KEY_DELETE: "DEL", KEY_PAGEUP: "PGUP", KEY_PAGEDOWN: "PGDN",
}

const LABELS := {
	"main_drive": "Main drive", "thrust_forward": "RCS forward", "thrust_back": "RCS back",
	"thrust_left": "RCS left", "thrust_right": "RCS right", "thrust_up": "RCS up", "thrust_down": "RCS down", "nose_track": "Face target / charge railgun", "cycle_target": "Next target", "match_velocity": "Match velocity",
	"hold_retro": "Hold retrograde",
	"marker_mode": "Look around (FREE)", "camera_mode": "Camera mode", "watch_replay": "Watch replay", "replay_pause": "Replay pause",
	"replay_faster": "Replay: fast-forward (hold)", "replay_slower": "Replay: rewind (hold)", "replay_focus": "Replay: next ship",
	"replay_restart": "Replay: restart", "replay_freecam": "Replay: free camera", "replay_tech": "Replay: technical mode", "pause": "Pause", "confirm": "Confirm",
	"help": "Controls", "post_fx": "Post-processing preset (experiment)", "zoom_in": "Zoom in", "zoom_out": "Zoom out",
	"ability_1": "Ability 1", "ability_2": "Ability 2", "ability_3": "Ability 3",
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
	_load()


## The first binding of `action` as short text ("1", "F", "M4"), "" if unbound.
func action_text(action: String) -> String:
	var evs := InputMap.action_get_events(action)
	return event_text(evs[0]) if not evs.is_empty() else ""


## Rebind `action` to `ev`. Rebindable actions may share a key (2026-12-09, user: several
## abilities on one key fire together); a key any other action uses is refused. Returns "" when
## bound, else the label of the action in the way.
func bind(action: String, ev: InputEvent) -> String:
	var want := event_to_dict(ev)
	if want.is_empty():
		return "?"
	for other: String in InputMap.get_actions():
		if other == action or other.begins_with("ui_") or REBINDABLE.has(other):
			continue
		for e in InputMap.action_get_events(other):
			if event_to_dict(e) == want:
				return label(other)
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, event_from_dict(want))
	_save()
	bindings_changed.emit()
	return ""


## Back to the default key(s) for one rebindable action.
func reset(action: String) -> void:
	var codes: Array = KEYS.get(action, [])
	InputMap.action_erase_events(action)
	for code in codes:
		InputMap.action_add_event(action, _key_event(code))
	_save()
	bindings_changed.emit()


func _save() -> void:
	var cfg := ConfigFile.new()
	for action: String in REBINDABLE:
		var evs: Array = []
		for e in InputMap.action_get_events(action):
			evs.append(event_to_dict(e))
		cfg.set_value("keys", action, evs)
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for action: String in REBINDABLE:
		var evs: Variant = cfg.get_value("keys", action, null)
		if not evs is Array or (evs as Array).is_empty():
			continue
		InputMap.action_erase_events(action)
		for d: Variant in evs:
			if d is Dictionary:
				var ev := event_from_dict(d)
				if ev:
					InputMap.action_add_event(action, ev)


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
