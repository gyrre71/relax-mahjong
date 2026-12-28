extends Node
## Autoload "Cloud": prihlásenie hráča a online rebríček cez Supabase (REST, bez pluginov).
## Všetky funkcie sú asynchrónne – volaj ich s `await`. Vracajú Dictionary s kľúčmi
## ok (bool) a pri chybe error (text pre hráča).

signal auth_changed
signal synced(changed: bool)   # po synchronizácii údajov hráča; changed = v zariadení sa niečo zmenilo

var _syncing := false
var _quitting := false

const SESSION_PATH := "user://session.json"
const PENDING_PATH := "user://pending_scores.json"

var url := ""
var anon_key := ""
var session := {}   # access_token, refresh_token, expires_at, user_id, email, nickname
var pending: Array = []


func _ready() -> void:
	url = CloudConfig.SUPABASE_URL
	anon_key = CloudConfig.SUPABASE_ANON_KEY
	# pre testy: prepísanie cez premenné prostredia
	if OS.get_environment("MAHJONG_CLOUD_URL") != "":
		url = OS.get_environment("MAHJONG_CLOUD_URL")
		anon_key = OS.get_environment("MAHJONG_CLOUD_KEY")
	url = url.strip_edges().trim_suffix("/")
	_load_json_into_session()
	_load_pending()
	get_tree().set_auto_accept_quit(false)
	if is_logged_in():
		_startup_sync()


func _startup_sync() -> void:
	await refresh_if_needed()
	await flush_pending()
	await sync()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_sync_after_frame()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit_after_sync()


func _sync_after_frame() -> void:
	await get_tree().process_frame   # najprv nech sa hra stihne uložiť
	await sync()


## Pri zatvorení hry: ulož do cloudu (najviac 4 s), potom ukonči.
func _quit_after_sync() -> void:
	if _quitting:
		return
	_quitting = true
	if is_logged_in() and is_configured():
		await get_tree().process_frame
		var done := [false]
		get_tree().create_timer(4.0).timeout.connect(func(): done[0] = true)
		var job := func():
			await sync(true)
			done[0] = true
		job.call()
		while not done[0]:
			await get_tree().process_frame
	get_tree().quit()


func is_configured() -> bool:
	return url != "" and anon_key != "" and not url.contains("TVOJ") and not anon_key.contains("TVOJ")


func is_logged_in() -> bool:
	return session.has("refresh_token")


func nickname() -> String:
	return str(session.get("nickname", ""))


func user_id() -> String:
	return str(session.get("user_id", ""))


func pending_count() -> int:
	return pending.size()


# ------------------------------------------------------------ účet

func sign_up(email: String, password: String, nick: String) -> Dictionary:
	if not is_configured():
		return _not_configured()
	nick = nick.strip_edges()
	if nick.length() < 3 or nick.length() > 20:
		return {"ok": false, "error": "Prezývka musí mať 3 až 20 znakov."}
	if password.length() < 6:
		return {"ok": false, "error": "Heslo musí mať aspoň 6 znakov."}
	var check := await _request(HTTPClient.METHOD_GET,
		"/rest/v1/profiles?select=id&nickname=eq." + nick.uri_encode(), null, false)
	if check["ok"] and check["data"] is Array and not check["data"].is_empty():
		return {"ok": false, "error": "Prezývka „%s“ je už obsadená." % nick}
	var res := await _request(HTTPClient.METHOD_POST, "/auth/v1/signup",
		{"email": email.strip_edges(), "password": password, "data": {"nickname": nick}}, false)
	if not res["ok"]:
		return res
	var d = res["data"]
	if d is Dictionary and d.has("access_token"):
		_set_session(d)
		session["nickname"] = nick
		_save_session()
		await flush_pending()
		await sync()
		auth_changed.emit()
		return {"ok": true, "needs_confirm": false}
	return {"ok": true, "needs_confirm": true}


