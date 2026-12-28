class_name Settings
extends RefCounted
## Nastavenia hráča (sada kameňov, efekty, zvuk) – ukladajú sa do user://settings.json.

const PATH := "user://settings.json"
const EFFECTS := ["sparkle", "confetti", "simple", "none"]
const EFFECT_NAMES := {"sparkle": "Iskry", "confetti": "Konfety", "simple": "Jednoduché", "none": "Bez efektov"}

static var theme := "classic"
static var effects := "sparkle"
static var sound := true
static var background := "auto"   # "auto" = podľa sady kameňov, inak id z UiStyle.BACKGROUNDS
static var dim_blocked := true
static var _loaded := false


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			theme = str(d.get("theme", theme))
			effects = str(d.get("effects", effects))
			sound = bool(d.get("sound", sound))
			background = str(d.get("background", background))
			dim_blocked = bool(d.get("dim_blocked", dim_blocked))
	if not TileDefs.THEMES.has(theme):
		theme = "classic"
	if not effects in EFFECTS:
		effects = "sparkle"
	apply()


static func save_settings() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"theme": theme, "effects": effects, "sound": sound,
			"background": background, "dim_blocked": dim_blocked}))
	LocalData.mark("settings")
	apply()


static func apply() -> void:
	TileDefs.set_theme(theme)
	RenderingServer.set_default_clear_color(Color(TileDefs.theme()["bg"]))
