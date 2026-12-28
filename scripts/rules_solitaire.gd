class_name SolitaireRules
extends RefCounted
## Pravidlá klasického mahjong solitaire.
## Kameň je voľný, ak naň nič neprekrýva a má voľnú ľavú ALEBO pravú stranu.

const EPS := 0.01

var positions: Array = []   # Vector3(x, y, z) v jednotkách kameňa
var above: Array = []       # indexy kameňov, ktoré ležia nad daným kameňom
var left: Array = []        # susedia vľavo v tej istej vrstve
var right: Array = []       # susedia vpravo v tej istej vrstve
var special: Array = []     # indexy špeciálneho páru – párujú sa len navzájom


func setup(p: Array) -> void:
	positions = p
	var n := positions.size()
	above.resize(n)
	left.resize(n)
	right.resize(n)
	for i in n:
		above[i] = []
		left[i] = []
		right[i] = []
	for i in n:
		var a: Vector3 = positions[i]
		for j in n:
			if i == j:
				continue
			var b: Vector3 = positions[j]
			var dx := b.x - a.x
			var dy := b.y - a.y
			if absf(dy) > 1.0 - EPS:
				continue
			if b.z > a.z + EPS:
				if absf(dx) < 1.0 - EPS:
					above[i].append(j)
			elif absf(b.z - a.z) < EPS:
				if absf(dx + 1.0) < EPS:
					left[i].append(j)
				elif absf(dx - 1.0) < EPS:
					right[i].append(j)


func is_free(i: int, present: Array) -> bool:
	for j in above[i]:
		if present[j]:
			return false
	var left_blocked := false
	for j in left[i]:
		if present[j]:
			left_blocked = true
			break
	if not left_blocked:
		return true
	for j in right[i]:
		if present[j]:
			return false
	return true


func free_indices(present: Array) -> Array:
	var out := []
	for i in positions.size():
		if present[i] and is_free(i, present):
			out.append(i)
	return out


## Všetky práve dostupné páry [i, j].
func available_pairs(present: Array, faces: Array) -> Array:
	var free := free_indices(present)
	var by_key := {}
	for i in free:
		var k := key_of(i, faces)
		if not by_key.has(k):
			by_key[k] = []
		by_key[k].append(i)
	var out := []
	for k in by_key:
		var g: Array = by_key[k]
		for a in g.size():
			for b in range(a + 1, g.size()):
				out.append([g[a], g[b]])
	return out


## Riešiteľné rozdanie: simulujeme hru odzadu – opakovane vyberieme
## dva voľné kamene, dáme im pár motívov a odstránime ich.
## Vráti {index: motív} alebo {} ak sa nepodarí.
func deal(indices: Array, pairs: Array, rng: RandomNumberGenerator, order: Array = [], attempts := 400) -> Dictionary:
	if indices.size() != pairs.size() * 2:
		push_error("deal: počet pozícií nesedí s počtom párov")
		return {}
	for attempt in attempts:
		var present := []
		present.resize(positions.size())
		present.fill(false)
		for i in indices:
			present[i] = true
		var pool := pairs.duplicate()
		_shuffle(pool, rng)
		var result := {}
		var ok := true
		order.clear()
		for step in pairs.size():
			var free := free_indices(present)
			if free.size() < 2:
				ok = false
				break
			var a: int = free[rng.randi_range(0, free.size() - 1)]
			var b: int = a
			while b == a:
				b = free[rng.randi_range(0, free.size() - 1)]
			var pair: Array = pool[step]
			result[a] = pair[0]
			result[b] = pair[1]
			present[a] = false
			present[b] = false
			order.append([a, b])
		if ok:
			return result
	return {}


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t


## Kľúč zhody kameňa na pozícii i (špeciálne kamene majú vlastný kľúč).
func key_of(i: int, faces: Array) -> String:
	if i in special:
		return "*special*"
	return TileDefs.match_key(faces[i])


## Vyberie špeciálny pár hlboko v rozložení: z posledných 40 % odstránení v riešení
## a pokiaľ sa dá, z kameňov, ktoré na začiatku nie sú voľné.
func pick_special(order: Array, present: Array, rng: RandomNumberGenerator) -> Array:
	var n := order.size()
	if n == 0:
		return []
	var start_free := free_indices(present)
	var cands := []
	var from := int(n * 0.6)
	if from >= n:
		from = n - 1
	for k in range(from, n):
		var pr: Array = order[k]
		if not (pr[0] in start_free) and not (pr[1] in start_free):
			cands.append(pr)
	if cands.is_empty():
		cands = order.slice(from)
	var pr: Array = cands[rng.randi_range(0, cands.size() - 1)]
	return [int(pr[0]), int(pr[1])]
