extends Control
## An animated main-menu button made from a sprite sheet.
##  - hovering over it (or focusing it with the keyboard): the button pops up slightly
##  - clicking it: the sheet's animation plays ONCE, then `pressed` is emitted
##    (after that the button opens back up, so it is ready again, e.g. the Credits button)

signal pressed

## The sprite sheet: frames laid out in a row, all the same size
@export var sheet : Texture2D
@export var frame_size : Vector2i = Vector2i(240, 160)
@export var frame_count : int = 5
@export var fps : float = 12.0
## The part of each frame that is actually drawn (the sheets have empty space around the button).
## This is also the size the button takes up in the layout.
@export var content_rect : Rect2 = Rect2(25, 16, 185, 49)
## How the hover pop-up looks
@export var hover_lift : float = 4.0         # pixels it rises
@export var hover_scale : float = 1.08

var visual : Node2D           # holds the sprite; this is what moves and scales, so the layout isn't disturbed
var sprite : AnimatedSprite2D
var hover_tween : Tween
var hovered := false          # is the button popped up right now?
var mouse_inside := false
var busy := false


func _ready() -> void:
	custom_minimum_size = content_rect.size
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	# build the animation from the sheet: one frame after the other, played once
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default", fps)
	frames.set_animation_loop("default", false)
	for i in frame_count:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(i * frame_size.x, 0, frame_size.x, frame_size.y)
		frames.add_frame("default", atlas)

	visual = Node2D.new()
	add_child(visual)

	sprite = AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.centered = false
	# put the middle of the drawn button at the Visual's origin, so it scales around its centre
	sprite.position = -(content_rect.position + content_rect.size / 2.0)
	visual.add_child(sprite)

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_update_pop)     # selected with the keyboard or a controller
	focus_exited.connect(_update_pop)
	resized.connect(_center_visual)
	_center_visual()


func _center_visual() -> void:
	visual.position = size / 2.0 + Vector2(0, -hover_lift if hovered else 0.0)


func _on_mouse_entered() -> void:
	mouse_inside = true
	get_viewport().gui_release_focus()     # so only the button under the cursor is popped up
	_update_pop()


func _on_mouse_exited() -> void:
	mouse_inside = false
	_update_pop()


# popped up while the cursor is over it, or while it is the selected button (keyboard / controller)
func _update_pop() -> void:
	_set_hovered(mouse_inside or has_focus())


func _set_hovered(value: bool) -> void:
	if value == hovered:
		return
	hovered = value
	if hover_tween:
		hover_tween.kill()
	hover_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var lift := -hover_lift if value else 0.0
	var target_scale := Vector2.ONE * (hover_scale if value else 1.0)
	hover_tween.tween_property(visual, "position:y", size.y / 2.0 + lift, 0.12)
	hover_tween.tween_property(visual, "scale", target_scale, 0.12)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		press()
	elif event.is_action_pressed("ui_accept"):
		press()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		press()   # the pad's A / Cross button, even if "ui_accept" isn't bound to it


# Plays the click animation once, then tells everyone the button was pressed
func press() -> void:
	if busy:
		return
	busy = true

	sprite.play("default")
	await sprite.animation_finished
	pressed.emit()

	# open back up
	sprite.play_backwards("default")
	await sprite.animation_finished
	busy = false
