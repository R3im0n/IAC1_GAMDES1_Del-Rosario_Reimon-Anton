extends CharacterBody2D

var bullet = preload("res://scenes/bullet.tscn")
var pushable_box: CharacterBody2D = null

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape_2d: CollisionShape2D = $CollisionShape2D
@onready var muzzle : Marker2D = $Muzzle

@onready var jump_sound: AudioStreamPlayer2D = $JumpSound
@onready var death_sound: AudioStreamPlayer2D = $DeathSound

# @export makes it so you can change the values in the inspector tab
@export var SPEED : float = 1000.0
@export var SLOW_DOWN_SPEED : float = 2000.0 #sliding recoil
@export var MAX_HORIZONTAL_SPEED: float = 300.0 #delta time implementation
@export var JUMP_VELOCITY : float = -750.0

@export var GRAVITY : float = 1000

#for pushing a box
@onready var push_ray: RayCast2D = $PushRay
@export var push_speed: float = 60.0

# Where the gun barrel is for each pose (for a right-facing sprite).
# The x value is mirrored automatically when the player faces left.
const MUZZLE_STAND := Vector2(16, -29)
const MUZZLE_RUN := Vector2(16, -26)
const MUZZLE_DUCK := Vector2(16, -15)
const MUZZLE_UP := Vector2(4, -43)

# Capsule collision size when standing / ducking (feet stay at the same spot)
const STAND_HEIGHT := 36.0
const STAND_Y := -19.0
const DUCK_HEIGHT := 22.0
const DUCK_Y := -12.0

# How long the "shooting" version of an animation stays on screen after a shot
const SHOOT_ANIM_TIME := 0.3

var alive = true
var facing : int = 1 # 1 = right, -1 = left (stays set while standing still)
var is_ducking := false
var shoot_timer := 0.0

# Ammo (shown on the HUD): every shot uses 1 bullet. When the last bullet is used you can't shoot
# until all of them have refilled. A partly used magazine also refills, after a short pause.
@export var shots_per_burst : int = 3          # how many bullets you have when full
@export var burst_cooldown : float = 0.8       # seconds to refill from empty to full
@export var ammo_regen_delay : float = 0.5     # pause after a shot before a partly used magazine refills

# The sound of a shot: a different random pitch every time
const BLASTER_PATH := "res://assets/sound/blaster.mp3"
@export var shot_pitch_min : float = 0.8       # lowest pitch (1.0 = the sound as it is)
@export var shot_pitch_max : float = 1.3       # highest pitch
@export var shot_volume_db : float = -4.0
var blaster_stream : AudioStream
var last_shot_pitch := 1.0
var ammo : float = 3.0                         # fractional while refilling, so the HUD can fill up smoothly
var reloading := false
var since_last_shot := 0.0

# Health: enemies call take_damage(). After a hit you are briefly invulnerable (blinks).
@export var max_health : int = 5
@export var invulnerable_time : float = 1.0
@export var knockback : Vector2 = Vector2(260, -350)
var health : int
var persists_health := false   # true for the real player: its health is kept in Main between levels
var invulnerable_timer := 0.0

# Falling / respawning
@export var fall_margin : float = 90.0     # how far below the lowest ground tile counts as "fell off the map"
@export var respawn_delay : float = 1.2    # pause after dying before the level restarts
const SAFE_HISTORY_FRAMES := 30            # about half a second of "standing on solid ground" positions
var fall_limit_y := INF                    # worked out from the level's tiles in _ready()
var start_position := Vector2.ZERO
var safe_history : Array[Vector2] = []


func _ready():
	# Health carries over from level to level: it is kept in Main (-1 = full health).
	# Only the first player does this, so the mockPlayer doesn't touch it.
	persists_health = get_tree().get_first_node_in_group("player") == self
	health = max_health
	if persists_health and Main.player_health > 0:
		health = mini(Main.player_health, max_health)
	ammo = float(shots_per_burst)
	start_position = global_position
	fall_limit_y = find_fall_limit()
	# give this player its own collision shape so ducking never leaks into other scenes
	collision_shape_2d.shape = collision_shape_2d.shape.duplicate()
	push_ray.position = Vector2(0, -10)
	push_ray.target_position = Vector2(10, 0)

	blaster_stream = load(BLASTER_PATH) as AudioStream
	if blaster_stream == null:
		push_warning("Shot sound not found: " + BLASTER_PATH)

	create_prompt_label()
	# the tutorial runs once per game, on the first player (not on the mockPlayer)
	if not Main.tutorial_shown and get_tree().get_first_node_in_group("player") == self:
		Main.tutorial_shown = true
		show_tutorial.call_deferred()


