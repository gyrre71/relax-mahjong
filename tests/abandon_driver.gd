extends Node
## Rozohraná výzva + „Nová výzva“ v menu → skóre sa odošle do rebríčka.
##   python3 tests/mock_supabase.py & MAHJONG_CLOUD_URL=http://127.0.0.1:8765 MAHJONG_CLOUD_KEY=test-anon \
##   godot --path . -- --driver=res://tests/abandon_driver.gd
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func check(name: String, cond: bool) -> void:
	print(("OK   " if cond else "FAIL ") + name)
func run(app) -> void:
	await wait(0.5)
	var r = await Cloud.sign_up("hrac%d@test.sk" % randi(), "tajne123", "Hrac%d" % (randi() % 9999))
	check("registrácia", r["ok"])
	app._start_game(true, false)
	await wait(0.5)
	var g = app.game
	check("tlačidlo vo výzve = Ukončiť výzvu", g.btn_new.tooltip_text.begins_with("Ukončiť výzvu"))
	g.score = 777
	g.save_game()
	g.menu_requested.emit("menu")
	await wait(0.5)
	app._on_new_challenge()
	await wait(2.0)
	check("výzva ukončená v hre", app.game != null and not app.game.running)
	print("dialog: ", app.game.dialog.get_node_or_null(".") != null)
	var lb = await Cloud.get_leaderboard()
	var found := false
	for row in lb.get("data", []):
		if int(row["best_score"]) == 777:
			found = true
	check("skóre 777 je v rebríčku", found)
	check("výzva v rekordoch", FileAccess.get_file_as_string("user://stats.json").contains("Výzva"))
	get_tree().quit()
