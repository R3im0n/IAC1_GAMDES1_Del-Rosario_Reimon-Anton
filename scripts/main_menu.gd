extends Control
## The main menu: Play, Credits and Exit.

const GAME_SCENE := "res://scenes/main.tscn"
const ScreenFade = preload("res://scripts/screen_fade.gd")

## Your title picture (a PNG). Drag it here from the FileSystem. Leave it empty to show the title text instead.
@export var title_image : Texture2D
## Size of the picture (1 = its real size). Pixel art looks best at 1, 2, 3...
@export var title_scale : float = 1.0
## The picture is shrunk if it would be wider than this, so it always fits on the screen
@export var max_title_width : float = 560.0

## Credits
@export_multiline var credits_text : String = "BABUL GAMES\nGame by: Reimon Del Rosario\nArt: Reimon Del Rosario and Ansimuz from itch.io\nAsset pack: WARPED by Ansimuz from itch.io\nMusic by: Reimon Del Rosario\nSound effects: Pixabay.com"

@onready var title : Label = $Center/Layout/Title
@onready var title_picture : TextureRect = $Center/Layout/TitleImage
@onready var play_button : Control = $Center/Layout/PlayButton
@onready var credits_button : Control = $Center/Layout/CreditsButton
@onready var exit_button : Control = $Center/Layout/ExitButton
@onready var credits_panel : Control = $CreditsPanel
@onready var credits_dim : ColorRect = $CreditsPanel/Dim
@onready var credits_body : Label = $CreditsPanel/Center/Box/Body

var starting := false


func _ready() -> void:
	if title_image:
		var picture_scale := minf(title_scale, max_title_width / title_image.get_width())
		title_picture.texture = title_image
		title_picture.custom_minimum_size = title_image.get_size() * picture_scale
		title_picture.show()
		title.hide()
	else:
		title_picture.hide()
		title.show()
		if title.text == "":   # keep the text typed into the Title label; only fall back to the project's name if it is empty
			title.text = ProjectSettings.get_setting("application/config/name")
	credits_body.text = credits_text
	credits_panel.hide()

	play_button.pressed.connect(_on_play_pressed)
	credits_button.pressed.connect(_on_credits_pressed)
	exit_button.pressed.connect(_on_exit_pressed)
	credits_dim.gui_input.connect(_on_credits_clicked)

	# Keyboard / controller: Up and Down (D-pad or stick) move between the buttons, A (or Enter) presses one.
	# The list wraps around, and Play is selected from the start.
	play_button.focus_neighbor_top = play_button.get_path_to(exit_button)
	exit_button.focus_neighbor_bottom = exit_button.get_path_to(play_button)
	play_button.grab_focus()


func _input(event: InputEvent) -> void:
	if credits_panel.visible:
		# the credits screen is open: A / Enter / B / Esc close it, and nothing behind it reacts
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or _is_pad_button(event, JOY_BUTTON_A) or _is_pad_button(event, JOY_BUTTON_B):
			close_credits(true)
			get_viewport().set_input_as_handled()
		elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
		return

	# The controller's A button presses the selected button. It is checked here directly (the pad's
	# bottom button), so it works even if "ui_accept" isn't bound to it in the Input Map.
	if _is_pad_button(event, JOY_BUTTON_A):
		var focused := get_viewport().gui_get_focus_owner()
		if focused and focused.has_method("press"):
			focused.call("press")
			get_viewport().set_input_as_handled()


func _is_pad_button(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and event.pressed and event.button_index == button


func close_credits(restore_focus: bool = false) -> void:
	credits_panel.hide()
	if restore_focus:
		credits_button.grab_focus()   # keyboard / controller carry on from the Credits button


func _on_play_pressed() -> void:
	if starting:
		return
	starting = true
	Main.reset_game_state()   # a fresh game: nothing collected, nothing killed

	var fade = ScreenFade.new()
	add_child(fade)
	await fade.fade_out(0.5)
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_credits_pressed() -> void:
	credits_panel.show()


func _on_exit_pressed() -> void:
	get_tree().quit()


# clicking anywhere on the credits screen closes it
func _on_credits_clicked(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		close_credits()
