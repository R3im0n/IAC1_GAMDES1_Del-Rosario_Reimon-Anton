extends CharacterBody2D

@export var push_speed: float = 100.0
@export var gravity: float = 980.0

@export_group("Chain pushing")
## When boxes are pressed against each other, pushing one moves all of them (in a line, in the push direction).
## Every extra box multiplies the speed by this: 0.6 = 40% slower for each box pushed along.
@export_range(0.1, 1.0) var chain_slowdown : float = 0.6
## However many boxes there are, never slower than this (pixels per second)
@export var min_chain_speed : float = 12.0

@export_group("Landing on the player")
## A box that lands on top of the player's head hurts them (and knocks them out from under it)
@export var head_damage : int = 1
## How fast the box slides off the player's head (pixels per second)
@export var slide_off_speed : float = 160.0

@export_group("Respawn")
## The area of this box's puzzle. When the box leaves it, it goes back to where it started.
## You normally don't set this: a PuzzleArea in the level claims every box that starts inside it.
## (Setting it by hand here wins over that.) A box with no area has no limit at all, so it can be
## pushed as far as you like, and only resets if it falls off the map.
@export var play_area : Area2D
## How far below the lowest ground tile counts as "fell off the map" (resets the box too)
@export var fall_margin : float = 90.0

const MAX_CHAIN := 8        # most boxes that can be pushed along in one go
const CHAIN_TTL := 0.15     # a pushed-along box stops if it isn't "told" to keep going for this long

var push_direction: float = 0.
var requested_speed := 0.0               # the speed the player asked for
var chain_followers : Array = []         # boxes this box is pushing along (only the box the player pushes uses this)
var chain_driven := false                # true while another box is pushing this one
var chain_timer := 0.0
var slide_off_direction := 0.0           # while a box sits on the player's head it slides off in this direction
var slide_off_timer := 0.0

var start_position : Vector2
var fall_limit_y := INF


func _ready() -> void:
	add_to_group("pushable_box")
	start_position = global_position
	setup_limits.call_deferred()   # deferred, so every tile layer in the level exists by then


func _physics_process(delta):
	# Apply gravity
	if not is_on_floor():
		velocity.y += gravity * delta
	else:
		velocity.y = 0

	if chain_driven:
		# another box is pushing us. If it stops telling us to move (it let go, respawned...), we stop too
		chain_timer -= delta
		if chain_timer <= 0.0:
			stop_pushing()
	else:
		update_chain()

	# Move the box horizontally
	velocity.x = push_direction * push_speed
	if slide_off_timer > 0.0:
		slide_off_timer -= delta
		velocity.x = slide_off_direction * slide_off_speed   # sliding off a player's head
	move_and_slide()
	check_landing_on_player()

	if is_out_of_bounds():
		respawn()


# Called by the player every frame while pushing this box
func push(direction: float, speed: float) -> void:
	push_direction = direction
	requested_speed = speed
	push_speed = speed
	chain_driven = false

func stop_pushing():
	push_direction = 0.0
	chain_driven = false


# ---------- pushing several boxes at once ----------

# Called by the box that is pushing us
func receive_chain_push(direction: float, speed: float) -> void:
	push_direction = direction
	push_speed = speed
	chain_driven = true
	chain_timer = CHAIN_TTL


# Finds the boxes lined up in front of this one and makes them move along, slower the more there are
func update_chain() -> void:
	var followers : Array = []
	if push_direction != 0.0:
		var current = self
		while followers.size() < MAX_CHAIN:
			var next = current.get_box_ahead(push_direction)
			if next == null or next == self or followers.has(next):
				break
			followers.append(next)
			current = next

	# boxes that are no longer in the line stop
	for box in chain_followers:
		if is_instance_valid(box) and not followers.has(box):
			box.stop_pushing()
	chain_followers = followers

	if push_direction == 0.0:
		return

	# every box pushed along makes it harder: slow everybody down to the same speed
	var speed := requested_speed
	if followers.size() > 0:
		speed = maxf(requested_speed * pow(chain_slowdown, followers.size()), min_chain_speed)
	push_speed = speed
	for box in followers:
		box.receive_chain_push(push_direction, speed)


