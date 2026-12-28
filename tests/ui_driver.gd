extends Node
## Automatický test UI: godot --path . -- --ui-test
var app
func shot(n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OS.get_user_data_dir() + "/ui_%s.png" % n)
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func run(a) -> void:
	app = a
	var root = get_tree().root
	await wait(0.5)
	await shot("1_menu")
	app._start_game(true, false)
	await wait(0.3)
	var g = app.game
	var first_layout = g.layout_name
	await wait(2.2)
	await shot("2_round1")
	# dohraj kolo 1
	var guard := 0
	while g.present.count(true) > 0 and guard < 300:
		guard += 1
		var ps = g.rules.available_pairs(g.present, g.faces)
		if ps.is_empty():
			g._close_dialog(); g.ch_shuffles += 1; g.shuffle(); continue
		g._on_click(g.tiles[ps[0][0]].position + Vector2(30, 40))
		g._on_click(g.tiles[ps[0][1]].position + Vector2(30, 40))
	print("kolo 1 (", first_layout, ") dohraté, skóre ", g.score, ", čas ", int(g.ch_time_left))
	await wait(0.3)
	await shot("3_round_cleared")
	await wait(2.0)
	print("kolo ", g.ch_round, ": ", g.layout_name, " | zamiešania ", g.ch_shuffles, " | dohrané ", g.ch_boards)
	await shot("4_round2")
	# uloženie a obnova uprostred výzvy
	g.save_game()
	var t_before = int(g.ch_time_left)
	app._on_game_request("menu")
	await wait(0.3)
	await shot("5_menu_continue")
	app._start_game(true, true)
	await wait(0.3)
	g = app.game
	print("obnova výzvy: kolo ", g.ch_round, ", čas ", int(g.ch_time_left), " (pred ", t_before, "), skóre ", g.score)
	g.ch_time_left = 0.2
	await wait(1.5)
	await shot("6_end")
	g.menu_requested.emit("leaderboard")
	await wait(1.0)
	await shot("7_leaderboard")
	app._close_overlay()
	await Cloud.sign_out()
	app._show_account(true)
	await wait(0.3)
	await shot("8_register")
	get_tree().quit()
