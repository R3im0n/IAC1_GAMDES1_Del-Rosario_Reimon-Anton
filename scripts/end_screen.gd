extends CanvasLayer
## The end screen: "Thank you for playing", the credits, and an Exit button that goes back to the main menu.
## It is created by the EndTrigger at the end of the last level.

const MENU_SCENE := "res://scenes/main_menu.tscn"
const ScreenFade = preload("res://scripts/screen_fade.gd")

@export var thank_you_text : String = "Thank you for playing!"
@export_multiline var credits_text : String = "BABUL GAMES\nGame by: Reimon Del Rosario\nArt: Reimon Del Rosario and Ansimuz from itch.io\nAsset Pack: WARPED by Ansimuz from itch.io\nMusic by: Reimon Del Rosario\nSound effects: Pixabay.com"

@onready var root : Control = $Root
@onready var box : VBoxContainer = $Root/Center/Box
@onready var thanks : Label = $Root/Center/Box/Thanks
@onready var credits : Label = $Root/Center/Box/Credits
@onready var exit_button : Control = $Root/Center/Box/ExitButton

var leaving := false


func _ready() -> void:
	thanks.text = thank_you_text
	credits.text = credits_text
	exit_button.pressed.connect(_on_exit_pressed)

	# the text pops in: it grows a little and fades in
	root.modulate.a = 0.0
	await get_tree().process_frame            # wait a frame so the layout knows its size
	box.pivot_offset = box.size / 2.0
	box.scale = Vector2(0.85, 0.85)
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(root, "modulate:a", 1.0, 0.8)
	tween.tween_property(box, "scale", Vector2.ONE, 0.8)
	await tween.finished

	exit_button.grab_focus()                  # so a controller / keyboard can press it straight away


func _input(event: InputEvent) -> void:
	# the controller's A button presses Exit (checked directly, like in the main menu)
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		exit_button.press()
		get_viewport().set_input_as_handled()


func _on_exit_pressed() -> void:
	if leaving:
		return
	leaving = true

	var fade = ScreenFade.new()
	add_child(fade)
	await fade.fade_out(0.5)

	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)
