extends Node
## Test úrovní výzvy: godot --path . -- --driver=res://tests/levels_driver.gd
var app
func shot(n: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OS.get_user_data_dir() + "/lv_%s.png" % n)
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func check(name: String, cond: bool) -> void:
	print(("OK   " if cond else "FAIL ") + name)
func clear_board(g) -> void:
	# dohranie kola bez hrania (test logiky úrovní, nie hrania)
	var ps = g.rules.available_pairs(g.present, g.faces)
	if not ps.is_empty():
		g._on_click(g.tiles[ps[0][0]].position + Vector2(30, 40))
		g._on_click(g.tiles[ps[0][1]].position + Vector2(30, 40))
	for i in g.present.size():
		if g.present[i]:
			g.present[i] = false
			g.tiles[i].visible = false
	g._round_cleared()


func run(a) -> void:
	app = a
	Rewards.items["hint"] = 0   # nápoveda bez žetónu, aby sa dala overiť blokácia v majstrovskom kole
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://challenge_save.json"))
	await wait(0.3)
	app._start_game(true, false)
	await wait(0.4)
	var g = app.game
	await shot("1_level1_banner")
	check("úroveň 1 banner pozastaví čas", g.ch_between_rounds)
	await wait(2.6)
	check("po banneri hra beží", not g.ch_between_rounds)
	var easy_med: Array = g.EASY_LAYOUTS + g.MEDIUM_LAYOUTS
	var lvl1_ok := true
	for r in range(1, 7):
		if not (g.ch_last_layout in easy_med):
			lvl1_ok = false
		g.combo = 0
		clear_board(g)
		await wait(1.9)
	check("úroveň 1, kolá 1–6 z ľahkých/stredných rozložení", lvl1_ok)
	check("7. kolo je majstrovské (kolo %d)" % g.ch_round, g.is_boss_round() and g.ch_round == 7)
	check("majstrovské kolo z ťažkých: " + g.layout_name, g.ch_last_layout in g.HARD_LAYOUTS)
	await wait(0.4)
	await shot("2_boss_banner")
	await wait(2.5)
	var t0: float = g.ch_time_left
	g.hint()
	check("nápoveda v majstrovskom kole nefunguje", absf(g.ch_time_left - t0) < 0.2)
	var any_dim := false
	for t in g.tiles:
		if t.dimmed:
			any_dim = true
	check("bez stmavenia zablokovaných", not any_dim)
	await shot("3_boss_play")
	var score_before: int = g.score
	var sh: int = g.ch_shuffles
	var time_before: float = g.ch_time_left
	g.combo = 0
	clear_board(g)
	var gained: int = g.score - score_before
	print("  zisk za majstrovské kolo: ", gained, " bodov, zamiešania ", sh, " -> ", g.ch_shuffles)
	check("bonus za majstrovské kolo obsahuje 100×7×3 = 2100", gained >= 2100)
	await wait(1.9)
	check("úroveň 2 (kolo %d, úroveň %d)" % [g.ch_round, g.ch_level()], g.ch_level() == 2 and g.ch_round_in_level() == 1)
	check("čas za pár na úrovni 2 = 2.75 s (%.2f)" % g._pair_time_bonus(), absf(g._pair_time_bonus() - 2.75) < 0.01)
	await wait(0.4)
	await shot("4_level2_banner")
	await wait(2.6)
	var s0: int = g.score
	g.combo = 0
	g.last_match_time = -100.0
	var ps = g.rules.available_pairs(g.present, g.faces)
	g._on_click(g.tiles[ps[0][0]].position + Vector2(30, 40))
	g._on_click(g.tiles[ps[0][1]].position + Vector2(30, 40))
	check("body za pár na úrovni 2 = 20 (%d)" % (g.score - s0), g.score - s0 == 20)
	await wait(0.3)
	await shot("5_level2_play")
	# uloženie / obnova zachová úroveň
	g.save_game()
	app._on_game_request("menu")
	await wait(0.2)
	app._start_game(true, true)
	await wait(0.3)
	check("obnova zachová úroveň 2", app.game.ch_level() == 2)
	app.game.ch_time_left = 0.1
	await wait(1.2)
	await shot("6_end")
	get_tree().quit()
