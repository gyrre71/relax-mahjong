class_name Rewards
extends RefCounted
## Pomocníci, ktoré hráč získava za dohrané hry a používa v ďalších hrách.
## Ukladajú sa do user://inventory.json.

const PATH := "user://inventory.json"
const ITEMS := ["hint", "shuffle", "magnet"]
const NAMES := {"hint": "Nápoveda zdarma", "shuffle": "Zamiešanie zdarma", "magnet": "Magnet", "time": "+30 s"}
const SHORT := {"hint": "Nápoveda", "shuffle": "Zamiešanie", "magnet": "Magnet", "time": "+30 s"}
const WEIGHTS := {"hint": 40, "shuffle": 33, "magnet": 27}
const STARTER := {"hint": 3, "shuffle": 1, "magnet": 1}   # darček pre nového hráča

const GEMS_PER_GIFT := 100
## darček: čo si hráč môže vybrať po každých 100 drahokamoch
const GIFTS := [["hint", 3], ["shuffle", 2], ["magnet", 2]]

static var items := {}
static var _loaded := false


static func load_inv() -> void:
	if _loaded:
		return
	_loaded = true
	items = {}
	if FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			for k in ITEMS:
				items[k] = int(d.get(k, 0))
			# „+30 s“ už neexistuje (Výzva nemá časový limit) – zmení sa na nápovedy
			items["hint"] += int(d.get("time", 0))
			items["gems"] = int(d.get("gems", 0))
			items["gifts"] = int(d.get("gifts", 0))
			return
	items = STARTER.duplicate()
	items["gems"] = 0
	items["gifts"] = 0
	# štartovací darček sa uloží s nulovou časovou značkou – sklad z cloudu (iné zariadenie) má prednosť
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(items))
	LocalData.mark_zero("inventory")


static func save_inv() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(items))
	LocalData.mark("inventory")


static func count(id: String) -> int:
	load_inv()
	return int(items.get(id, 0))


static func use(id: String) -> bool:
	if count(id) <= 0:
		return false
	items[id] = count(id) - 1
	save_inv()
	return true


static func add(id: String, n := 1) -> void:
	items[id] = count(id) + n
	save_inv()


## Náhodne vyberie n odmien podľa váh a pridá ich do skladu. Vráti zoznam id.
static func grant_random(rng: RandomNumberGenerator, n: int) -> Array:
	var out := []
	var total := 0
	for k in ITEMS:
		total += WEIGHTS[k]
	for i in n:
		var r := rng.randi_range(1, total)
		for k in ITEMS:
			r -= WEIGHTS[k]
			if r <= 0:
				out.append(k)
				add(k)
				break
	return out


static func names_of(ids: Array) -> String:
	var parts := []
	for k in ids:
		parts.append(NAMES[k])
	return ", ".join(parts)


static func summary() -> String:
	var parts := []
	for k in ITEMS:
		parts.append("%s %d" % [SHORT[k], count(k)])
	return " · ".join(parts) + " · Drahokamy %d/%d" % [gems(), GEMS_PER_GIFT]



static func gems() -> int:
	load_inv()
	return int(items.get("gems", 0))


static func gifts() -> int:
	load_inv()
	return int(items.get("gifts", 0))


## Pridá drahokamy; každých 100 sa premení na jeden darček na výber. Vráti počet nových darčekov.
static func add_gems(n: int) -> int:
	var total := gems() + n
	var new_gifts := total / GEMS_PER_GIFT
	items["gems"] = total % GEMS_PER_GIFT
	items["gifts"] = gifts() + new_gifts
	save_inv()
	return new_gifts


static func take_gift(id: String, amount: int) -> void:
	if gifts() <= 0:
		return
	items["gifts"] = gifts() - 1
	add(id, amount)