func sign_in(email: String, password: String) -> Dictionary:
	if not is_configured():
		return _not_configured()
	var res := await _request(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=password",
		{"email": email.strip_edges(), "password": password}, false)
	if not res["ok"]:
		return res
	_set_session(res["data"])
	await _fetch_nickname()
	_save_session()
	await flush_pending()
	await sync()
	auth_changed.emit()
	return {"ok": true}


func sign_out() -> void:
	if is_logged_in() and is_configured():
		await _request(HTTPClient.METHOD_POST, "/auth/v1/logout", {}, true)
	session = {}
	if FileAccess.file_exists(SESSION_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION_PATH))
	auth_changed.emit()


## Obnoví prístupový token, ak čoskoro vyprší. Pri neplatnom tokene hráča odhlási.
func refresh_if_needed() -> bool:
	if not is_logged_in() or not is_configured():
		return false
	var now := Time.get_unix_time_from_system()
	if float(session.get("expires_at", 0)) - now > 60.0:
		return true
	var res := await _request(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=refresh_token",
		{"refresh_token": session["refresh_token"]}, false)
	if res["ok"]:
		var nick := nickname()
		_set_session(res["data"])
		if nick != "":
			session["nickname"] = nick
		_save_session()
		return true
	if int(res["code"]) in [400, 401, 403]:
		session = {}
		_save_session()
		auth_changed.emit()
	return false


func _fetch_nickname() -> void:
	var res := await _request(HTTPClient.METHOD_GET,
		"/rest/v1/profiles?select=nickname&id=eq." + user_id(), null, true)
	if res["ok"] and res["data"] is Array and not res["data"].is_empty():
		session["nickname"] = res["data"][0]["nickname"]


# ------------------------------------------------------------ skóre

## Odošle výsledok výzvy. Ak hráč nie je prihlásený alebo nie je internet,
## výsledok sa odloží a odošle sa neskôr (po prihlásení / pri ďalšom spustení).
func submit_score(score: int, boards: int, duration_s: int) -> Dictionary:
	var entry := {"score": score, "boards": boards, "duration_s": duration_s,
		"played_at": Time.get_unix_time_from_system()}
	if not is_configured():
		_add_pending(entry)
		return {"ok": false, "pending": true, "error": "Cloud nie je nastavený – skóre zostalo v zariadení."}
	if not is_logged_in():
		_add_pending(entry)
		return {"ok": false, "pending": true, "error": "Nie si prihlásený – skóre sa odošle po prihlásení."}
	var res := await _post_score(entry)
	if not res["ok"]:
		var code := int(res["code"])
		if code == 0:
			_add_pending(entry)
			res["pending"] = true
			res["error"] = "Bez pripojenia – skóre sa odošle neskôr."
		elif not _is_bad_data(code):
			# chyba servera alebo práv – výsledok si odložíme a skúsime znova
			_add_pending(entry)
			res["pending"] = true
			res["error"] = "Server výsledok odmietol (%d: %s) – skúsim to znova neskôr." % [code, str(res.get("error", ""))]
	return res


## Chyby, pri ktorých opakovanie nepomôže (neplatné údaje).
func _is_bad_data(code: int) -> bool:
	return code in [400, 409, 422]


func _post_score(entry: Dictionary) -> Dictionary:
	await refresh_if_needed()
	if not is_logged_in():
		return {"ok": false, "code": 401, "error": "Prihlásenie vypršalo – prihlás sa znova."}
	return await _request(HTTPClient.METHOD_POST, "/rest/v1/scores",
		{"user_id": user_id(), "score": entry["score"], "boards": entry["boards"], "duration_s": entry["duration_s"]},
		true, ["Prefer: return=minimal"])


func flush_pending() -> int:
	if not is_logged_in() or not is_configured() or pending.is_empty():
		return 0
	var sent := 0
	var left := []
	for e in pending:
		var res := await _post_score(e)
		if res["ok"]:
			sent += 1
		elif not _is_bad_data(int(res["code"])):
			left.append(e)   # bez internetu alebo chyba servera – skúsime neskôr
		# neplatné dáta – záznam zahodíme
	pending = left
	_save_pending()
	return sent


