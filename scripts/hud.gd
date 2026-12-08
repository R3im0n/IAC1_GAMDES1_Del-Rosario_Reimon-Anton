extends CanvasLayer
## In-game HUD:  hearts (health), bullets (ammo) and the coin counter.
## It is created once by the Main autoload, so it stays on screen in every level.
## Everything is drawn in code from your existing sprites, so there is no scene to set up.

const COIN_TEXTURE : Texture2D = preload("res://assets/images/collectibles/MonedaD.png")   # 16x16 frames
const SHOT_TEXTURE : Texture2D = preload("res://assets/images/fx/shot.png")               # 6x4 frames
const DATA_TEXTURE : Texture2D = preload("res://assets/images/collectibles/spr_coin_azu.png")   # 16x16 frames

const MARGIN := 8
const HEART_SCALE := 2
const SHOT_SCALE := 3
const SHOT_W := 6
const SHOT_H := 4

# A 7x6 pixel heart: X = body, H = shine, . = empty
const HEART := [
	".XX.XX.",
	"XHXXXXX",
	"XXXXXXX",
	".XXXXX.",
	"..XXX..",
	"...X...",
]

var heart_full : ImageTexture
var heart_empty : ImageTexture
var canvas : Control
var player   # the Player node (looked up again after every level change)
var last_state := []
var message_label : Label
var message_tween : Tween


func _ready() -> void:
	layer = 50   # above the game, below the screen fade (100)

	heart_full = make_heart(Color(0.89, 0.16, 0.24), Color(1.0, 0.72, 0.76), Color(0.12, 0.03, 0.08))
	heart_empty = make_heart(Color(0.22, 0.12, 0.2), Color(0.3, 0.2, 0.28), Color(0.07, 0.03, 0.06))

	canvas = Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.draw.connect(_on_canvas_draw)
	add_child(canvas)

	# the pop-up message ("Data collected!"), top centre
	message_label = Label.new()
	message_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	message_label.offset_top = 44
	message_label.offset_bottom = 76
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message_label.add_theme_font_size_override("font_size", 20)
	message_label.add_theme_color_override("font_outline_color", Color.BLACK)
	message_label.add_theme_constant_override("outline_size", 6)
	message_label.modulate.a = 0.0
	add_child(message_label)


# Shows a message at the top of the screen: fades in, stays for `duration` seconds, fades out
func show_message(text: String, duration: float = 2.0) -> void:
	message_label.text = text
	if message_tween:
		message_tween.kill()
	message_label.modulate.a = 0.0
	message_tween = create_tween()
	message_tween.tween_property(message_label, "modulate:a", 1.0, 0.2)
	message_tween.tween_interval(duration)
	message_tween.tween_property(message_label, "modulate:a", 0.0, 0.5)


# Only redraws when something on the HUD actually changed
func _process(_delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player")

	canvas.visible = player != null
	if player == null:
		return

	var state := [
		player.health, player.max_health,
		snappedf(player.ammo, 0.01), player.reloading, player.shots_per_burst,
		Main.get_coins(), Main.get_data(),
		int(get_viewport().get_visible_rect().size.x),
	]
	if state != last_state:
		last_state = state
		canvas.queue_redraw()


func _on_canvas_draw() -> void:
	if not is_instance_valid(player):
		return

	# ---------- hearts (health) ----------
	var heart_size := heart_full.get_size() * HEART_SCALE
	for i in player.max_health:
		var tex := heart_full if i < player.health else heart_empty
		var pos := Vector2(MARGIN + i * (heart_size.x + 2), MARGIN)
		canvas.draw_texture_rect(tex, Rect2(pos, heart_size), false)

	# ---------- bullets (ammo) ----------
	# each bullet fills up from left to right while it is being restored
	var slot := Vector2(SHOT_W, SHOT_H) * SHOT_SCALE
	var y : float = MARGIN + heart_size.y + 8
	var fill_color := Color(0.65, 0.85, 1.0) if player.reloading else Color.WHITE   # bluish while reloading
	for i in player.shots_per_burst:
		var x : float = MARGIN + i * (slot.x + 6)
		canvas.draw_rect(Rect2(x - 2, y - 2, slot.x + 4, slot.y + 4), Color(0, 0, 0, 0.45))
		# the empty (dark) bullet
		canvas.draw_texture_rect_region(SHOT_TEXTURE, Rect2(x, y, slot.x, slot.y),
				Rect2(0, 0, SHOT_W, SHOT_H), Color(0.25, 0.25, 0.3))
		# the filled part
		var filled_px := roundi(clampf(player.ammo - i, 0.0, 1.0) * SHOT_W)
		if filled_px > 0:
			canvas.draw_texture_rect_region(SHOT_TEXTURE, Rect2(x, y, filled_px * SHOT_SCALE, slot.y),
					Rect2(0, 0, filled_px, SHOT_H), fill_color)

	# ---------- coins (top right corner) ----------
	var view_width := get_viewport().get_visible_rect().size.x
	var font := ThemeDB.fallback_font
	var font_size := 16
	var text := str(Main.get_coins())
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var text_x := view_width - MARGIN - text_width
	var baseline := Vector2(text_x, MARGIN + 14)
	canvas.draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color.BLACK)
	canvas.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	canvas.draw_texture_rect_region(COIN_TEXTURE, Rect2(text_x - 4 - 16, MARGIN - 1, 16, 16), Rect2(0, 0, 16, 16))

	# ---------- Data (under the coins, only shown once you have some) ----------
	var data_count : int = Main.get_data()
	if data_count > 0:
		var data_text := str(data_count)
		var data_width := font.get_string_size(data_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var data_x := view_width - MARGIN - data_width
		var data_baseline := Vector2(data_x, MARGIN + 36)
		canvas.draw_string_outline(font, data_baseline, data_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color.BLACK)
		canvas.draw_string(font, data_baseline, data_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
		canvas.draw_texture_rect_region(DATA_TEXTURE, Rect2(data_x - 4 - 16, MARGIN + 21, 16, 16), Rect2(0, 0, 16, 16))


# Builds a small pixel-art heart (with a dark outline) from the HEART bitmap
func make_heart(fill: Color, shine: Color, outline: Color) -> ImageTexture:
	var h := HEART.size()
	var w : int = HEART[0].length()
	var img := Image.create(w + 2, h + 2, false, Image.FORMAT_RGBA8)

	for y in h:
		for x in w:
			var c : String = HEART[y][x]
			if c != ".":
				img.set_pixel(x + 1, y + 1, shine if c == "H" else fill)

	# outline: every empty pixel that touches the heart
	var outline_pixels : Array[Vector2i] = []
	for y in h + 2:
		for x in w + 2:
			if img.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx : int = x + d.x
				var ny : int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w + 2 and ny < h + 2 and img.get_pixel(nx, ny).a > 0.0:
					outline_pixels.append(Vector2i(x, y))
					break
	for p in outline_pixels:
		img.set_pixel(p.x, p.y, outline)

	return ImageTexture.create_from_image(img)
