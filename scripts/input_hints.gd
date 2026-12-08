extends RefCounted
## Turns the project's Input Map into text for on-screen prompts, for example "A / D  or  Left Stick".
## It reads the real bindings of each action, so the prompts stay correct if you rebind keys or buttons.
## Controller buttons are named like an Xbox pad (A, B, X, Y...), or like a PlayStation pad
## (Cross, Circle, Square, Triangle...) when a PlayStation controller is connected.

const XBOX_BUTTONS := {
	0: "A", 1: "B", 2: "X", 3: "Y", 4: "Back", 6: "Start", 7: "L-Stick Click", 8: "R-Stick Click",
	9: "LB", 10: "RB", 11: "D-Pad Up", 12: "D-Pad Down", 13: "D-Pad Left", 14: "D-Pad Right",
}
const PLAYSTATION_BUTTONS := {
	0: "Cross", 1: "Circle", 2: "Square", 3: "Triangle", 4: "Select", 6: "Start", 7: "L3", 8: "R3",
	9: "L1", 10: "R1", 11: "D-Pad Up", 12: "D-Pad Down", 13: "D-Pad Left", 14: "D-Pad Right",
}


# The keyboard/mouse hint AND the controller hint, e.g. "A / D  or  Left Stick".
# ignore_axes: stick axes that should not be mentioned (e.g. the up/down axis when talking about moving sideways).
static func both(actions: Array, ignore_axes: Array = []) -> String:
	var keys := labels(actions, false, ignore_axes)
	var pad := labels(actions, true, ignore_axes)
	if pad == "":
		return keys
	if keys == "":
		return pad
	return keys + "  or  " + pad


# All the different keys (or all the different controller inputs) that trigger these actions, e.g. "A / D"
static func labels(actions: Array, gamepad: bool, ignore_axes: Array = []) -> String:
	var found : Array[String] = []
	for action in actions:
		for event in InputMap.action_get_events(action):
			var text := _event_text(event, gamepad, ignore_axes)
			if text != "" and not found.has(text):
				found.append(text)
	return " / ".join(PackedStringArray(found))


static func _event_text(event: InputEvent, gamepad: bool, ignore_axes: Array) -> String:
	if not gamepad:
		if event is InputEventKey:
			var key_event := event as InputEventKey
			var code : Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
			return OS.get_keycode_string(code).to_upper()
		if event is InputEventMouseButton:
			match (event as InputEventMouseButton).button_index:
				MOUSE_BUTTON_LEFT:
					return "Click"
				MOUSE_BUTTON_RIGHT:
					return "Right Click"
				MOUSE_BUTTON_MIDDLE:
					return "Middle Click"
		return ""

	if event is InputEventJoypadButton:
		var index := (event as InputEventJoypadButton).button_index
		var names := PLAYSTATION_BUTTONS if _is_playstation() else XBOX_BUTTONS
		var button_name : String = names.get(index, "Button " + str(index))
		return button_name + " Button" if index <= 3 else button_name   # "A Button" (so it isn't mistaken for the A key)

	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if motion.axis in ignore_axes:
			return ""
		match motion.axis:
			JOY_AXIS_LEFT_X:
				return "Left Stick"
			JOY_AXIS_LEFT_Y:
				return "Left Stick Up" if motion.axis_value < 0.0 else "Left Stick Down"
			JOY_AXIS_RIGHT_X:
				return "Right Stick"
			JOY_AXIS_RIGHT_Y:
				return "Right Stick Up" if motion.axis_value < 0.0 else "Right Stick Down"
			JOY_AXIS_TRIGGER_LEFT:
				return "L2" if _is_playstation() else "LT"
			JOY_AXIS_TRIGGER_RIGHT:
				return "R2" if _is_playstation() else "RT"
	return ""


static func _is_playstation() -> bool:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return false
	var joy_name := Input.get_joy_name(pads[0]).to_lower()
	for hint in ["ps3", "ps4", "ps5", "playstation", "dualshock", "dualsense", "sony"]:
		if joy_name.contains(hint):
			return true
	return false
