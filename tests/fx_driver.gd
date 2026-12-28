extends Node
## Snímky sád kameňov a efektov: godot --path . -- --driver=res://tests/fx_driver.gd
var app
func shot(n: String) -> void:
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OS.get_user_data_dir() + "/fx_%s.png" % n)
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func pair(g) -> Array:
	return g.rules.available_pairs(g.present, g.faces)[0]
func click_pair(g) -> void:
	var p = pair(g)
	g._on_click(g.tiles[p[0]].position + Vector2(30, 40))
	g._on_click(g.tiles[p[1]].position + Vector2(30, 40))
func run(a) -> void:
	app = a
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://savegame.json"))
	await wait(0.4)
	app._show_settings()
	await wait(0.3)
	await shot("settings")
	app._close_overlay()
	var effects := {"classic": "sparkle", "bold": "sparkle", "modern": "confetti", "symbols": "sparkle", "dark": "sparkle"}
	for id in ["classic", "bold", "modern", "symbols", "dark"]:
		Settings.theme = id
		Settings.effects = effects[id]
		Settings.apply()
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://savegame.json"))
		app._start_game(false, false)
		var g = app.game
		g.layout_index = 0
		g.new_game()
		await wait(0.3)
		click_pair(g)
		await wait(0.1)
		click_pair(g)
		await wait(0.27)
		await shot("board_" + id)
		app._on_game_request("menu")
		await wait(0.2)
	# výhra s oslavou
	Settings.theme = "modern"
	Settings.effects = "confetti"
	Settings.apply()
	app._start_game(false, false)
	var g = app.game
	g.layout_index = 15
	g.new_game()
	await wait(0.2)
	var guard := 0
	while g.present.count(true) > 0 and guard < 100:
		guard += 1
		if g.rules.available_pairs(g.present, g.faces).is_empty():
			g._close_dialog()
			g.shuffle()
			continue
		click_pair(g)
	await wait(0.7)
	await shot("win")
	get_tree().quit()