# The box directly in front of this one (touching it, or nearly), or null
func get_box_ahead(direction: float) -> CharacterBody2D:
	var hit := KinematicCollision2D.new()
	if test_move(global_transform, Vector2(direction * 2.0, 0.0), hit):
		var other = hit.get_collider()
		if other != self and other is CharacterBody2D and other.has_method("receive_chain_push"):
			return other
	return null


# ---------- landing on the player ----------

# If the box has landed on the player's head: hurt them, throw them out from under it, and make
# the box slide off sideways (so it can't just sit there hurting them again and again)
func check_landing_on_player() -> void:
	if not is_on_floor():
		return
	var hit := KinematicCollision2D.new()
	if not test_move(global_transform, Vector2(0, 2.0), hit):   # what is directly under the box?
		slide_off_timer = 0.0
		return
	var other = hit.get_collider()
	if not (other is CharacterBody2D and other.is_in_group("player") and other.has_method("take_damage")):
		slide_off_timer = 0.0   # it is on normal ground now: stop sliding
		return

	# The box slides off sideways, in the direction its centre is already leaning (a coin flip if it is
	# exactly in the middle). If something blocks that way (a wall), it slides the other way instead.
	var off := signf(global_position.x - other.global_position.x)
	if off == 0.0:
		off = 1.0 if randf() < 0.5 else -1.0
	var side_hit := KinematicCollision2D.new()
	if test_move(global_transform, Vector2(off * 4.0, 0.0), side_hit) and side_hit.get_collider() != other:
		off = -off
	slide_off_direction = off
	slide_off_timer = 0.4     # long enough to get completely off the head

	# the player is hurt and thrown the opposite way, out from under the box
	other.take_damage(head_damage, Vector2(other.global_position.x + off * 10.0, other.global_position.y))


# ---------- respawn ----------

# Puts the box back where it started
func respawn() -> void:
	for box in chain_followers:
		if is_instance_valid(box):
			box.stop_pushing()
	chain_followers.clear()

	global_position = start_position
	velocity = Vector2.ZERO
	push_direction = 0.0
	chain_driven = false

	# a short fade-in, so it doesn't just pop back into place
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)


func is_out_of_bounds() -> bool:
	# fell off the map
	if global_position.y > fall_limit_y:
		return true

	# left its puzzle area
	if play_area:
		var rect := play_area_rect()
		if rect.size != Vector2.ZERO:
			return not rect.has_point(global_position)

	return false


# The play area as a rectangle in world coordinates (taken from its RectangleShape2D)
func play_area_rect() -> Rect2:
	for child in play_area.get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			var size : Vector2 = child.shape.size * child.global_scale.abs()
			return Rect2(child.global_position - size / 2.0, size)
	return Rect2()


func setup_limits() -> void:
	fall_limit_y = find_fall_limit()

	if play_area:
		var rect := play_area_rect()
		if rect.size == Vector2.ZERO:
			push_warning(str(name) + ": its Play Area needs a CollisionShape2D with a RectangleShape2D, so it is being ignored.")
		elif not rect.has_point(start_position):
			push_warning(str(name) + ": this box starts outside its Play Area, so it would keep respawning. Move the area or the box.")


# How far down the map goes: the bottom of the lowest solid tile in the level, plus fall_margin
func find_fall_limit() -> float:
	var lowest := -INF
	for node in get_parent().find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		if layer.tile_set == null or layer.tile_set.get_physics_layers_count() == 0:
			continue
		var rect := layer.get_used_rect()
		if rect.size == Vector2i.ZERO:
			continue
		var bottom := layer.to_global(Vector2(0, rect.end.y * layer.tile_set.tile_size.y)).y
		lowest = maxf(lowest, bottom)
	if lowest == -INF:
		return INF
	return lowest + fall_margin
