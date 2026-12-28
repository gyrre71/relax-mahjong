extends SceneTree
## Spustenie: godot --headless --script res://tests/test_deal.gd
func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var failures := 0
	var special_total := 0
	var special_hidden := 0
	var sources := []
	for f in DirAccess.get_files_at("res://layouts"):
		if f.ends_with(".json"):
			sources.append(JSON.parse_string(FileAccess.get_file_as_string("res://layouts/" + f)))
	var sizes := []
	for r in 100:
		var d := RandomLayout.generate(rng)
		d["name"] = "Náhodné #%d" % r
		sources.append(d)
	for data in sources:
		var pos := []
		for t in data["tiles"]:
			pos.append(Vector3(t[0], t[1], t[2]))
		var rules := SolitaireRules.new()
		rules.setup(pos)
		var ok_count := 0
		var t0 := Time.get_ticks_msec()
		var runs := 30 if not str(data["name"]).begins_with("Náhodné") else 3
		if str(data["name"]).begins_with("Náhodné"):
			sizes.append(pos.size())
		for run in runs:
			var pairs := TileDefs.full_pairs()
			SolitaireRules._shuffle(pairs, rng)
			pairs = pairs.slice(0, pos.size() / 2)
			var order := []
			var dealt := rules.deal(range(pos.size()), pairs, rng, order)
			if dealt.is_empty():
				failures += 1
				continue
			# špeciálny pár: hlboko a párovateľný len navzájom
			var present := []
			present.resize(pos.size())
			present.fill(true)
			rules.special = rules.pick_special(order, present, rng)
			special_total += 1
			if not (rules.special[0] in rules.free_indices(present)) and not (rules.special[1] in rules.free_indices(present)):
				special_hidden += 1
			var good := true
			for pr in order:
				var a: int = pr[0]
				var b: int = pr[1]
				if not (rules.is_free(a, present) and rules.is_free(b, present)):
					good = false
				var fl := []
				for k in pos.size():
					fl.append(dealt.get(k, ""))
				if rules.key_of(a, fl) != rules.key_of(b, fl):
					good = false
				present[a] = false
				present[b] = false
			if good and present.count(true) == 0:
				ok_count += 1
			else:
				failures += 1
		# počiatočné voľné kamene
		var all_present := []
		all_present.resize(pos.size())
		all_present.fill(true)
		if str(data["name"]).begins_with("Náhodné"):
			if ok_count < runs:
				print("ZLYHAL ", data["name"], " ", pos.size())
			continue
		print("%s: %d dlaždíc, %d/30 riešiteľných, voľných na štarte %d, %d ms" % [data["name"], pos.size(), ok_count, rules.free_indices(all_present).size(), Time.get_ticks_msec() - t0])
	print("špeciálny pár zakrytý na začiatku: %d/%d rozdaní" % [special_hidden, special_total])
	sizes.sort()
	print("náhodné tvary: 100 kusov, veľkosti %d – %d, medián %d" % [sizes[0], sizes[-1], sizes[50]])
	# textúry
	var missing := 0
	for th in TileDefs.THEME_ORDER:
		for f in TileDefs.NORMAL + TileDefs.FLOWERS + TileDefs.SEASONS:
			if TileDefs.texture(f, th) == null:
				missing += 1
				print("chýba ", th, "/", f)
	print("chýbajúce textúry: %d, zlyhania: %d" % [missing, failures])
	quit(1 if failures + missing > 0 else 0)
