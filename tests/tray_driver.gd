extends Node
## Test režimu Zásobník: godot --path . -- --driver=res://tests/tray_driver.gd
func shot(n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().root.get_texture().get_image().save_png(OS.get_user_data_dir() + "/tray_%s.png" % n)
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func check(name: String, cond: bool) -> void:
	print(("OK   " if cond else "FAIL ") + name)

## Jeden „rozumný“ ťah: kameň do páru k zásobníku, inak voľný pár, inak odkry otočený.
func smart_move(g) -> bool:
	var open := []
	var hid := []
	for i in g.present.size():
		if g.is_open(i):
			if g.hidden[i]:
				hid.append(i)
			else:
				open.append(i)
	for e in g.tray:
		for i in open:
			if g.rules.key_of(i, g.faces) == g.rules.key_of(e["i"], g.faces):
				g.click_tile(i); return true
	if g.tray.size() <= 2:
		for a in open.size():
			for b in range(a + 1, open.size()):
				if g.rules.key_of(open[a], g.faces) == g.rules.key_of(open[b], g.faces):
					g.click_tile(open[a]); return true
	if not hid.is_empty():
		g.click_tile(hid[0]); return true
	if g.tray.size() <= 2 and not open.is_empty():
		g.click_tile(open[0]); return true
	return false

func play_level(g) -> String:
	var guard := 0
	while g.running and guard < 600:
		guard += 1
		if g.busy > 0 or g._banner_on:
			await wait(0.05); continue
		if not smart_move(g):
			break
		await wait(0.03)
	await wait(0.5)
	return "won" if g.dialog != null and g.present.count(true) == 0 else ("lost" if g.dialog != null else "stuck")

func run(app) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tray.json"))
	await wait(0.4)
	app._refresh_menu()
	check("tlačidlo v menu: " + app.btn_tray.text, app.btn_tray.text.begins_with("Zásobník"))
	await shot("0_menu")
	app._start_tray()
	var g = app.game
	await wait(0.3)
	await shot("1_start")
	await wait(1.6)
	check("úroveň 1, bez otočených", g.level == 1 and g.hidden.count(true) == 0)
	# zakrytý kameň sa nedá vziať
	var covered := -1
	for i in g.present.size():
		if not g.is_open(i):
			covered = i; break
	if covered >= 0:
		g.click_tile(covered)
		check("zakrytý kameň ostal na doske", g.present[covered] and g.tray.is_empty())
	# tri rôzne kamene do zásobníka + screenshot
	var open := []
	var keys := {}
	for i in g.present.size():
		if g.is_open(i) and not keys.has(g.rules.key_of(i, g.faces)):
			keys[g.rules.key_of(i, g.faces)] = true
			open.append(i)
	for k in mini(3, open.size()):
		g.click_tile(open[k])
		await wait(0.3)
	check("zásobník má 3 kamene", g.tray.size() == 3)
	await shot("2_tray3")
	g.undo()
	await wait(0.4)
	check("Späť vrátil kameň", g.tray.size() == 2 and g.undo_left == 1)
	var r := await play_level(g)
	check("úroveň 1 dohraná (%s)" % r, r == "won")
	await shot("3_won")
	check("postup uložený: úroveň 2", g.progress["level"] == 2 and FileAccess.file_exists("user://tray.json"))
	# prehra: 4 rôzne kamene
	g._start_level()
	await wait(1.8)
	var seen := {}
	var picks := []
	for i in g.present.size():
		var k = g.rules.key_of(i, g.faces)
		if g.is_open(i) and not seen.has(k):
			seen[k] = true
			picks.append(i)
	for k in mini(4, picks.size()):
		g.click_tile(picks[k])
		await wait(0.3)
	await wait(0.3)
	check("plný zásobník = prehra", g.dialog != null and not g.running)
	await shot("4_lost")
	# úroveň 7 – otočené páry
	g.level = 7
	g._start_level()
	await wait(0.3)
	var nh: int = g.hidden.count(true)
	check("úroveň 7 má otočené páry (%d kameňov)" % nh, nh >= 2 and nh % 2 == 0)
	await wait(1.6)
	await shot("5_facedown")
	var hid_open := -1
	for i in g.present.size():
		if g.hidden[i] and g.is_open(i):
			hid_open = i; break
	if hid_open >= 0:
		g.click_tile(hid_open)
		await wait(0.4)
		check("klik odkryl kameň a nechal ho na doske", not g.hidden[hid_open] and g.present[hid_open] and not g.tiles[hid_open].face_down)
		await shot("6_revealed")
	r = await play_level(g)
	print("úroveň 7: ", r, " skóre ", g.score)
	await shot("7_end")
	app._on_game_request("menu")
	await wait(0.3)
	app._refresh_menu()
	print("menu: ", app.btn_tray.text)
	get_tree().quit()
