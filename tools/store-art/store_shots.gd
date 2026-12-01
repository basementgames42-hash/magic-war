extends SceneTree
# Store screenshots. Usage (windowed, scratch save):
#   Godot --path . --resolution WxH --script store_shots.gd -- <shot> <outfile> --save-file=<scratch>
# shots: battle, boss, levelup, god, maps, sizetest
var shot := ""
var out := ""
var f := 0
var main: Node
var p: Node
var G: Node

func _initialize() -> void:
	var args: Array = Array(OS.get_cmdline_user_args()).filter(func(a): return not a.begins_with("--"))
	shot = args[0]; out = args[1]
	G = root.get_node("GameData")
	G.load_game()
	G.levels_unlocked = 6
	G.show_damage_numbers = true
	match shot:
		"battle": G.endless = false; G.level_index = 3
		"boss": G.endless = false; G.level_index = 6
		"levelup": G.endless = false; G.level_index = 0
		"god": G.endless = true; G.level_index = 0
		"battle2": G.endless = false; G.level_index = 1
	if shot == "maps":
		change_scene_to_file("res://scenes/ui/map_select.tscn")
	elif shot == "title":
		G.coins = 18450; G.gems = 340
		change_scene_to_file("res://scenes/ui/title_screen.tscn")
	elif shot == "sizetest":
		pass
	else:
		change_scene_to_file("res://scenes/main.tscn")

func snap() -> void:
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(out)
	print("SAVED %s %dx%d" % [out, img.get_width(), img.get_height()])

func give(names: Array) -> void:
	var menu = main.get_node("LevelUpMenu")
	for n in names:
		var found: Array = menu.upgrade_pool.filter(func(x): return x["name"] == n)
		if found.is_empty():
			print("missing upgrade ", n); continue
		menu.current_choices = [found[0]]
		menu._on_option_pressed(0)

func swarm(n: int, near: float, far: float) -> void:
	for i in n:
		main.spawn_enemy()
	for e in get_nodes_in_group("enemies"):
		if e == main.get("boss"):
			continue
		var a: float = randf() * TAU
		var r: float = randf_range(near, far)
		e.global_position = p.global_position + Vector2(cos(a) * r * 1.6, sin(a) * r)

func clear_banner() -> void:
	for c in main.get_node("HUD").get_children():
		if c is Label and c.theme_type_variation == &"GoldRibbon":
			c.queue_free()

func _process(_d: float) -> bool:
	f += 1
	if shot == "sizetest":
		if f == 5: snap(); quit()
		return false
	if shot in ["maps", "title"]:
		if f == 40: snap(); quit()
		return false
	if f == 8:
		main = current_scene
		p = get_first_node_in_group("player")
		p.go_super(); p.super_timer = 99999.0
		p.modulate = Color.WHITE
		clear_banner()
		match shot:
			"battle", "battle2":
				give(["Starfall", "Moonreaver", "Lightning Arc", "Keen Eye", "Battle Rhythm", "Honed Edge", "Honed Edge"])
				main.elapsed = 170.0
				p.xp_to_next = 999999
				swarm(55, 260.0, 560.0)
				p.level = 17; main.get_node("HUD/LevelLabel").text = "Level 17"
			"boss":
				give(["Frost Nova", "Lightning Arc", "Runeward Circle", "Honed Edge", "Battle Rhythm"])
				p.xp_to_next = 999999
				main.get_node("Timer").stop()
				for e in get_nodes_in_group("enemies"): e.queue_free()
				main.elapsed = 300.0 - 61.0
			"levelup":
				give(["Lightning Arc"])
				main.elapsed = 60.0
				p.xp_to_next = 999999
				swarm(35, 240.0, 520.0)
				p.level = 6; main.get_node("HUD/LevelLabel").text = "Level 6"
			"god":
				main.get_node("Timer").stop()
				give(["Lightning Arc", "Starfall", "Moonreaver"])
				p.level = main.BALANCE.god_min_level + 1
				p.xp_to_next = 999999
				swarm(40, 240.0, 520.0)
				main.get_node("HUD/LevelLabel").text = "Level %d" % p.level
	for n in root.get_node("WindowControls").get_children():
		if n.get("privacy_button") != null and n.visible: n.close()
	if f > 8 and f % 30 == 0:
		clear_banner()
		if p: p.super_timer = 99999.0
	match shot:
		"battle", "battle2":
			if f == 120: snap(); quit()
		"boss":
			if f == 80 and main.boss:
				main.boss.global_position = p.global_position + Vector2(230, 10)
				swarm(30, 260.0, 520.0)
				p.level = 14; main.get_node("HUD/LevelLabel").text = "Level 14"
			if f == 340: snap(); quit()
		"levelup":
			if f == 200:
				main.get_node("LevelUpMenu").open()
			if f == 290: snap(); quit()
		"god":
			if f == 120: main.get_node("LevelUpMenu").open()
			if f == 230: snap(); quit()
	return false
