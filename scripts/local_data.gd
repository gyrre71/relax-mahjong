class_name LocalData
extends RefCounted
## Údaje hráča uložené v zariadení a ich synchronizácia s cloudom.
## Každá časť má časovú značku poslednej zmeny; pri zlúčení vyhrá novšia.
## Rekordy (stats) sa zlučujú po položkách (najlepší čas, najvyššie skóre).

const META_PATH := "user://sync_meta.json"
const SECTIONS := {
	"inventory": "user://inventory.json",
	"settings": "user://settings.json",
	"stats": "user://stats.json",
	"save_free": "user://savegame.json",
	"save_challenge": "user://challenge_save.json",
	"tray": "user://tray.json",
}


static func _meta() -> Dictionary:
	if FileAccess.file_exists(META_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
		if d is Dictionary:
			if not d.has("sections"):
				d["sections"] = {}
			return d
	return {"owner": "", "sections": {}}


static func _write_meta(m: Dictionary) -> void:
	var f := FileAccess.open(META_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(m))


## Zavolaj vždy, keď sa časť zmení (aj keď sa súbor zmaže – napr. dohraná hra).
static func mark(section: String) -> void:
	var m := _meta()
	m["sections"][section] = Time.get_unix_time_from_system()
	_write_meta(m)


## Časť existuje, ale nemá prednosť pred cloudom (napr. štartovací darček na novom zariadení).
static func mark_zero(section: String) -> void:
	var m := _meta()
	m["sections"][section] = 0.0
	_write_meta(m)


static func owner() -> String:
	return str(_meta().get("owner", ""))


static func _read(path: String):
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## Všetky miestne údaje v jednom balíku.
static func export_all() -> Dictionary:
	var m := _meta()
	var times := {}
	var out := {}
	for sec in SECTIONS:
		var path: String = SECTIONS[sec]
		out[sec] = _read(path)
		var t := float(m["sections"].get(sec, 0.0))
		if not m["sections"].has(sec) and FileAccess.file_exists(path):
			t = float(FileAccess.get_modified_time(path))   # údaje spred zapnutia synchronizácie
		times[sec] = t
	out["times"] = times
	return out


## Zlúčenie miestneho a cloudového balíka.
static func merge(local: Dictionary, remote: Dictionary) -> Dictionary:
	var out := {"times": {}}
	var lt: Dictionary = local.get("times", {})
	var rt: Dictionary = remote.get("times", {})
	for sec in SECTIONS:
		var a := float(lt.get(sec, 0.0))
		var b := float(rt.get(sec, 0.0))
		if sec == "stats":
			out[sec] = merge_stats(local.get(sec), remote.get(sec))
			out["times"][sec] = maxf(a, b)
		elif b > a:
			out[sec] = remote.get(sec)
			out["times"][sec] = b
		else:
			out[sec] = local.get(sec)
			out["times"][sec] = a
	return out


static func merge_stats(a, b) -> Dictionary:
	var out := {}
	for src in [a, b]:
		if not (src is Dictionary):
			continue
		for key in src:
			var r: Dictionary = src[key]
			if not out.has(key):
				out[key] = r.duplicate()
				continue
			var o: Dictionary = out[key]
			o["wins"] = maxi(int(o.get("wins", 0)), int(r.get("wins", 0)))
			o["best_score"] = maxi(int(o.get("best_score", 0)), int(r.get("best_score", 0)))
			var t1 := float(o.get("best_time", 0.0))
			var t2 := float(r.get("best_time", 0.0))
			if t1 <= 0.0 or (t2 > 0.0 and t2 < t1):
				o["best_time"] = t2
	return out


## Zapíše balík do zariadenia a znovu načíta nastavenia a sklad. Vráti true, ak sa niečo zmenilo.
static func import_all(data: Dictionary, new_owner: String) -> bool:
	var changed := false
	var m := _meta()
	for sec in SECTIONS:
		var path: String = SECTIONS[sec]
		var val = data.get(sec)
		var cur = _read(path)
		if JSON.stringify(val, "", true) == JSON.stringify(cur, "", true):
			continue
		changed = true
		if val == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		else:
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify(val))
	var times: Dictionary = data.get("times", {})
	for sec in SECTIONS:
		m["sections"][sec] = float(times.get(sec, 0.0))
	m["owner"] = new_owner
	_write_meta(m)
	if changed:
		Rewards._loaded = false
		Rewards.load_inv()
		Settings._loaded = false
		Settings.load_settings()
	return changed


## Údaje iného účtu v zariadení: začni načisto (sklad dostane štartovací darček).
static func reset_for_new_owner(new_owner: String) -> void:
	for sec in SECTIONS:
		var path: String = SECTIONS[sec]
		if FileAccess.file_exists(path) and sec != "settings":
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_write_meta({"owner": new_owner, "sections": {}})
	Rewards._loaded = false
	Rewards.load_inv()
