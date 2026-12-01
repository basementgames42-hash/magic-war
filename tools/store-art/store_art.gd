extends SceneTree
# Store art from the game's own sprites. Windowed, at the exact output size:
#   Godot --path . --resolution 1024x1024 --script store_art.gd -- icon <out.png>
#   Godot --path . --resolution 1024x500  --script store_art.gd -- feature <out.png>
const UNITS := "res://scenes/assets/Tiny Swords (Free Pack)/Tiny Swords (Free Pack)/Units/"
const ENEMIES := "res://scenes/assets/Tiny Swords (Enemy Pack)/Tiny Swords (Enemy Pack)/Enemy Pack/"
const ITEMS := "res://scenes/assets/Items Pack/items/"
var mode := ""
var out := ""
var f := 0
var canvas: Control

func _initialize() -> void:
	var args: Array = Array(OS.get_cmdline_user_args()).filter(func(a): return not a.begins_with("--"))
	mode = args[0]; out = args[1]
	root.transparent_bg = false
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED  # 1 unit = 1 output pixel
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.theme = load("res://scenes/ui/skin/ui_theme.tres")
	root.add_child.call_deferred(canvas)

func radial(inner: Color, outer: Color, mid := 1.0) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner); g.set_color(1, outer)
	if mid < 1.0:
		g.add_point(mid, outer)
	var t := GradientTexture2D.new()
	t.gradient = g; t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5)
	t.width = 512; t.height = 512
	return t

func rect_tex(tex: Texture2D, pos: Vector2, size: Vector2, mod := Color.WHITE, flip := false) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.position = pos; r.size = size; r.modulate = mod; r.flip_h = flip
	canvas.add_child(r)
	return r

func frame(path: String, index: int) -> ImageTexture:
	# One square frame of a sprite sheet, cropped to its visible pixels.
	var img: Image = load(path).get_image()
	var s: int = img.get_height()
	var fr: Image = img.get_region(Rect2i(index * s, 0, s, s))
	return ImageTexture.create_from_image(fr.get_region(fr.get_used_rect()))

func glow(center: Vector2, radius: float, col: Color) -> void:
	rect_tex(radial(col, Color(col, 0.0)), center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)

func shadow(center: Vector2, w: float, h: float) -> void:
	var r := rect_tex(radial(Color(0, 0, 0, 0.45), Color(0, 0, 0, 0)), center - Vector2(w, h) / 2.0, Vector2(w, h))
	r.stretch_mode = TextureRect.STRETCH_SCALE

func label(text: String, variation: StringName, size: int, pos: Vector2, width: float, outline: int) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = pos; l.size = Vector2(width, 0)
	canvas.add_child(l)
	return l

func build_icon() -> void:
	var bg := rect_tex(radial(Color(0.30, 0.70, 0.82), Color(0.07, 0.11, 0.24)), Vector2(-160, -160), Vector2(1344, 1344))
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	glow(Vector2(512, 470), 430, Color(1.0, 0.92, 0.55, 0.55))
	# Magic sparkles around the knight.
	for s in [[Vector2(205, 230), 70], [Vector2(845, 205), 90], [Vector2(860, 690), 60], [Vector2(165, 700), 50], [Vector2(770, 450), 34], [Vector2(250, 470), 30]]:
		glow(s[0], s[1] * 1.6, Color(0.7, 0.95, 1.0, 0.55))
		glow(s[0], s[1] * 0.45, Color(1.0, 1.0, 1.0, 0.95))
	shadow(Vector2(512, 885), 520, 110)
	var knight := frame(UNITS + "Blue Units/Warrior/Warrior_Attack1.png", 1)
	var k_size := Vector2(knight.get_width(), knight.get_height())
	var scale: float = floorf(760.0 / k_size.y)
	rect_tex(knight, Vector2(512, 540) - k_size * scale / 2.0, k_size * scale)

func build_feature() -> void:
	var bg := rect_tex(radial(Color(0.30, 0.70, 0.82), Color(0.07, 0.11, 0.24)), Vector2(-200, -462), Vector2(1424, 1424))
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	# Enemies closing in from the right.
	var foes := [
		[ENEMIES + "Minotaur/Minotaur_Idle.png", Vector2(835, 300), 300.0],
		[ENEMIES + "Troll/Troll_Idle.png", Vector2(990, 210), 330.0],
		[ENEMIES + "Giant Bat/Giant Bat_Idle.png", Vector2(905, 120), 170.0],
		[ENEMIES + "Torch Goblin/Torch Goblin_Idle.png", Vector2(705, 400), 150.0],
	]
	for foe in foes:
		if not ResourceLoader.exists(foe[0]):
			print("no sprite ", foe[0]); continue
		var t := frame(foe[0], 0)
		var sz := Vector2(t.get_width(), t.get_height())
		var sc: float = foe[2] / maxf(sz.x, sz.y)
		shadow(foe[1] + Vector2(0, sz.y * sc * 0.45), sz.x * sc * 0.9, 40)
		rect_tex(t, foe[1] - sz * sc / 2.0, sz * sc, Color(0.82, 0.82, 0.95), true)
	# The hero on the left, in a pool of light.
	glow(Vector2(215, 270), 260, Color(1.0, 0.92, 0.55, 0.5))
	shadow(Vector2(215, 445), 300, 70)
	var knight := frame(UNITS + "Blue Units/Warrior/Warrior_Attack1.png", 1)
	var k_size := Vector2(knight.get_width(), knight.get_height())
	var scale: float = floorf(400.0 / k_size.y)
	rect_tex(knight, Vector2(215, 265) - k_size * scale / 2.0, k_size * scale)
	label("MAGIC WAR", &"HeadingLabel", 82, Vector2(300, 120), 400, 18)
	label("Survive the swarm.\nBecome a god.", &"HeadingLabel", 32, Vector2(300, 245), 400, 9)

func _process(_d: float) -> bool:
	f += 1
	if f == 2:
		if mode == "icon": build_icon()
		else: build_feature()
	if f == 20:
		var img: Image = root.get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)  # No transparency (Apple rejects icons with alpha)
		img.save_png(out)
		print("SAVED %s %dx%d" % [out, img.get_width(), img.get_height()])
		quit()
	return false
