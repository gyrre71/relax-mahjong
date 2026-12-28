extends SceneTree
## Test cloud klienta proti falošnému serveru:
##   python3 tests/mock_supabase.py   (v druhom okne)
##   MAHJONG_CLOUD_URL=http://127.0.0.1:8765 MAHJONG_CLOUD_KEY=test-anon godot --headless --path . --script res://tests/cloud_test.gd
var C
func _init() -> void:
	for f in ["session.json", "pending_scores.json", "challenge_save.json", "savegame.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
	run()
func check(name: String, cond: bool) -> void:
	print(("OK   " if cond else "FAIL ") + name)
func run() -> void:
	await process_frame
	C = root.get_node_or_null("Cloud")
	if C == null:
		C = load("res://scripts/cloud.gd").new()
		C.name = "Cloud"
		root.add_child(C)
	await process_frame
	C.session = {}
	C.pending = []
	check("cloud nakonfigurovaný (mock)", C.is_configured())
	var r = await C.submit_score(120, 1, 60)
	check("neprihlásený → skóre do fronty: " + str(r.get("error")), r.get("pending", false) and C.pending_count() == 1)
	r = await C.sign_up("peter@test.sk", "tajne123", "Peter")
	check("registrácia Peter", r["ok"] and C.is_logged_in() and C.nickname() == "Peter")
	check("fronta odoslaná po registrácii", C.pending_count() == 0)
	await C.sign_out()
	r = await C.sign_up("iny@test.sk", "tajne123", "Peter")
	check("obsadená prezývka: " + str(r.get("error")), not r["ok"])
	r = await C.sign_up("peter@test.sk", "tajne123", "Peter2")
	check("obsadený e-mail: " + str(r.get("error")), not r["ok"])
	r = await C.sign_in("peter@test.sk", "zle")
	check("zlé heslo: " + str(r.get("error")), not r["ok"])
	r = await C.sign_in("peter@test.sk", "tajne123")
	check("prihlásenie + prezývka z profilu", r["ok"] and C.nickname() == "Peter")
	r = await C.submit_score(800, 3, 400)
	check("odoslanie skóre 800", r["ok"])
	var rank = await C.get_rank(920)
	check("poradie Petra (120 z fronty + 800 = 920) = 1 (je %d)" % rank, rank == 1)
	await C.sign_out()
	r = await C.sign_up("jana@test.sk", "heslo123", "Janka")
	await C.submit_score(1500, 5, 700)
	await C.submit_score(300, 1, 100)
	rank = await C.get_rank(920)
	check("poradie Petra po Janke (súčet 1800) = 2 (je %d)" % rank, rank == 2)
	r = await C.get_leaderboard(50)
	var names := []
	for row in r["data"]:
		names.append("%s:%d" % [row["nickname"], row["total_score"]])
	check("rebríček (súčet bodov) " + str(names), names == ["Janka:1800", "Peter:920"])
	var me = await C.get_my_standing()
	check("moje poradie: Janka #1", me["ok"] and me["rank"] == 1 and int(me["row"]["games"]) == 2)
	C.session["expires_at"] = 0
	var old_token = C.session["access_token"]
	var ok = await C.refresh_if_needed()
	check("obnova tokenu", ok and C.session["access_token"] != old_token)
	r = await C.submit_score(50, 0, 10)
	check("skóre s obnoveným tokenom", r["ok"])
	var saved_url = C.url
	C.url = "http://127.0.0.1:1"
	r = await C.submit_score(999, 4, 300)
	check("bez internetu → fronta: " + str(r.get("error")), r.get("pending", false) and C.pending_count() == 1)
	C.url = saved_url
	var sent = await C.flush_pending()
	check("fronta odoslaná po obnovení spojenia", sent == 1 and C.pending_count() == 0)
	# session sa načíta po reštarte
	var C2 = load("res://scripts/cloud.gd").new()
	root.add_child(C2)
	await process_frame
	check("prihlásenie pretrvá po reštarte", C2.is_logged_in() and C2.nickname() == "Janka")
	quit()
