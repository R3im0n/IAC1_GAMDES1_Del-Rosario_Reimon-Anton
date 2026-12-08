extends Area2D
## Marks the area of ONE box puzzle.
##
## Every pushable box that STARTS inside this area is limited to it: if the box is pushed out of
## the area, it goes back to where it started. Draw the rectangle as big as the puzzle needs
## (a long route = a big area, a tight puzzle = a small one).
## Boxes that start outside every PuzzleArea have no limit (they only reset if they fall off the map).
##
## Don't overlap two areas around the same box: the first one to claim it wins.

@onready var shape_node : CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	# deferred: wait until every box in the level exists and knows where it starts
	claim_boxes.call_deferred()


func claim_boxes() -> void:
	var rect := get_rect()
	for box in get_tree().get_nodes_in_group("pushable_box"):
		if box.play_area == null and rect.has_point(box.start_position):
			box.play_area = self


# The area as a rectangle in world coordinates
func get_rect() -> Rect2:
	var size : Vector2 = (shape_node.shape as RectangleShape2D).size * shape_node.global_scale.abs()
	return Rect2(shape_node.global_position - size / 2.0, size)
