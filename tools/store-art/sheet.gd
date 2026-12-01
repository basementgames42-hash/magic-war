extends SceneTree
func _initialize() -> void:
	var dir := "res://build/store-art/"
	var names := ["battle", "battle2", "boss", "levelup", "god", "maps"]
	var pre: String = OS.get_cmdline_user_args()[0]; var w := 900; var h := int(900.0 * {"iphone": 1320.0/2868.0, "ipad": 2064.0/2752.0, "play": 1080.0/1920.0}[pre])
	var sheet := Image.create(w * 2 + 20, (h + 20) * 3, false, Image.FORMAT_RGB8)
	sheet.fill(Color.WHITE)
	for i in names.size():
		var im := Image.load_from_file(dir + "%s_%s.png" % [pre, names[i]])
		im.convert(Image.FORMAT_RGB8)
		im.resize(w, h, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(im, Rect2i(0, 0, w, h), Vector2i((i % 2) * (w + 20), (i / 2) * (h + 20)))
	sheet.save_png(dir + "sheet_" + pre + ".png")
	quit()
