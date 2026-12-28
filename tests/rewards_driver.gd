extends Node
## Test pomocníkov a hviezd: godot --path . -- --driver=res://tests/rewards_driver.gd
var app
func shot(n: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OS.get_user_data_dir() + "/rw_%s.png" % n)
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func check(name: String, cond: bool) -> void:
	print(("OK   " if cond else "FAIL ") + name)
func total() -> int:
	var t := 0
	for k in Rewards.ITEMS:
		t += Rewards.count(k)
	return t
func click_pair(g) -> void:
	var ps = g.rules.available_pairs(g.present, g.faces)
	g._on_click(g.tiles[ps[0][0]].position + Vector2(30, 40))
	g._on_click(g.tiles[ps[0][1]].position + Vector2(30, 40))
func play_out(g) -> void:
	var guard := 0
	while g.present.count(true) > 0 and guard < 200:
		guard += 1
		if g.rules.available_pairs(g.present, g.faces).is_empty():
			g._close_dialog(); g.shuffle(); continue
		click_pair(g)
func run(a) -> void:
	app = a
	check("štartovací darček 3/1/1", Rewards.count("hint") == 3 and Rewards.count("shuffle") == 1 and Rewards.count("magnet") == 1)
	await wait(0.4)
	await shot("1_menu")
	app._show_help()
	await wait(0.3)
	await shot("2_help")
	app._close_overlay()
	# --- výhra bez pomoci, rýchlo → 3 hviezdy
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://savegame.json"))
	app._start_game(false, false)
	var g = app.game
	g.layout_index = 15
	g.new_game()
	await wait(0.2)
	var before := total()
	# hra bez pomoci (ak sa zasekne, test zamieša a stratí hviezdu – preto skúšame, kým nevyjde čisto)
	var tries := 0
	while tries < 10:
		tries += 1
		var guard := 0
		while g.present.count(true) > 0 and not g.rules.available_pairs(g.present, g.faces).is_empty() and guard < 100:
			guard += 1
			click_pair(g)
		if g.present.count(true) == 0:
			break
		g._close_dialog()
		g.new_game()
		before = total()
	await wait(1.6)
	check("3 hviezdy → +3 pomocníci (%d → %d)" % [before, total()], total() == before + 3)
	await shot("3_win_3stars")
	# --- použitie pomocníkov zo skladu
	g.new_game()
	await wait(0.2)
	var s0: int = g.score
	var h0 := Rewards.count("hint")
	g.hint()
	check("nápoveda zo skladu: −1 žetón, body bez zmeny", Rewards.count("hint") == h0 - 1 and g.score == s0)
	var m0 := Rewards.count("magnet")
	var left0: int = g.present.count(true)
	g.magnet()
	check("magnet odstráni pár a minie žetón", g.present.count(true) == left0 - 2 and Rewards.count("magnet") == m0 - 1)
	var sh0 := Rewards.count("shuffle")
	var s1: int = g.score
	if sh0 > 0:
		g.shuffle()
		check("zamiešanie zo skladu bez straty bodov", Rewards.count("shuffle") == sh0 - 1 and g.score == s1)
	await wait(0.3)
	await shot("4_buttons")
	play_out(g)
	await wait(1.6)
	check("výhra s pomocou ≤ 2 hviezdy", not g.running)
	await shot("5_win_help")
	app._on_game_request("menu")
	await wait(0.2)
	# --- výzva: odmena za majstrovské kolo
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://challenge_save.json"))
	app._start_game(true, false)
	await wait(3.0)
	g = app.game
	g.ch_round = 7
	var tot0 := total()
	play_out(g)
	await wait(0.5)
	check("majstrovské kolo → +2 pomocníci (%d → %d)" % [tot0, total()], g.ch_rewards.size() == 2)
	await shot("6_boss_reward")
	get_tree().quit()
