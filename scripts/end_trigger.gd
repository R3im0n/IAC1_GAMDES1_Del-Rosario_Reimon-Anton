extends Area2D
const EndScreen = preload("res://scenes/end_screen.tscn")
const ScreenFade = preload("res://scripts/screen_fade.gd")

@export var fade_time : float = 0.7

var triggered := false


func _on_body_entered(body: Node2D) -> void:
	if triggered or not body.is_in_group("player"):
		return
	if get_tree().get_first_node_in_group("player") != body:
		return   # only the real player ends the game (not the mockPlayer)
	triggered = true

	get_tree().paused = true                      # freeze the game

	var fade = ScreenFade.new()
	get_tree().current_scene.add_child(fade)
	await fade.fade_out(fade_time)

	get_tree().current_scene.add_child(EndScreen.instantiate())   # black background, so the fade can come back in
	await fade.fade_in(fade_time)
	fade.queue_free()
