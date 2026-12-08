extends Area2D
## "Data": a collectible that is separate from the coins.
## By default any player can pick it up. To let only one node collect it (for example the
## mockPlayer in PuzzleRoom1), type that node's name into collector_name.

@export var collector_name : String = ""
## The message shown at the top of the screen when it is collected
@export var message : String = "Data collected!"

@onready var sprite : AnimatedSprite2D = $AnimatedSprite2D
@onready var collected_sound : AudioStreamPlayer2D = $collectedSound

var collected := false


func _ready() -> void:
	# collected on an earlier visit? then it stays gone
	if Main.is_removed(self):
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if collected or not body.is_in_group("player"):
		return
	if collector_name != "" and body.name != collector_name:
		return   # touched by somebody who isn't allowed to collect it
	collected = true

	Main.mark_removed(self)
	Main.add_data()
	Main.show_message(message)

	# hide it now, but stay alive until the sound has finished playing
	sprite.hide()
	set_deferred("monitoring", false)
	collected_sound.play()
	await collected_sound.finished
	queue_free()
