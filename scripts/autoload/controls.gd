extends Node
## Registers every input action in code so bindings live in one readable place.
## docs/controls.md mirrors this table — keep them in sync.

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
	"fire_3": [KEY_R],
	"fire_4": [KEY_F],
	"faw_1": [KEY_6],
	"faw_2": [KEY_7],
	"faw_3": [KEY_8],
	"faw_4": [KEY_9],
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
	"fire_1": [MOUSE_BUTTON_LEFT],
	"fire_2": [MOUSE_BUTTON_RIGHT],
	"zoom_in": [MOUSE_BUTTON_WHEEL_UP],
	"zoom_out": [MOUSE_BUTTON_WHEEL_DOWN],
}


func _ready() -> void:
	for action: String in KEYS:
		_ensure(action)
		for code in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(action, ev)
	for action: String in MOUSE:
		_ensure(action)
		for button in MOUSE[action]:
			var ev := InputEventMouseButton.new()
			ev.button_index = button
			InputMap.action_add_event(action, ev)


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