func _physics_process(delta: float) -> void:
	#death
	if !alive:
		return

	# invulnerability after a hit: count down and blink
	if invulnerable_timer > 0.0:
		invulnerable_timer -= delta
		animated_sprite_2d.modulate.a = 0.35 if int(invulnerable_timer * 20.0) % 2 == 0 else 1.0
	else:
		animated_sprite_2d.modulate.a = 1.0

	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	var input_dir := Input.get_axis("left", "right")
	var aim_up := Input.is_action_pressed("up")

	# Facing is updated first, so the sprite and muzzle are already on the
	# correct side when a shot is fired this same frame.
	if input_dir > 0:
		facing = 1
	elif input_dir < 0:
		facing = -1
	animated_sprite_2d.flip_h = facing < 0

	# Duck: on the floor, holding down (and not aiming up).
	# Stay ducked if there is no room above to stand back up.
	if is_on_floor() and Input.is_action_pressed("down") and not aim_up:
		set_ducking(true)
	elif is_ducking and can_stand():
		set_ducking(false)

	# Turning around while ducked
	var direction := 0.0 if is_ducking else input_dir

	# Handle jump.
	if Input.is_action_just_pressed("jump") and is_on_floor() and not is_ducking:
		velocity.y = JUMP_VELOCITY
		jump_sound.play()

	# Horizontal movement/deceleration.
	if direction:
		velocity.x += direction * SPEED * delta
		velocity.x = clamp(velocity.x, -MAX_HORIZONTAL_SPEED, MAX_HORIZONTAL_SPEED) #delta time implementation
	else:
		velocity.x = move_toward(velocity.x, 0, SLOW_DOWN_SPEED * delta) #SLOW_DOWN_SPEED added for delta time

	# Shooting
	shoot_timer = maxf(shoot_timer - delta, 0.0)
	update_ammo(delta)
	update_muzzle(aim_up, direction)
	if Input.is_action_just_pressed("shoot"):
		shoot(aim_up)

	#Checking for pushable box
	handle_pushing(direction)

	move_and_slide()

	# Remember where it was safe to stand, and respawn if we dropped off the map
	record_safe_position()
	if global_position.y > fall_limit_y:
		fall_respawn()
		return

	# Animations are chosen after moving, so they reflect the real state this frame
	update_animation(aim_up, direction)


func take_damage(amount: int, from_position: Vector2 = Vector2.ZERO) -> void:
	if not alive or invulnerable_timer > 0.0:
		return

	health -= amount
	save_health()
	invulnerable_timer = invulnerable_time

	# knock the player away from whatever hit them
	var away := signf(global_position.x - from_position.x)
	if away == 0.0:
		away = -facing
	velocity = Vector2(away * knockback.x, knockback.y)

	if health <= 0:
		die()


# Dying (health ran out, from an enemy or from falling): the level restarts after a short pause
func die(fell := false) -> void:
	if not alive:
		return
	alive = false
	death_sound.play()
	if fell:
		animated_sprite_2d.hide()      # already below the map, nothing to show
	else:
		animated_sprite_2d.play("death")

	await get_tree().create_timer(respawn_delay).timeout
	if persists_health:
		Main.player_health = -1   # a new try after dying starts with full health
	Main.restart_level()


# Remembers the health for the next level
func save_health() -> void:
	if persists_health:
		Main.player_health = health


# ---------- prompts above the head ----------

# The controls tutorial: one short prompt after the other.
# The texts are built from the Input Map (keyboard AND controller), so they always show your real bindings.
const InputHints = preload("res://scripts/input_hints.gd")
const TUTORIAL_PROMPT_TIME := 2.4      # seconds each tutorial prompt stays up
const TUTORIAL_STEP_GAP := 3.0         # seconds from one tutorial prompt to the next
const PROMPT_ABOVE_FEET := 50.0        # how far above the feet the bottom of the prompt is (just over the head)

var prompt_label : Label
var prompt_tween : Tween
var tutorial_active := false


# The prompt is a sibling of the player (not a child), so it isn't flipped, scaled or tinted along with the player
func create_prompt_label() -> void:
	prompt_label = Label.new()
	prompt_label.visible = false
	prompt_label.modulate.a = 0.0
	prompt_label.z_index = 100
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override("font_size", 12)
	prompt_label.add_theme_color_override("font_outline_color", Color.BLACK)
	prompt_label.add_theme_constant_override("outline_size", 4)

	# a dark rounded bubble behind the text
	var bubble := StyleBoxFlat.new()
	bubble.bg_color = Color(0, 0, 0, 0.6)
	bubble.set_corner_radius_all(4)
	bubble.content_margin_left = 7
	bubble.content_margin_right = 7
	bubble.content_margin_top = 3
	bubble.content_margin_bottom = 3
	prompt_label.add_theme_stylebox_override("normal", bubble)

	get_parent().add_child.call_deferred(prompt_label)   # deferred: the parent is still setting up its children


