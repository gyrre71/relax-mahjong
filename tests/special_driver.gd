extends Node
## Test špeciálneho páru a darčeka: godot --path . -- --driver=res://tests/special_driver.gd
var app
func shot(n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OS.get_user_data_dir() + "/sp_%s.png" % n)
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func check(name: String, cond: bool) -> void:
	print(("OK   " if cond else "FAIL ") + name)
func run(a) -> void:
	app = a
	await wait(0.3)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://savegame.json"))
	app._start_game(false, false)
	var g = app.game
	g.layout_index = 0
	g.new_game()
	await wait(0.3)
	var sp: Array = g.rules.special
	check("špeciálny pár existuje (2 kamene)", sp.size() == 2)
	check("rovnaký motív: %s / %s" % [g.faces[sp[0]], g.faces[sp[1]]], TileDefs.match_key(g.faces[sp[0]]) == TileDefs.match_key(g.faces[sp[1]]))
	var free: Array = g.rules.free_indices(g.present)
	check("na začiatku zakrytý (nie je voľný)", not (sp[0] in free) and not (sp[1] in free))
	check("kamene sú označené", g.tiles[sp[0]].special and g.tiles[sp[1]].special)
	# s obyčajným kameňom rovnakého motívu sa nespáruje
	var twin := -1
	for i in g.faces.size():
		if not (i in sp) and TileDefs.match_key(g.faces[i]) == TileDefs.match_key(g.faces[sp[0]]):
			twin = i
	check("špeciálny sa nespáruje s obyčajným dvojčaťom", g.rules.key_of(sp[0], g.faces) != g.rules.key_of(twin, g.faces))
	# zamiešanie zachová špeciálny pár
	g.shuffle()
	var sp2: Array = g.rules.special
	check("po zamiešaní je stále špeciálny pár", sp2.size() == 2 and TileDefs.match_key(g.faces[sp2[0]]) == TileDefs.match_key(g.faces[sp2[1]]) and g.tiles[sp2[0]].special)
	# uloženie / obnova
	g.save_game()
	app._on_game_request("menu")
	await wait(0.2)
	app._start_game(false, true)
	await wait(0.3)
	g = app.game
	check("obnova zachová špeciálny pár", g.rules.special == sp2 and g.tiles[sp2[0]].special)
	# ukážka vzhľadu: označ dočasne voľný pár
	var pairs: Array = g.rules.available_pairs(g.present, g.faces)
	var show_pr: Array = pairs[0]
	var real_sp: Array = g.rules.special.duplicate()
	for i in real_sp:
		g.tiles[i].special = false
	g.rules.special = [show_pr[0], show_pr[1]]
	for i in show_pr:
		g.tiles[i].special = true
	await wait(0.6)
	await shot("1_marked")
	# bonus + darček
	Rewards.items["gems"] = 80
	Rewards.items["gifts"] = 0
	var s0: int = g.score
	g._on_click(g.tiles[show_pr[0]].position + Vector2(30, 40))
	g._on_click(g.tiles[show_pr[1]].position + Vector2(30, 40))
	check("bonus 150 bodov (zisk %d)" % (g.score - s0), g.score - s0 >= 150)
	check("drahokamy 80+35 → 1 darček a zvyšok 15", Rewards.gifts() == 1 and Rewards.gems() == 15)
	await wait(0.35)
	await shot("2_burst")
	await wait(0.3)
	check("ukáže sa výber darčeka", g.gift_panel != null)
	await shot("3_gift")
	var m0 := Rewards.count("magnet")
	g.gift_panel._choose("magnet", 2)
	await wait(0.2)
	check("vybraný darček: +2 magnety", Rewards.count("magnet") == m0 + 2 and Rewards.gifts() == 0 and g.gift_panel == null)
	check("krok späť po bonuse nejde", g.undo_stack.is_empty())
	await shot("4_after")
	# nevybratý darček sa ponúkne v menu
	Rewards.items["gifts"] = 1
	app._on_game_request("menu")
	await wait(0.4)
	await shot("5_menu_gift")
	get_tree().quit()
