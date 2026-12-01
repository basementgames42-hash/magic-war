extends SceneTree
func _initialize() -> void:
	var a: Array = OS.get_cmdline_user_args()
	var img := Image.load_from_file(a[0])
	img.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	img.save_png(a[1])
	quit()