# Shows `text` just above the player's head for `duration` seconds, then fades it out
func show_prompt(text: String, duration: float = 3.0, from_tutorial: bool = false) -> void:
	if not is_instance_valid(prompt_label) or not prompt_label.is_inside_tree():
		return
	if not from_tutorial:
		tutorial_active = false   # a more important prompt (like a locked door) cancels the rest of the tutorial

	prompt_label.text = text
	prompt_label.reset_size()
	prompt_label.visible = true
	_update_prompt_position()

	if prompt_tween:
		prompt_tween.kill()
	prompt_label.modulate.a = 0.0
	prompt_tween = create_tween()
	prompt_tween.tween_property(prompt_label, "modulate:a", 1.0, 0.2)
	prompt_tween.tween_interval(duration)
	prompt_tween.tween_property(prompt_label, "modulate:a", 0.0, 0.4)
	prompt_tween.tween_callback(prompt_label.hide)


func get_tutorial_steps() -> Array[String]:
	return [
		InputHints.both(["left", "right"], [JOY_AXIS_LEFT_Y]) + "  to move",
		InputHints.both(["jump"]) + "  to jump",
		InputHints.both(["shoot"]) + "  to shoot",
		"Hold " + InputHints.both(["up"]) + "  to aim up\nHold " + InputHints.both(["down"]) + "  to duck",
	]


func show_tutorial() -> void:
	tutorial_active = true
	for step in get_tutorial_steps():
		if not tutorial_active:
			return
		show_prompt(step, TUTORIAL_PROMPT_TIME, true)
		await get_tree().create_timer(TUTORIAL_STEP_GAP).timeout
	tutorial_active = false


func _process(_delta: float) -> void:
	if is_instance_valid(prompt_label) and prompt_label.visible:
		_update_prompt_position()


func _update_prompt_position() -> void:
	prompt_label.global_position = global_position + Vector2(-prompt_label.size.x / 2.0, -PROMPT_ABOVE_FEET - prompt_label.size.y)


# ---------- falling off the map ----------

# Fell below the map: lose 1 health and go back to where we last stood on solid ground.
# If that was the last health point, it counts as dying (the level restarts).
func fall_respawn() -> void:
	health -= 1
	save_health()
	if health <= 0:
		die(true)
		return

	global_position = get_respawn_position()
	velocity = Vector2.ZERO
	invulnerable_timer = invulnerable_time

	safe_history.clear()
	safe_history.append(global_position)


func get_respawn_position() -> Vector2:
	# the OLDEST saved position = about half a second before we left the ground,
	# so we come back a little way behind the edge we fell from
	if safe_history.is_empty():
		return start_position
	return safe_history[0]


func record_safe_position() -> void:
	if not is_on_floor() or not standing_on_solid_ground():
		return
	safe_history.append(global_position)
	if safe_history.size() > SAFE_HISTORY_FRAMES:
		safe_history.pop_front()


# Only plain ground counts as a safe place to respawn: not a moving platform, a pushable box
# or destructible tiles (they can move away or disappear).
# We look at what is directly under the feet with a short downward ray. (Asking the last
# slide collision doesn't work: while standing still on the floor there often isn't one.)
func standing_on_solid_ground() -> bool:
	var query := PhysicsRayQueryParameters2D.create(
		global_position + Vector2(0, -4),
		global_position + Vector2(0, 8),
		collision_mask,
		[get_rid()])
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false   # nothing right under the feet (e.g. standing on the very edge)

	# the thing we hit might be a child of the platform/box (like its TileMapLayer), so check its parents too
	var node : Node = hit["collider"]
	while node != null:
		if node is AnimatableBody2D or node.has_method("push") or node.has_method("damage_tile"):
			return false
		node = node.get_parent()
	return true


# How far down the map goes: the bottom of the lowest solid tile in this level, plus fall_margin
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


# ---------- shooting ----------

func update_muzzle(aim_up: bool, direction: float) -> void:
	var pos : Vector2
	if aim_up:
		pos = MUZZLE_UP
	elif is_ducking:
		pos = MUZZLE_DUCK
	elif is_on_floor() and (direction != 0 or abs(velocity.x) > 1):
		pos = MUZZLE_RUN
	else:
		pos = MUZZLE_STAND
	muzzle.position = Vector2(pos.x * facing, pos.y)


