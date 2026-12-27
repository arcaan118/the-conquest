extends SceneTree
## اختبار محاكاة بدون واجهة: يبدأ معركة ويقدّم الزمن ويتحقق من القتال والذكاء.

func _init() -> void:
	var scene: PackedScene = load("res://main.tscn")
	var game = scene.instantiate()
	root.add_child(game)
	await process_frame
	game.start_battle("desert", "normal", 240, "defeat", -1, false)
	game.show_screen("battle")
	assert(game.formations.size() == 10, "expected 10 formations")
	var total := 0.0
	for f in game.formations:
		total += float(f["count"])
	print("soldiers at start: ", total)
	assert(total >= 230.0 and total <= 250.0)
	# أوامر لاعب: كل التشكيلات تهاجم أقرب عدو
	# أوامر لاعب معقولة: الجبهة ضد الجبهة، الرماة يدعمون، الخيالة ضد رماة العدو
	var targets := {"infantry": "infantry", "spear": "cavalry", "archer": "infantry",
		"cavalry": "archer", "reserve": "spear"}
	for f in game.formations:
		if f["side"] == 0:
			for o in game.formations:
				if o["side"] == 1 and o["type"] == targets[f["type"]]:
					f["order"] = "attack"
					f["target_id"] = int(o["id"])
	game.selected_ids = [1]
	game.set_formation_selected("shield")
	assert(String(game.get_formation(1)["formation"]) == "shield")
	var start_player: float = game.army_strength(0)
	var start_enemy: float = game.army_strength(1)
	for i in 2400: # 240 ثانية محاكاة
		if game.battle_over:
			break
		game.battle_time += 0.1
		game.simulate(0.1)
	print("after sim: player=", game.army_strength(0), " enemy=", game.army_strength(1),
		" battle_over=", game.battle_over, " time=", game.battle_time)
	assert(game.army_strength(0) < start_player or game.army_strength(1) < start_enemy,
		"combat should cause casualties")
	# بيئات أخرى لا تنهار
	for env in ["pass", "plains", "fort"]:
		game.start_battle(env, "hard", 300, "capture" if env == "fort" else "defeat", -1, false)
		game.show_screen("battle")
		for i in 300:
			game.battle_time += 0.1
			game.simulate(0.1)
		print(env, " ok, player=", game.army_strength(0), " enemy=", game.army_strength(1))
	print("SIM TEST PASSED")
	quit(0)
