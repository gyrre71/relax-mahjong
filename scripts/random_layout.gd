class_name RandomLayout
extends RefCounted
## Generátor náhodných tvarov rozloženia.
## Spodná vrstva vznikne zo zrkadlených elíps (vždy symetrická zľava doprava),
## vyššie vrstvy sa z nej „obrusujú“ rôznymi spôsobmi, navrch niekedy príde čiapka s pol posunom.

const MIN_TILES := 40
const MAX_TILES := 72


static func generate(rng: RandomNumberGenerator) -> Dictionary:
	for attempt in 200:
		var tiles := _try(rng)
		if tiles.size() >= MIN_TILES and tiles.size() <= MAX_TILES and tiles.size() % 2 == 0:
			return {"name": "Náhodné", "tiles": tiles}
	# záloha – jednoduchý obdĺžnik
	var t := []
	for x in 10:
		for y in 6:
			t.append([x, y, 0])
	for x in range(2, 8):
		for y in range(1, 5):
			t.append([x, y, 1])
	return {"name": "Náhodné", "tiles": t}


static func _try(rng: RandomNumberGenerator) -> Array:
	var w := rng.randi_range(8, 12)
	var h := rng.randi_range(5, 8)
	var half := int(ceil(w / 2.0))
	var mirror_v := rng.randf() < 0.4

	# 1) spodná vrstva zo zrkadlených elíps
	var base := {}
	for b in rng.randi_range(3, 7):
		var cx := rng.randf_range(0, half - 1)
		var cy := rng.randf_range(0, h - 1)
		var rx := rng.randf_range(1.0, 4.5)
		var ry := rng.randf_range(0.8, 3.5)
		for x in half:
			for y in h:
				var dx := (x - cx) / rx
				var dy := (y - cy) / ry
				if dx * dx + dy * dy <= 1.0:
					_put_sym(base, x, y, w, h, mirror_v)
	# občas pridáme vodorovný pás cez stred (most medzi časťami)
	if rng.randf() < 0.5:
		var by := rng.randi_range(1, h - 2)
		for x in w:
			_put_sym(base, x, by, w, h, mirror_v)
	base = _drop_small(base, 6)
	if base.size() < 30:
		return []

	# 2) vyššie vrstvy
	var layers: Array = [base]
	var cur := base
	for z in range(1, 6):
		var mode := rng.randi_range(0, 2)
		var nxt := {}
		for p in cur:
			var x: int = p.x
			var y: int = p.y
			var l := cur.has(Vector2i(x - 1, y))
			var r := cur.has(Vector2i(x + 1, y))
			var u := cur.has(Vector2i(x, y - 1))
			var d := cur.has(Vector2i(x, y + 1))
			var keep := false
			match mode:
				0: keep = l and r and u and d      # obrúsenie zo všetkých strán
				1: keep = l and r                  # len zľava a sprava
				2: keep = u and d and (l or r)     # zhora a zdola
			if keep:
				nxt[p] = true
		if nxt.size() < 2:
			break
		layers.append(nxt)
		cur = nxt

	var tiles := []
	for z in layers.size():
		for p in layers[z]:
			tiles.append([p.x, p.y, z])

	# 3) čiapka: kameň s pol posunom na strede 2×2 bloku v osi symetrie
	var top: Dictionary = layers[layers.size() - 1]
	if w % 2 == 0 and rng.randf() < 0.7:
		var cx := w / 2 - 1
		for y in h - 1:
			var blk := [Vector2i(cx, y), Vector2i(cx + 1, y), Vector2i(cx, y + 1), Vector2i(cx + 1, y + 1)]
			if blk.all(func(q): return top.has(q)):
				tiles.append([cx + 0.5, y + 0.5, layers.size()])
				break

	# 4) príliš veľa → odober najvyššie vrstvy
	while tiles.size() > MAX_TILES:
		var zmax := 0
		for t in tiles:
			zmax = maxi(zmax, int(t[2]))
		if zmax == 0:
			return []
		tiles = tiles.filter(func(t): return int(t[2]) < zmax)

	# 5) nepárny počet → odober najvyšší nezakrytý kameň v strednom stĺpci
	if tiles.size() % 2 == 1:
		var best := -1
		for i in tiles.size():
			var t: Array = tiles[i]
			if absf(float(t[0]) - (w - 1) / 2.0) < 0.01 and (best < 0 or float(t[2]) > float(tiles[best][2])):
				best = i
		if best < 0:
			return []
		tiles.remove_at(best)
	return tiles


static func _put_sym(m: Dictionary, x: int, y: int, w: int, h: int, mirror_v: bool) -> void:
	var pts := [Vector2i(x, y), Vector2i(w - 1 - x, y)]
	if mirror_v:
		pts.append(Vector2i(x, h - 1 - y))
		pts.append(Vector2i(w - 1 - x, h - 1 - y))
	for p in pts:
		if p.x >= 0 and p.x < w and p.y >= 0 and p.y < h:
			m[p] = true


static func _drop_small(m: Dictionary, min_size: int) -> Dictionary:
	var seen := {}
	var out := {}
	for start in m:
		if seen.has(start):
			continue
		var comp := {}
		var stack := [start]
		seen[start] = true
		while not stack.is_empty():
			var p: Vector2i = stack.pop_back()
			comp[p] = true
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = p + d
				if m.has(q) and not seen.has(q):
					seen[q] = true
					stack.append(q)
		if comp.size() >= min_size:
			for p in comp:
				out[p] = true
	return out


## Najviac kameňov na ploche – väčšie tvary sa zmenšia, aby kamene neboli malé.
const FIT_MAX := 72


## Zmenší rozloženie na najviac max_tiles kameňov: odoberá spodnú vrstvu
## (vyššie vrstvy klesnú o poschodie nižšie), takže sa zmenší aj pôdorys a kamene
## na obrazovke budú väčšie. Výsledok má vždy párny počet kameňov.
static func fit(tiles: Array, max_tiles := FIT_MAX) -> Array:
	var t := []
	for a in tiles:
		t.append([a[0], a[1], a[2]])
	while t.size() > max_tiles:
		var top := 0
		for a in t:
			top = maxi(top, int(a[2]))
		if top == 0:
			break
		var nt := []
		for a in t:
			if int(a[2]) > 0:
				nt.append([a[0], a[1], int(a[2]) - 1])
		t = nt
	# ak je stále priveľa (jedna vrstva), necháme kamene najbližšie k stredu
	if t.size() > max_tiles:
		var c := _center(t)
		t.sort_custom(func(a, b): return Vector2(a[0], a[1]).distance_to(c) < Vector2(b[0], b[1]).distance_to(c))
		t = t.slice(0, max_tiles)
	if t.size() % 2 == 1:
		# odober kameň z najvyššej vrstvy najďalej od stredu
		var c2 := _center(t)
		var best := -1
		for i in t.size():
			if best < 0 or int(t[i][2]) > int(t[best][2]) or (int(t[i][2]) == int(t[best][2]) \
					and Vector2(t[i][0], t[i][1]).distance_to(c2) > Vector2(t[best][0], t[best][1]).distance_to(c2)):
				best = i
		t.remove_at(best)
	return t


static func _center(t: Array) -> Vector2:
	var s := Vector2.ZERO
	for a in t:
		s += Vector2(a[0], a[1])
	return s / maxf(1.0, t.size())
