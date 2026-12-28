extends Node
## Snímky vzhľadu: godot --path . -- --driver=res://tests/style_driver.gd
var app
func shot(n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OS.get_user_data_dir() + "/st_%s.png" % n)
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func run(a) -> void:
	app = a
	Settings.theme = "bold"; Settings.background = "auto"; Settings.apply()
	UiStyle.refresh_backdrop(app.backdrop); app._build_deco()
	await wait(0.5)
	await shot("1_menu")
	app._show_settings()
	await wait(0.3)
	await shot("2_settings")
	app._close_overlay()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://savegame.json"))
	app._start_game(false, false)
	var g = app.game
	g.layout_index = 0
	g.new_game()
	await wait(0.4)
	var ps = g.rules.available_pairs(g.present, g.faces)
	g._on_click(g.tiles[ps[0][0]].position + Vector2(30, 40))
	await shot("3_game_bold")
	for pair in [["jade", "auto"], ["porcelain", "auto"], ["neon", "auto"], ["ivory", "auto"], ["classic", "auto"], ["bold", "sakura"], ["modern", "hory"], ["symbols", "koi"], ["dark", "pergamen"]]:
		Settings.theme = pair[0]; Settings.background = pair[1]; Settings.apply()
		UiStyle.refresh_backdrop(app.backdrop)
		g._build_tiles()
		for i in g.present.size():
			if not g.present[i]:
				g.tiles[i].visible = false
		g._refresh()
		await wait(0.2)
		await shot("4_game_" + pair[0])
	g._show_dialog("Výhra!", "Čas 03:12 · skóre 1155\nHviezdy: 3/3", [["Nová hra", g.new_game], ["Menu", func(): pass]])
	g._add_stars(3)
	await wait(1.5)
	await shot("5_dialog")
	app._on_game_request("menu")
	Settings.theme = "bold"; Settings.background = "auto"; Settings.save_settings()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://challenge_save.json"))
	app._start_game(true, false)
	await wait(0.6)
	await shot("6_challenge_banner")
	await wait(2.6)
	await shot("7_challenge")
	get_tree().quit()