func shoot(aim_up: bool) -> void:
	if reloading or ammo < 1.0:
		return   # out of bullets: wait until they have all refilled

	var b = bullet.instantiate()
	get_parent().add_child(b)
	b.global_position = muzzle.global_position
	if aim_up:
		# bullet.gd moves along its own local x axis, so turning it -90 degrees sends it up
		b.direction = 1
		b.rotation = -PI / 2.0
	else:
		b.direction = facing   # uses facing, NOT the input, so it also works standing still
	shoot_timer = SHOOT_ANIM_TIME
	play_shot_sound()

	ammo -= 1.0
	since_last_shot = 0.0
	if ammo < 1.0:
		reloading = true   # that was the last bullet: no shooting until the magazine is full again


# Plays the shot sound at a random pitch, always noticeably different from the previous shot's
func play_shot_sound() -> void:
	if blaster_stream == null:
		return

	var pitch := randf_range(shot_pitch_min, shot_pitch_max)
	var tries := 0
	while absf(pitch - last_shot_pitch) < 0.08 and tries < 10:
		pitch = randf_range(shot_pitch_min, shot_pitch_max)
		tries += 1
	last_shot_pitch = pitch

	# a new little player for every shot, so quick shots overlap instead of cutting each other off
	# (and each one keeps its own pitch)
	var sound := AudioStreamPlayer2D.new()
	sound.stream = blaster_stream
	sound.pitch_scale = pitch
	sound.volume_db = shot_volume_db
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()


# Refills the bullets a little every frame
func update_ammo(delta: float) -> void:
	since_last_shot += delta
	var full := float(shots_per_burst)
	if ammo >= full:
		ammo = full
		reloading = false
		return

	# refills straight away once empty, or after a short pause if only partly used
	if reloading or since_last_shot >= ammo_regen_delay:
		ammo = minf(ammo + full / burst_cooldown * delta, full)
		if ammo >= full:
			reloading = false


# ---------- ducking ----------

func set_ducking(value: bool) -> void:
	if is_ducking == value:
		return
	is_ducking = value
	var capsule := collision_shape_2d.shape as CapsuleShape2D
	capsule.height = DUCK_HEIGHT if value else STAND_HEIGHT
	collision_shape_2d.position.y = DUCK_Y if value else STAND_Y


func can_stand() -> bool:
	# true if the space above is free for the full-height capsule
	return not test_move(global_transform, Vector2(0, -(STAND_HEIGHT - DUCK_HEIGHT)))


# ---------- animation ----------

func update_animation(aim_up: bool, direction: float) -> void:
	var shooting := shoot_timer > 0.0

	if is_ducking:
		play_anim("duck")
	elif not is_on_floor():
		play_anim("jump")
	elif direction != 0 or abs(velocity.x) > 1:
		play_run("run_shoot" if shooting else "run")
	elif aim_up:
		play_anim("lookUp")
	elif shooting:
		play_anim("stand_shoot")
	else:
		play_anim("idle")


func play_anim(anim: StringName) -> void:
	# only call play() when the animation actually changes, so it doesn't restart every frame
	if animated_sprite_2d.animation != anim:
		animated_sprite_2d.play(anim)


func play_run(anim: StringName) -> void:
	# run and run_shoot both have 10 frames: keep the same frame when switching
	# between them so the legs don't snap back to frame 0 on every shot
	if animated_sprite_2d.animation == anim:
		return
	var was_running : bool = animated_sprite_2d.animation == &"run" or animated_sprite_2d.animation == &"run_shoot"
	var f := animated_sprite_2d.frame
	var p := animated_sprite_2d.frame_progress
	animated_sprite_2d.play(anim)
	if was_running:
		animated_sprite_2d.set_frame_and_progress(f, p)


# ---------- pushing a box ----------

func handle_pushing(direction: float) -> void:
	if direction != 0:
		push_ray.target_position.x = abs(push_ray.target_position.x) * sign(direction)

	var new_box: CharacterBody2D = null
	if push_ray.is_colliding():
		var c = push_ray.get_collider()
		if c is CharacterBody2D and c.has_method("push"):
			new_box = c

	if pushable_box != null and pushable_box != new_box:
		pushable_box.stop_pushing()
	pushable_box = new_box

	if pushable_box != null and direction != 0 and is_on_floor():
		pushable_box.push(direction, push_speed)
		velocity.x = direction * push_speed   # walk at the box's speed so contact is kept
	elif pushable_box != null:
		pushable_box.stop_pushing()