func get_leaderboard(limit := 50) -> Dictionary:
	if not is_configured():
		return _not_configured()
	return await _request(HTTPClient.METHOD_GET,
		"/rest/v1/leaderboard?select=user_id,nickname,total_score,games,best_level&order=total_score.desc,last_played.asc&limit=%d" % limit,
		null, false)


## Poradie podľa celkového skóre (1 = najlepšie).
func get_rank(total: int) -> int:
	if not is_configured():
		return -1
	var res := await _request(HTTPClient.METHOD_GET,
		"/rest/v1/leaderboard?select=user_id&total_score=gt.%d&limit=1" % total, null, false,
		["Prefer: count=exact"])
	if not res["ok"]:
		return -1
	for h: String in res["headers"]:
		if h.to_lower().begins_with("content-range:"):
			var t: String = h.get_slice("/", 1).strip_edges()
			if t.is_valid_int():
				return int(t) + 1
	return -1


## Riadok prihláseného hráča v rebríčku a jeho poradie: {ok, row, rank}.
func get_my_standing() -> Dictionary:
	if not is_configured() or not is_logged_in():
		return {"ok": false}
	var res := await _request(HTTPClient.METHOD_GET,
		"/rest/v1/leaderboard?select=user_id,nickname,total_score,games,best_level&user_id=eq.%s" % user_id(),
		null, false)
	if not res["ok"] or not (res["data"] is Array) or res["data"].is_empty():
		return {"ok": false}
	var row: Dictionary = res["data"][0]
	var rank := await get_rank(int(row.get("total_score", 0)))
	return {"ok": rank > 0, "row": row, "rank": rank}


# ------------------------------------------------------------ synchronizácia údajov

## Stiahne údaje hráča z cloudu, zlúči ich s tými v zariadení a nahrá výsledok späť.
## force = synchronizuj aj počas inej synchronizácie (pri zatváraní).
func sync(force := false) -> Dictionary:
	if not is_logged_in() or not is_configured():
		return {"ok": false, "error": "neprihlásený"}
	if _syncing and not force:
		return {"ok": false, "error": "prebieha"}
	_syncing = true
	var res := await _sync_inner()
	_syncing = false
	if res.get("ok", false):
		synced.emit(bool(res.get("changed", false)))
	return res


func _sync_inner() -> Dictionary:
	await refresh_if_needed()
	if not is_logged_in():
		return {"ok": false}
	var uid := user_id()
	var got := await _request(HTTPClient.METHOD_GET,
		"/rest/v1/player_data?select=data&user_id=eq." + uid, null, true)
	if not got["ok"]:
		return got
	var remote = null
	if got["data"] is Array and not got["data"].is_empty():
		remote = got["data"][0].get("data")
		if not (remote is Dictionary):
			remote = null
	var owner := LocalData.owner()
	var changed := false
	var to_upload: Dictionary
	if owner != "" and owner != uid:
		# v zariadení sú údaje iného účtu – nemiešať
		if remote != null:
			changed = LocalData.import_all(remote, uid)
			return {"ok": true, "changed": changed}
		LocalData.reset_for_new_owner(uid)
		changed = true
		to_upload = LocalData.export_all()
	elif remote == null:
		to_upload = LocalData.export_all()
		LocalData.import_all(to_upload, uid)   # len nastaví vlastníka
	else:
		var merged := LocalData.merge(LocalData.export_all(), remote)
		changed = LocalData.import_all(merged, uid)
		if JSON.stringify(merged, "", true) == JSON.stringify(remote, "", true):
			return {"ok": true, "changed": changed}
		to_upload = merged
	var put := await _request(HTTPClient.METHOD_POST, "/rest/v1/player_data?on_conflict=user_id",
		{"user_id": uid, "data": to_upload}, true, ["Prefer: resolution=merge-duplicates,return=minimal"])
	return {"ok": put["ok"], "changed": changed, "error": put.get("error", "")}


