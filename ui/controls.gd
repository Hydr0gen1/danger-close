extends Node
## Autoload "Controls": registers the default key bindings as input
## actions, so every script reads actions, never raw keys, and bindings
## can be changed later in one place.

const KEYS := {
	"lase": [KEY_F],
	"radio_panel": [KEY_R],
	"map_board": [KEY_M],
	"wave_off": [KEY_X],
	"readback_good": [KEY_G],
	"line_clear": [KEY_C],
	"flag_line_2": [KEY_2],
	"flag_line_3": [KEY_3],
	"flag_line_4": [KEY_4],
	"time_scale": [KEY_T],
	"pause": [KEY_P],
	"help": [KEY_F1],
	"end_shift": [KEY_F10],
	"debug_overlay": [KEY_F3],
}
const MOUSE := {
	"optic": [MOUSE_BUTTON_RIGHT],
	"optic_zoom_in": [MOUSE_BUTTON_WHEEL_UP],
	"optic_zoom_out": [MOUSE_BUTTON_WHEEL_DOWN],
}


func _enter_tree() -> void:
	for action in KEYS:
		_ensure(action)
		for key in KEYS[action]:
			var ev := InputEventKey.new()
			ev.keycode = key
			InputMap.action_add_event(action, ev)
	for action in MOUSE:
		_ensure(action)
		for button in MOUSE[action]:
			var ev := InputEventMouseButton.new()
			ev.button_index = button
			InputMap.action_add_event(action, ev)


func _ensure(action: String) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action)
