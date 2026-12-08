extends StaticBody2D
## A door that stays shut until the player touches it while holding the matching key.
## Opening it: the screen fades to black, the door disappears, the screen fades back in.

const ScreenFade = preload("res://scripts/screen_fade.gd")

## Must match the key_id of the key that opens this door
@export var key_id : String = "red"
## What the player is told when they touch the door without the key.
## Leave it empty for "<key id> Key required", e.g. "Red Key required".
@export var locked_message : String = ""
## Turn off to let the player open it without a key (handy for testing the transition)
@export var require_key : bool = true
@export var fade_time : float = 0.4      # seconds to fade out, and to fade back in
@export var black_time : float = 0.2     # seconds the screen stays black

@onready var open_zone : Area2D = $OpenZone
@onready var collision_shape : CollisionShape2D = $CollisionShape2D

var opening := false
var prompt_cooldown := 0.0   # so the "key required" prompt isn't shown over and over


func _ready() -> void:
	# opened earlier? then it stays open
	if Main.is_removed(self):
		queue_free()


func _physics_process(delta: float) -> void:
	if opening:
		return
	prompt_cooldown = maxf(prompt_cooldown - delta, 0.0)

	for body in open_zone.get_overlapping_bodies():
		if not body.is_in_group("player"):
			continue
		if can_open():
			open()
			return
		# locked: tell the player what is missing (once they actually touch the door)
		if prompt_cooldown <= 0.0 and is_touching(body) and body.has_method("show_prompt"):
			body.show_prompt(get_locked_message(), 2.5)
			prompt_cooldown = 3.5


func get_locked_message() -> String:
	if locked_message != "":
		return locked_message
	return key_id.capitalize() + " Key required"


# Is the body right up against the door? (the open zone reaches a bit further than the door itself)
func is_touching(body: Node2D) -> bool:
	var half_width : float = (collision_shape.shape as RectangleShape2D).size.x * absf(global_scale.x) / 2.0
	return absf(body.global_position.x - global_position.x) <= half_width + 14.0


func can_open() -> bool:
	return not require_key or Main.has_key(key_id)


func open() -> void:
	opening = true
	if require_key:
		Main.use_key(key_id)
	Main.mark_removed(self)

	get_tree().paused = true                      # freeze the game during the transition
	var fade = ScreenFade.new()
	get_tree().current_scene.add_child(fade)

	await fade.fade_out(fade_time)

	# the screen is black: the door disappears now
	hide()
	collision_shape.set_deferred("disabled", true)
	await get_tree().create_timer(black_time).timeout

	await fade.fade_in(fade_time)
	fade.queue_free()
	get_tree().paused = false
	queue_free()


func _exit_tree() -> void:
	# safety: never leave the game paused if the level changes mid-transition
	if opening and is_inside_tree():
		get_tree().paused = false
