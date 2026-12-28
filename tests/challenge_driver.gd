extends Node
## Nekonečná výzva: otázka „pokračovať?“, zápis každej hry do rebríčka, tabuľka, OK = ďalšia hra.
##   python3 tests/mock_supabase.py &
##   MAHJONG_CLOUD_URL=http://127.0.0.1:8765 MAHJONG_CLOUD_KEY=test-anon godot --path . -- --driver=res://tests/challenge_driver.gd
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func check(name: String, cond: bool) -> void:
	print(("OK   " if cond else "FAIL ") + name)
func shot(n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OS.get_user_data_dir() + "/ch_%s.png" % n)
func dialog_title(g) -> String:
	if g.dialog == null:
		return ""
	return (g.dialog.get_child(0).get_child(0) as Label).text
func press(g, text_start: String) -> bool:
	if g.dialog == null:
		return false
	for b in g.dialog.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(text_start):
			(b as Button).pressed.emit()
			return true
	return false
func play_out(g) -> void:
	var guard := 0
	while g.running and g.present.count(true) > 0 and guard < 300:
		guard += 1
		var pairs: Array = g.rules.available_pairs(g.present, g.faces)
		if pairs.is_empty():
			g._close_dialog()
			g.shuffle()
			continue
		var pr: Array = pairs[0]
		g._remove_pair(pr[0], pr[1])

func run(app) -> void:
	for f in ["challenge_save.json", "stats.json", "pending_scores.json"]:
		DirAccess.remove_absolute(OS.get_user_data_dir() + "/" + f)
	await wait(0.3)
	# rozloženia: najviac 72 kameňov, párny počet
	var ok_fit := true
	for path in load("res://scripts/game.gd").LAYOUTS:
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		var t := RandomLayout.fit(d["tiles"])
		ok_fit = ok_fit and t.size() <= 72 and t.size() % 2 == 0 and t.size() >= 30
	var rng := RandomNumberGenerator.new()
	for k in 30:
		var t2 := RandomLayout.fit(RandomLayout.generate(rng)["tiles"])
		ok_fit = ok_fit and t2.size() <= 72 and t2.size() % 2 == 0
	check("všetky tvary ≤ 72 kameňov a párne", ok_fit)
	var r = await Cloud.sign_up("hrac%d@test.sk" % randi(), "tajne123", "Hrac%d" % (randi() % 9999))
	check("registrácia", r["ok"])
	# 1) prvé otvorenie bez uloženej hry → rovno výzva, bez otázky
	app._start_game(true, true, true)
	await wait(0.4)
	var g = app.game
	check("výzva beží hneď, kolo 1, bez otázky", g.challenge and g.running and g.ch_round == 1 and g.dialog == null)
	check("na ploche ≤ 72 kameňov (%d)" % g.present.size(), g.present.size() <= 72)
	check("žiadne tlačidlo na ukončenie výzvy", not g.btn_new.visible)
	await wait(1.8)
	await shot("1_start")
	# 2) dohranie hry → zápis + tabuľka → OK = ďalšia hra
	play_out(g)
	await wait(0.3)
	check("po dohraní okno '%s'" % dialog_title(g), dialog_title(g) == "Hra dohraná!")
	await wait(1.5)
	var lb = await Cloud.get_my_standing()
	check("hra zapísaná do rebríčka (hry %s, skóre %s)" % [str(lb.get("row", {}).get("games")), str(lb.get("row", {}).get("total_score"))], lb["ok"] and int(lb["row"]["games"]) == 1 and int(lb["row"]["total_score"]) == g.board_score)
	var cells := 0
	for l in g.dialog.find_children("*", "Label", true, false):
		cells += 1
	check("v okne je tabuľka (%d popisov)" % cells, cells >= 10)
	await shot("2_results")
	# 3) zatvorenie medzi hrami → po otvorení ďalšia hra
	var total_before: int = g.score
	app._on_game_request("menu")
	await wait(0.3)
	check("menu: '%s'" % app.btn_continue.text, app.btn_continue.text == "Pokračovať vo výzve")
	await shot("3_menu")
	app._start_game(true, true, true)
	await wait(0.4)
	g = app.game
	check("po prerušení medzi hrami začne hra 2 bez otázky", g.ch_round == 2 and g.running and g.dialog == null and g.score == total_before)
	await wait(1.8)
	# 4) rozohraná hra → otázka pri otvorení
	for k in 3:
		var pairs: Array = g.rules.available_pairs(g.present, g.faces)
		g._remove_pair(pairs[0][0], pairs[0][1])
	var left: int = g.present.count(true)
	var bs: int = g.board_score
	app._on_game_request("menu")
	await wait(0.3)
	app._start_game(true, true, true)
	await wait(0.4)
	g = app.game
	check("otázka '%s'" % dialog_title(g), dialog_title(g) == "Rozohraná hra" and not g.running)
	await shot("4_ask")
	press(g, "Pokračovať")
	await wait(0.2)
	check("Pokračovať: rovnaká hra (%d kameňov, %d bodov)" % [left, bs], g.running and g.present.count(true) == left and g.board_score == bs)
	app._on_game_request("menu")
	await wait(0.3)
	app._start_game(true, true, true)
	await wait(0.4)
	g = app.game
	var sc_before: int = g.score
	press(g, "Nová hra")
	await wait(0.2)
	check("Nová hra: nová plocha v kole 2, body z rozohranej hry odpočítané", g.running and g.ch_round == 2 and g.board_score == 0 and g.score == sc_before - bs and g.present.count(true) == g.present.size())
	# 5) bez zamiešaní – výzva sa nekončí, zamiešanie stojí body
	for k in 4:
		var pairs2: Array = g.rules.available_pairs(g.present, g.faces)
		g._remove_pair(pairs2[0][0], pairs2[0][1])
	g.ch_shuffles = 0
	while Rewards.count("shuffle") > 0:
		Rewards.use("shuffle")
	var b0: int = g.board_score
	g.shuffle()
	check("zamiešanie bez zásob: −50 bodov, hra beží (%d → %d)" % [b0, g.board_score], g.running and g.board_score == maxi(0, b0 - 50))
	# 6) hra 3 → dve hry v rebríčku
	play_out(g)
	await wait(1.8)
	lb = await Cloud.get_my_standing()
	check("v rebríčku 2 hry, súčet = celkové skóre (%s / %d)" % [str(lb.get("row", {}).get("total_score")), g.score], lb["ok"] and int(lb["row"]["games"]) == 2 and int(lb["row"]["total_score"]) == g.score)
	press(g, "OK")
	await wait(0.2)
	check("OK → hra 3", g.ch_round == 3 and g.running and g.dialog == null)
	get_tree().quit()
