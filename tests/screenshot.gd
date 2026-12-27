extends SceneTree
func _init() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://tests/menu.png")
	game.start_battle("desert", "normal", 240, "defeat", -1, false)
	game.show_screen("battle")
	game.cam = game.world_to_iso(Vector2(1300, 900))
	game.zoom = 0.62
	for f in game.formations:
		if f["side"] == 0:
			var e: Dictionary = game.nearest_enemy(f, 100000.0)
			f["order"] = "attack"
			f["target_id"] = int(e["id"])
	for i in 420:
		game.battle_time += 0.1
		game.simulate(0.1)
	game.selected_ids = [1, 4]
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("res://tests/battle.png")
	print("screenshots saved")
	quit(0)
