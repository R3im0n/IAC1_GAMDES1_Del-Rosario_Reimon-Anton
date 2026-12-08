extends CanvasLayer
## The pause menu. Esc (keyboard) or Select (controller) opens it while playing; the game is frozen while it is open.
## Works in every level.
##   Resume  - back to the game (Esc / Select / B on a controller do the same)
##   Music   - a slider for the music volume (drag it, or press left / right on it)
##   Exit    - back to the main menu

const MENU_SCENE := "res://scenes/main_menu.tscn"
const ScreenFade = preload("res://scripts/screen_fade.gd")

@onready var resume_button : Control = $Root/Center/Box/ResumeButton
@onready var exit_button : Control = $Root/Center/Box/ExitButton
@onready var music_slider : HSlider = $Root/Center/Box/MusicRow/MusicSlider
@onready var music_value : Label = $Root/Center/Box/MusicRow/MusicValue

var open := false
var leaving := false


func _ready() -> void:
	hide()
	resume_button.pressed.connect(resume)
	exit_button.pressed.connect(_on_exit_pressed)

	music_slider.min_value = 0.0
	music_slider.max_value = 1.0
	music_slider.step = 0.05
	music_slider.value_changed.connect(_on_music_changed)

	# Up / Down (D-pad or stick) go Resume -> Music -> Exit, and wrap around
	resume_button.focus_neighbor_top = resume_button.get_path_to(exit_button)
	exit_button.focus_neighbor_bottom = exit_button.get_path_to(resume_button)


func _input(event: InputEvent) -> void:
	if leaving:
		return

	if open:
		# the pause key again, or B / Esc, closes the menu
		if _is_pause_event(event) or event.is_action_pressed("ui_cancel"):
			resume()
			get_viewport().set_input_as_handled()
		# the controller's A button presses the selected button (checked directly, like in the main menu)
		elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
			var focused := get_viewport().gui_get_focus_owner()
			if focused and focused.has_method("press"):
				focused.call("press")
			get_viewport().set_input_as_handled()
		return

	if _is_pause_event(event) and can_pause():
		pause()
		get_viewport().set_input_as_handled()


# Esc on the keyboard, or the Select / Back / Share button on a controller
func _is_pause_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE
	if event is InputEventJoypadButton:
		return event.pressed and event.button_index == JOY_BUTTON_BACK
	return false


# Only while actually playing: there has to be a living player, and nothing else (a door
# transition, the end screen) may have paused the game already. The main menu has no player.
func can_pause() -> bool:
	if get_tree().paused:
		return false
	var player = get_tree().get_first_node_in_group("player")
	return player != null and player.get("alive") != false


func pause() -> void:
	open = true
	get_tree().paused = true
	music_slider.set_value_no_signal(Main.music_volume)   # show the current volume
	_update_music_label(Main.music_volume)
	show()
	resume_button.grab_focus()


func resume() -> void:
	open = false
	hide()
	get_tree().paused = false
	Main.save_settings()    # remember the volume for next time


func _on_music_changed(value: float) -> void:
	Main.set_music_volume(value)
	_update_music_label(value)


func _update_music_label(value: float) -> void:
	music_value.text = str(roundi(value * 100.0)) + "%"


func _on_exit_pressed() -> void:
	if leaving:
		return
	leaving = true

	var fade = ScreenFade.new()
	get_tree().root.add_child(fade)          # on the root, so it survives the scene change
	await fade.fade_out(0.5)

	open = false
	hide()
	get_tree().paused = false
	Main.save_settings()
	get_tree().change_scene_to_file(MENU_SCENE)

	await get_tree().process_frame
	await fade.fade_in(0.5)
	fade.queue_free()
	leaving = false