# ------------------------------------------------------------ HTTP

func _request(method: int, path: String, body = null, auth := true, extra_headers: Array = []) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 15.0
	add_child(http)
	var token := str(session.get("access_token", "")) if auth else ""
	var headers := PackedStringArray([
		"apikey: " + anon_key,
		"Authorization: Bearer " + (token if token != "" else anon_key),
		"Content-Type: application/json",
	])
	for h in extra_headers:
		headers.append(h)
	var data := "" if body == null else JSON.stringify(body)
	var err := http.request(url + path, headers, method, data)
	if err != OK:
		http.queue_free()
		return {"ok": false, "code": 0, "error": "Požiadavku sa nepodarilo odoslať.", "data": null, "headers": PackedStringArray()}
	var res: Array = await http.request_completed
	http.queue_free()
	var result: int = res[0]
	var code: int = res[1]
	var resp_headers: PackedStringArray = res[2]
	var text: String = (res[3] as PackedByteArray).get_string_from_utf8()
	var parsed = JSON.parse_string(text) if text.strip_edges() != "" else null
	if result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": 0, "error": "Server je nedostupný – skontroluj internet.", "data": null, "headers": resp_headers}
	if code >= 200 and code < 300:
		return {"ok": true, "code": code, "data": parsed, "headers": resp_headers}
	return {"ok": false, "code": code, "error": _error_text(parsed, code), "data": parsed, "headers": resp_headers}


func _error_text(d, code: int) -> String:
	var msg := ""
	if d is Dictionary:
		for k in ["msg", "error_description", "message", "error"]:
			if d.has(k) and str(d[k]) != "":
				msg = str(d[k])
				break
	var low := msg.to_lower()
	if low.contains("invalid login"):
		return "Nesprávny e-mail alebo heslo."
	if low.contains("not confirmed"):
		return "E-mail ešte nie je potvrdený – klikni na odkaz v e-maile."
	if low.contains("already registered") or low.contains("already been registered"):
		return "Tento e-mail je už zaregistrovaný."
	if low.contains("password"):
		return "Heslo je príliš slabé (aspoň 6 znakov)."
	if low.contains("valid email") or low.contains("invalid format"):
		return "Neplatný e-mail."
	if low.contains("rate limit"):
		return "Príliš veľa pokusov – skús to o chvíľu."
	if low.contains("database error saving new user"):
		return "Prezývka je už obsadená."
	if msg == "":
		return "Chyba servera (%d)." % code
	return msg


# ------------------------------------------------------------ úložisko

func _set_session(d: Dictionary) -> void:
	var user: Dictionary = d.get("user", {})
	session = {
		"access_token": d.get("access_token", ""),
		"refresh_token": d.get("refresh_token", ""),
		"expires_at": Time.get_unix_time_from_system() + float(d.get("expires_in", 3600)),
		"user_id": user.get("id", session.get("user_id", "")),
		"email": user.get("email", session.get("email", "")),
		"nickname": (user.get("user_metadata", {}) as Dictionary).get("nickname", session.get("nickname", "")),
	}


func _save_session() -> void:
	var f := FileAccess.open(SESSION_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(session))


func _load_json_into_session() -> void:
	if FileAccess.file_exists(SESSION_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SESSION_PATH))
		if d is Dictionary:
			session = d


func _add_pending(e: Dictionary) -> void:
	pending.append(e)
	_save_pending()


func _save_pending() -> void:
	var f := FileAccess.open(PENDING_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(pending))


func _load_pending() -> void:
	if FileAccess.file_exists(PENDING_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PENDING_PATH))
		if d is Array:
			pending = d


func _not_configured() -> Dictionary:
	return {"ok": false, "code": -1, "error": "Cloud nie je nastavený – doplň údaje v scripts/cloud_config.gd."}
