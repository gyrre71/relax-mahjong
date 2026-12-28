extends SceneTree
## Test synchronizácie medzi zariadeniami proti falošnému serveru:
##   python3 tests/mock_supabase.py   (v druhom okne)
##   MAHJONG_CLOUD_URL=http://127.0.0.1:8765 MAHJONG_CLOUD_KEY=test-anon godot --headless --path . --script res://tests/sync_test.gd
var C
const FILES := ["inventory.json", "settings.json", "stats.json", "savegame.json", "challenge_save.json", "sync_meta.json", "session.json", "pending_scores.json"]

func _init() -> void:
	for f in FILES:   # upratať ešte pred štartom Cloud (inak by sa synchronizoval starý účet)
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
	run()

func check(name: String, cond: bool) -> void:
	print(("OK   " if cond else "FAIL ") + name)

func p(f: String) -> String:
	return "user://" + f

func wipe() -> void:
	for f in FILES:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p(f)))
	Rewards._loaded = false
	Settings._loaded = false
	C.session = {}
	C.pending = []

func snapshot() -> Dictionary:
	var out := {}
	for f in FILES:
		if FileAccess.file_exists(p(f)):
			out[f] = FileAccess.get_file_as_string(p(f))
	return out

func restore(snap: Dictionary) -> void:
	wipe()
	for f in snap:
		var h := FileAccess.open(p(f), FileAccess.WRITE)
		h.store_string(snap[f])
	h_close()
	Rewards._loaded = false
	Rewards.load_inv()
	Settings._loaded = false
	Settings.load_settings()
	C._load_json_into_session()

func h_close() -> void:
	pass

func write_json(f: String, v) -> void:
	var h := FileAccess.open(p(f), FileAccess.WRITE)
	h.store_string(JSON.stringify(v))

func read_json(f: String):
	if not FileAccess.file_exists(p(f)):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(p(f)))

func tick() -> void:
	# časové značky sú v sekundách – počkaj, aby bola ďalšia zmena preukázateľne novšia
	await create_timer(1.1).timeout

func run() -> void:
	await process_frame
	C = root.get_node_or_null("Cloud")
	if C == null:
		C = load("res://scripts/cloud.gd").new()
		C.name = "Cloud"
		root.add_child(C)
	await process_frame
	wipe()
	# --- zariadenie A: hosť si nahrá postup, potom sa zaregistruje
	Rewards.load_inv()
	Rewards.add("magnet", 4)            # 1 + 4 = 5
	Rewards.add_gems(50)
	Settings.load_settings()
	Settings.theme = "bold"
	Settings.save_settings()
	write_json("stats.json", {"Korytnačka": {"wins": 2, "best_time": 300.0, "best_score": 900}})
	LocalData.mark("stats")
	write_json("savegame.json", {"version": 2, "layout_name": "Korytnačka", "score": 123})
	LocalData.mark("save_free")
	var r = await C.sign_up("peter@test.sk", "tajne123", "Peter")
	check("registrácia + prvá synchronizácia", r["ok"])
	var peter: String = C.user_id()
	var cloud = await C._request(HTTPClient.METHOD_GET, "/rest/v1/player_data?select=data&user_id=eq." + peter, null, true)
	check("v cloude sú údaje hosťa (drahokamy 50, magnety 5)", cloud["data"].size() == 1 and int(cloud["data"][0]["data"]["inventory"]["gems"]) == 50 and int(cloud["data"][0]["data"]["inventory"]["magnet"]) == 5)
	var device_a := snapshot()
	await tick()
	# --- zariadenie B: čisté, prihlási sa
	wipe()
	Rewards.load_inv()   # nové zariadenie má štartovací darček
	r = await C.sign_in("peter@test.sk", "tajne123")
	check("prihlásenie na zariadení B", r["ok"])
	check("B: drahokamy 50 a magnety 5 zo zariadenia A", Rewards.gems() == 50 and Rewards.count("magnet") == 5)
	check("B: sada kameňov z A (bold)", Settings.theme == "bold")
	check("B: rekord z A (300 s)", read_json("stats.json") != null and float(read_json("stats.json")["Korytnačka"]["best_time"]) == 300.0)
	check("B: rozohraná hra z A", read_json("savegame.json") != null and int(read_json("savegame.json")["score"]) == 123)
	await tick()
	# --- B: hrá ďalej
	Rewards.add_gems(20)
	write_json("stats.json", {"Korytnačka": {"wins": 3, "best_time": 250.0, "best_score": 800}})
	LocalData.mark("stats")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p("savegame.json")))
	LocalData.mark("save_free")
	await C.sync()
	var device_b := snapshot()
	await tick()
	# --- späť na A (staré údaje), synchronizácia
	restore(device_a)
	check("A pred synchronizáciou má staré drahokamy (50)", Rewards.gems() == 50)
	r = await C.sync()
	check("A: synchronizácia ok, niečo sa zmenilo", r["ok"] and r["changed"])
	check("A: drahokamy 70 z B", Rewards.gems() == 70)
	var st = read_json("stats.json")["Korytnačka"]
	check("A: rekordy zlúčené (čas 250, skóre 900, výhry 3)", float(st["best_time"]) == 250.0 and int(st["best_score"]) == 900 and int(st["wins"]) == 3)
	check("A: hra dohraná na B zmizla aj tu", read_json("savegame.json") == null)
	await tick()
	# --- súbežné zmeny: A zmení nastavenie, B (cloud) má novší sklad
	Settings.theme = "modern"
	Settings.save_settings()
	await C.sync()
	restore(device_b)
	await C.sync()
	check("B: dostane nastavenie z A (modern) a drží drahokamy 70", Settings.theme == "modern" and Rewards.gems() == 70)
	# --- iný účet na tom istom zariadení
	await C.sign_out()
	r = await C.sign_up("jana@test.sk", "heslo123", "Janka")
	check("Janka: čistý stav, nie Petrove drahokamy (%d)" % Rewards.gems(), Rewards.gems() == 0 and Rewards.count("magnet") == 1)
	check("Janka: bez Petrových rekordov", read_json("stats.json") == null)
	await C.sign_out()
	r = await C.sign_in("peter@test.sk", "tajne123")
	check("Peter späť: drahokamy 70, sada modern", Rewards.gems() == 70 and Settings.theme == "modern")
	quit()
