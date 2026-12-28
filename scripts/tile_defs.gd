class_name TileDefs
extends RefCounted
## Definícia sady 144 kameňov: 34 bežných motívov po 4 kusoch + 4 kvety + 4 ročné obdobia.

const NORMAL := [
	"Man1", "Man2", "Man3", "Man4", "Man5", "Man6", "Man7", "Man8", "Man9",
	"Pin1", "Pin2", "Pin3", "Pin4", "Pin5", "Pin6", "Pin7", "Pin8", "Pin9",
	"Sou1", "Sou2", "Sou3", "Sou4", "Sou5", "Sou6", "Sou7", "Sou8", "Sou9",
	"Ton", "Nan", "Shaa", "Pei",   # vetry: východ, juh, západ, sever
	"Chun", "Hatsu", "Haku",       # draky: červený, zelený, biely
]
const FLOWERS := ["Flower1", "Flower2", "Flower3", "Flower4"]
const SEASONS := ["Season1", "Season2", "Season3", "Season4"]

## Sady kameňov: priečinok s motívmi + farby tela kameňa a stola.
const THEMES := {
	"classic": {"name": "Klasické", "dir": "res://assets/tiles",
		"face": "fbf7ee", "border": "9c8662", "mid": "d9c9a3", "side": "8a6d45", "side_border": "5b4528",
		"sel": "ffe07a", "sel_border": "c48a00", "hint": "b9f6ca", "hint_border": "2e7d32",
		"radius": 9, "bg": "263f33", "accent": "ffd54f"},
	"bold": {"name": "Veľké symboly", "dir": "res://assets/tiles/bold", "pad": 0.04,
		"face": "fbf5e6", "border": "c9b48a", "mid": "efe0bd", "side": "1f7a4d", "side_border": "0f4d2e",
		"sel": "ffe680", "sel_border": "e0a100", "hint": "c8f7c5", "hint_border": "1f8a4c",
		"radius": 12, "bg": "1d5c38", "accent": "ffd166"},
	"ivory": {"name": "Slonovina", "dir": "res://assets/tiles/ivory", "pad": 0.03,
		"face": "f7efdc", "border": "d6c29a", "mid": "e9d8b2", "side": "b3936a", "side_border": "8a6d45",
		"sel": "ffe9a8", "sel_border": "d4a017", "hint": "d6f5d0", "hint_border": "2e8b57",
		"radius": 16, "bg": "4a2a14", "accent": "ffd166"},
	"jade": {"name": "Jadeit", "dir": "res://assets/tiles/jade", "pad": 0.03, "face_tex": "res://assets/tiles/jade/_face.png",
		"face": "2d6640", "border": "1b4529", "mid": "1f4f33", "side": "123020", "side_border": "081a10",
		"sel": "ffe08a", "sel_border": "ffd166", "hint": "8affb0", "hint_border": "3dff8a",
		"radius": 13, "bg": "18321f", "accent": "ffd166"},
	"porcelain": {"name": "Modrý porcelán", "dir": "res://assets/tiles/porcelain", "pad": 0.03, "face_tex": "res://assets/tiles/porcelain/_face.png",
		"face": "f4f7fb", "border": "b9c6de", "mid": "d7dff0", "side": "1e3a8a", "side_border": "102563",
		"sel": "fff1a8", "sel_border": "e0a100", "hint": "c8f7c5", "hint_border": "1f8a4c",
		"radius": 15, "bg": "0f1c3a", "accent": "60a5fa"},
	"neon": {"name": "Neón", "dir": "res://assets/tiles/neon", "pad": 0.03, "face_tex": "res://assets/tiles/neon/_face.png",
		"face": "1a1c21", "border": "3b404b", "mid": "0f1013", "side": "060708", "side_border": "000000",
		"sel": "ff4fd8", "sel_border": "ff4fd8", "hint": "3dff8a", "hint_border": "3dff8a",
		"radius": 13, "bg": "0b0820", "accent": "2ee6ff"},
	"modern": {"name": "Moderné", "dir": "res://assets/tiles/modern",
		"face": "ffffff", "border": "cbd5e1", "mid": "e2e8f0", "side": "94a3b8", "side_border": "64748b",
		"sel": "fef3c7", "sel_border": "f59e0b", "hint": "dcfce7", "hint_border": "16a34a",
		"radius": 14, "bg": "1e293b", "accent": "38bdf8"},
	"symbols": {"name": "Symboly", "dir": "res://assets/tiles/symbols",
		"face": "fffdf7", "border": "e5d3b3", "mid": "f1e3c7", "side": "c7a26b", "side_border": "9a7748",
		"sel": "fff3b0", "sel_border": "f59e0b", "hint": "d9f99d", "hint_border": "65a30d",
		"radius": 16, "bg": "3b2f5c", "accent": "f472b6"},
	"dark": {"name": "Klasické tmavé", "dir": "res://assets/tiles/dark",
		"face": "2a2d33", "border": "4a4f58", "mid": "1b1d21", "side": "0d0e10", "side_border": "000000",
		"sel": "6b5310", "sel_border": "ffcc33", "hint": "14532d", "hint_border": "4ade80",
		"radius": 9, "bg": "161a20", "accent": "f5a623"},
}
const THEME_ORDER := ["classic", "ivory", "jade", "porcelain", "neon", "bold", "modern", "symbols", "dark"]

static var theme_id := "classic"
static var _tex_cache := {}


static var _face_cache := {}


## Textúra líca (mramor, porcelán…), ak ju sada má.
static func face_texture(id := "") -> Texture2D:
	var key := id if id != "" else theme_id
	if not _face_cache.has(key):
		var path: String = theme(key).get("face_tex", "")
		_face_cache[key] = load(path) if path != "" else null
	return _face_cache[key]


static func theme(id := "") -> Dictionary:
	var key := id if id != "" else theme_id
	return THEMES.get(key, THEMES["classic"])


static func set_theme(id: String) -> void:
	if THEMES.has(id):
		theme_id = id


## Kľúč zhody: dva kamene sa dajú spárovať, ak majú rovnaký kľúč.
## Ľubovoľný kvet ide s ľubovoľným kvetom, obdobie s obdobím.
static func match_key(face: String) -> String:
	if face.begins_with("Flower"):
		return "flower"
	if face.begins_with("Season"):
		return "season"
	return face


## Všetkých 72 párov plnej sady.
static func full_pairs() -> Array:
	var pairs := []
	for f in NORMAL:
		pairs.append([f, f])
		pairs.append([f, f])
	pairs.append([FLOWERS[0], FLOWERS[1]])
	pairs.append([FLOWERS[2], FLOWERS[3]])
	pairs.append([SEASONS[0], SEASONS[1]])
	pairs.append([SEASONS[2], SEASONS[3]])
	return pairs


## Zoskupí zoznam motívov do párov podľa kľúča zhody (pri zamiešaní).
static func pairs_from_faces(faces: Array) -> Array:
	var groups := {}
	for f in faces:
		var k := match_key(f)
		if not groups.has(k):
			groups[k] = []
		groups[k].append(f)
	var pairs := []
	for k in groups:
		var g: Array = groups[k]
		var i := 0
		while i + 1 < g.size():
			pairs.append([g[i], g[i + 1]])
			i += 2
	return pairs


static func texture(face: String, id := "") -> Texture2D:
	var key := (id if id != "" else theme_id) + "/" + face
	if not _tex_cache.has(key):
		var file := "HakuFrame" if face == "Haku" else face
		_tex_cache[key] = load("%s/%s.png" % [theme(id)["dir"], file])
	return _tex_cache[key]
