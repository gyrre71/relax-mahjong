extends Node
## Po otvorení sa hneď spustí Výzva (nekonečná, dá sa len prerušiť).
## Menu (tlačidlo v hre): pokračovať vo výzve, samostatné hry, rebríček, nastavenia, účet.

const GAME_SCENE := preload("res://game.tscn")
const TRAY_SCRIPT := preload("res://scripts/tray.gd")
const GOLD := Color("e9c46a")
const TEXT := Color("f1ead8")

var game: Node = null
var layer: CanvasLayer
var root: Control
var menu_box: VBoxContainer
var btn_continue: Button
var btn_tray: Button
var btn_free: Button
var btn_account: Button
var lbl_status: Label
var lbl_inv: Label
var overlay: PanelContainer
var backdrop: CanvasLayer
var deco: Control


func _ready() -> void:
	Settings.load_settings()
	Rewards.load_inv()
	backdrop = UiStyle.make_backdrop()
	add_child(backdrop)
	layer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.theme()
	layer.add_child(root)
	deco = Control.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(deco)
	_build_menu()
	_build_deco()
	get_viewport().size_changed.connect(_build_deco)
	Cloud.auth_changed.connect(_refresh_menu)
	Cloud.synced.connect(_on_synced)
	_refresh_menu()
	call_deferred("_check_gifts")
	var driver := false
	for arg in OS.get_cmdline_user_args():   # automatické testy UI: -- --ui-test / --driver=res://tests/xyz.gd
		var path := "res://tests/challenge_driver.gd" if arg == "--ui-test" else (arg.trim_prefix("--driver=") if arg.begins_with("--driver=") else "")
		if path != "":
			driver = true
			var d: Node = load(path).new()
			add_child(d)
			d.run(self)
	if not driver:
		_start_game(true, true, true)   # hneď Výzva; ak je rozohraná, opýta sa, či pokračovať


# ------------------------------------------------------------ menu

func _build_menu() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	menu_box = VBoxContainer.new()
	menu_box.add_theme_constant_override("separation", 9)
	center.add_child(menu_box)

	var title := Label.new()
	title.text = "Mahjong"
	title.add_theme_font_override("font", UiStyle.font_bold())
	title.add_theme_font_size_override("font_size", 66)
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("shadow_outline_size", 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(title)
	var sub := Label.new()
	sub.text = "Výzva sa nikdy nekončí – každá dohraná hra sa zapíše do rebríčka"
	sub.add_theme_color_override("font_color", TEXT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(sub)
	lbl_inv = Label.new()
	lbl_inv.add_theme_color_override("font_color", GOLD)
	lbl_inv.add_theme_font_size_override("font_size", 19)
	lbl_inv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(lbl_inv)
	menu_box.add_child(_spacer(8))

	btn_continue = _menu_button("Pokračovať vo výzve", func(): _start_game(true, true), "play", true)
	var cap := Label.new()
	cap.text = "Samostatné hry – nepočítajú sa do rebríčka:"
	cap.add_theme_color_override("font_color", Color(TEXT, 0.8))
	cap.add_theme_font_size_override("font_size", 18)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_box.add_child(_spacer(4))
	menu_box.add_child(cap)
	btn_free = _menu_button("Voľná hra", func(): _start_game(false, true), "leaf")
	btn_tray = _menu_button("Zásobník", _start_tray, "tray")
	menu_box.add_child(_spacer(6))
	_menu_button("Rebríček", _show_leaderboard, "podium")
	_menu_button("Ako sa hrá", _show_help, "help")
	_menu_button("Nastavenia", _show_settings, "gear")
	btn_account = _menu_button("Prihlásiť sa", _show_account, "user")
	lbl_status = Label.new()
	lbl_status.add_theme_color_override("font_color", Color(TEXT, 0.75))
	lbl_status.add_theme_font_size_override("font_size", 18)
	lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_status.custom_minimum_size = Vector2(520, 0)
	menu_box.add_child(lbl_status)


func _refresh_menu() -> void:
	lbl_inv.text = "Tvoji pomocníci: " + Rewards.summary()
	btn_continue.text = "Pokračovať vo výzve" if FileAccess.file_exists("user://challenge_save.json") else "Výzva"
	var tl := TRAY_SCRIPT.saved_level()
	btn_tray.text = "Zásobník – úroveň %d" % tl if tl > 1 else "Zásobník (nový režim)"
	btn_free.text = "Voľná hra (pokračovať)" if FileAccess.file_exists("user://savegame.json") else "Voľná hra"
	if Cloud.is_logged_in():
		btn_account.text = "Účet: %s" % (Cloud.nickname() if Cloud.nickname() != "" else "prihlásený")
	else:
		btn_account.text = "Prihlásiť sa"
	var s := ""
	if not Cloud.is_configured():
		s = "Online rebríček nie je nastavený – doplň údaje v scripts/cloud_config.gd."
	elif Cloud.is_logged_in():
		s = "Prihlásený ako %s – skóre, pomocníci, drahokamy, nastavenia aj rozohrané hry sa ukladajú do cloudu." % Cloud.nickname()
	else:
		s = "Nie si prihlásený – prihlás sa, aby sa skóre ukladalo do rebríčka a postup bol na všetkých zariadeniach."
	if Cloud.pending_count() > 0:
		var n := Cloud.pending_count()
		s += "\nČaká na odoslanie: %d %s." % [n, "výsledok" if n == 1 else ("výsledky" if n < 5 else "výsledkov")]
	lbl_status.text = s


func _menu_button(text: String, cb: Callable, icon_name := "", primary := false) -> Button:
	var b := Button.new()
	b.text = text
	if icon_name != "":
		b.icon = UiStyle.icon(icon_name)
	if primary:
		b.theme_type_variation = "PrimaryButton"
	b.custom_minimum_size = Vector2(380, 52)
	b.pressed.connect(cb)
	menu_box.add_child(b)
	return b


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


# ------------------------------------------------------------ hra

func _start_game(is_challenge: bool, resume: bool, ask := false) -> void:
	_close_overlay()
	root.visible = false
	game = GAME_SCENE.instantiate()
	add_child(game)
	game.menu_requested.connect(_on_game_request)
	game.start(is_challenge, resume, ask)


func _start_tray() -> void:
	_close_overlay()
	root.visible = false
	game = TRAY_SCRIPT.new()
	game.name = "Tray"
	add_child(game)
	game.menu_requested.connect(_on_game_request)
	game.start()


func _on_game_request(action: String) -> void:
	if game != null:
		game.save_game()
		game.queue_free()
		game = null
	root.visible = true
	_refresh_menu()
	_check_gifts()
	Cloud.sync()
	match action:
		"leaderboard":
			_show_leaderboard()
		"login":
			_show_account()


# ------------------------------------------------------------ prekrytia

func _open_overlay(title: String, width := 560.0) -> VBoxContainer:
	_close_overlay()
	overlay = PanelContainer.new()
	overlay.set_anchors_preset(Control.PRESET_CENTER)
	overlay.grow_horizontal = Control.GROW_DIRECTION_BOTH
	overlay.grow_vertical = Control.GROW_DIRECTION_BOTH
	overlay.custom_minimum_size = Vector2(width, 0)
	var sb := UiStyle.glass_panel(20, 28, GOLD)
	sb.bg_color = Color(0.05, 0.08, 0.06, 0.92)
	overlay.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	overlay.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", UiStyle.font_bold())
	t.add_theme_font_size_override("font_size", 38)
	t.add_theme_color_override("font_color", GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	root.add_child(overlay)
	menu_box.visible = false
	deco.visible = false
	return v


func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null
	if menu_box != null:
		menu_box.visible = true
	if deco != null:
		deco.visible = true
	_refresh_menu()


func _status_label(v: Control) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return l


func _row_buttons(v: Control, defs: Array) -> Array:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var out := []
	for k in defs.size():
		var d: Array = defs[k]
		var b := Button.new()
		b.text = d[0]
		if k == 0 and defs.size() > 1:
			b.theme_type_variation = "PrimaryButton"
		b.custom_minimum_size = Vector2(170, 54)
		b.pressed.connect(d[1])
		h.add_child(b)
		out.append(b)
	return out


# ------------------------------------------------------------ účet

func _show_account(register := false) -> void:
	if Cloud.is_logged_in():
		var v := _open_overlay("Účet")
		var l := _status_label(v)
		l.text = "Prihlásený ako %s\n%s" % [Cloud.nickname(), str(Cloud.session.get("email", ""))]
		_row_buttons(v, [["Odhlásiť sa", func():
			await Cloud.sign_out()
			_close_overlay()], ["Zavrieť", _close_overlay]])
		return
	var v := _open_overlay("Registrácia" if register else "Prihlásenie", 520)
	if not Cloud.is_configured():
		_status_label(v).text = "Online rebríček ešte nie je nastavený.\nDoplň adresu a kľúč Supabase v súbore scripts/cloud_config.gd (návod v README)."
		_row_buttons(v, [["Zavrieť", _close_overlay]])
		return
	var email := LineEdit.new()
	email.placeholder_text = "E-mail"
	email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	email.custom_minimum_size = Vector2(0, 52)
	v.add_child(email)
	var nick: LineEdit = null
	if register:
		nick = LineEdit.new()
		nick.placeholder_text = "Prezývka v rebríčku (3–20 znakov)"
		nick.max_length = 20
		nick.custom_minimum_size = Vector2(0, 52)
		v.add_child(nick)
	var pw := LineEdit.new()
	pw.placeholder_text = "Heslo (aspoň 6 znakov)"
	pw.secret = true
	pw.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	pw.custom_minimum_size = Vector2(0, 52)
	v.add_child(pw)
	var status := _status_label(v)
	var btns := []
	var submit := func():
		for b in btns:
			b.disabled = true
		status.text = "Vytváram účet…" if register else "Prihlasujem…"
		var res: Dictionary
		if register:
			res = await Cloud.sign_up(email.text, pw.text, nick.text)
		else:
			res = await Cloud.sign_in(email.text, pw.text)
		if not is_instance_valid(status):
			return
		for b in btns:
			b.disabled = false
		if not res["ok"]:
			status.text = str(res["error"])
		elif res.get("needs_confirm", false):
			_show_account(false)
			_last_status("Účet je vytvorený. Potvrď e-mail cez odkaz, ktorý ti prišiel, a potom sa prihlás.")
		else:
			_close_overlay()
	btns.append_array(_row_buttons(v, [["Zaregistrovať" if register else "Prihlásiť", submit], ["Zavrieť", _close_overlay]]))
	pw.text_submitted.connect(func(_t): submit.call())
	var sw := LinkButton.new()
	sw.text = "Už mám účet – prihlásiť sa" if register else "Nemám účet – zaregistrovať sa"
	sw.add_theme_color_override("font_color", GOLD)
	sw.pressed.connect(func(): _show_account(not register))
	var c := CenterContainer.new()
	c.add_child(sw)
	v.add_child(c)
	email.grab_focus()


func _last_status(text: String) -> void:
	# po prepnutí formulára zobraz správu v jeho stavovom riadku
	if overlay == null:
		return
	var labels := overlay.find_children("*", "Label", true, false)
	for l in labels:
		if l is Label and l.text == "" and l.autowrap_mode != TextServer.AUTOWRAP_OFF:
			l.text = text
			return


# ------------------------------------------------------------ rebríček

func _show_leaderboard() -> void:
	var v := _open_overlay("Rebríček – Výzva", 640)
	var status := _status_label(v)
	status.text = "Načítavam…"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	_row_buttons(v, [["Obnoviť", _show_leaderboard], ["Zavrieť", _close_overlay]])
	if not Cloud.is_configured():
		status.text = "Online rebríček ešte nie je nastavený (scripts/cloud_config.gd)."
		return
	var res: Dictionary = await Cloud.get_leaderboard(50)
	if not is_instance_valid(grid):
		return
	if not res["ok"]:
		status.text = str(res["error"])
		return
	var rows: Array = res["data"] if res["data"] is Array else []
	if rows.is_empty():
		status.text = "Rebríček je zatiaľ prázdny – buď prvý!"
		return
	status.text = "Súčet bodov zo všetkých dohraných hier výzvy"
	for h in ["#", "Hráč", "Skóre", "Hry", "Úroveň"]:
		_cell(grid, h, GOLD, true)
	var me := Cloud.user_id()
	var my_rank := -1
	for i in rows.size():
		var r: Dictionary = rows[i]
		var mine: bool = me != "" and str(r.get("user_id", "")) == me
		if mine:
			my_rank = i + 1
		var col := GOLD if mine else TEXT
		_cell(grid, str(i + 1), col)
		_cell(grid, str(r.get("nickname", "?")), col, false, true)
		_cell(grid, str(int(r.get("total_score", 0))), col)
		_cell(grid, str(int(r.get("games", 0))), col)
		_cell(grid, str(int(r.get("best_level", 0))), col)
	if my_rank > 0:
		status.text += " · si na %d. mieste" % my_rank


func _cell(grid: GridContainer, text: String, color: Color, bold := false, expand := false) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_size_override("font_size", 20)
	if expand:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
	grid.add_child(l)


# ------------------------------------------------------------ nastavenia

func _show_settings() -> void:
	var v := _open_overlay("Nastavenia", 1000)
	var cap := _status_label(v)
	cap.text = "Sada kameňov"
	var row := GridContainer.new()
	row.columns = 5
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 12)
	var rc := CenterContainer.new()
	rc.add_child(row)
	v.add_child(rc)
	var group := ButtonGroup.new()
	for id in TileDefs.THEME_ORDER:
		row.add_child(_theme_card(id, group))

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 12)
	var gc := CenterContainer.new()
	gc.add_child(grid)
	v.add_child(gc)
	var l1 := Label.new()
	l1.text = "Efekty"
	l1.add_theme_color_override("font_color", TEXT)
	grid.add_child(l1)
	var fx_box := HBoxContainer.new()
	fx_box.add_theme_constant_override("separation", 10)
	grid.add_child(fx_box)
	var fx_pick := OptionButton.new()
	for e in Settings.EFFECTS:
		fx_pick.add_item(Settings.EFFECT_NAMES[e])
	fx_pick.select(Settings.EFFECTS.find(Settings.effects))
	fx_pick.custom_minimum_size = Vector2(170, 46)
	fx_box.add_child(fx_pick)
	var demo := Button.new()
	demo.text = "Ukážka"
	demo.custom_minimum_size = Vector2(110, 46)
	fx_box.add_child(demo)
	var lb := Label.new()
	lb.text = "Pozadie"
	grid.add_child(lb)
	var bg_pick := OptionButton.new()
	bg_pick.add_item("Podľa sady kameňov")
	for id in UiStyle.BG_ORDER:
		bg_pick.add_item(UiStyle.BACKGROUNDS[id])
	bg_pick.select(0 if Settings.background == "auto" else UiStyle.BG_ORDER.find(Settings.background) + 1)
	bg_pick.custom_minimum_size = Vector2(240, 46)
	grid.add_child(bg_pick)
	bg_pick.item_selected.connect(func(i):
		Settings.background = "auto" if i == 0 else UiStyle.BG_ORDER[i - 1]
		Settings.save_settings()
		UiStyle.refresh_backdrop(backdrop))
	var ld := Label.new()
	ld.text = "Stmaviť zablokované"
	grid.add_child(ld)
	var dim := CheckButton.new()
	dim.button_pressed = Settings.dim_blocked
	dim.text = "áno"
	dim.toggled.connect(func(on):
		Settings.dim_blocked = on
		dim.text = "áno" if on else "nie"
		Settings.save_settings())
	grid.add_child(dim)
	var l2 := Label.new()
	l2.text = "Zvuky"
	l2.add_theme_color_override("font_color", TEXT)
	grid.add_child(l2)
	var snd := CheckButton.new()
	snd.button_pressed = Settings.sound
	snd.text = "zapnuté"
	grid.add_child(snd)

	var demo_area := Control.new()
	demo_area.custom_minimum_size = Vector2(0, 10)
	v.add_child(demo_area)
	fx_pick.item_selected.connect(func(i):
		Settings.effects = Settings.EFFECTS[i]
		Settings.save_settings())
	snd.toggled.connect(func(on):
		Settings.sound = on
		Settings.save_settings())
	demo.pressed.connect(func(): _demo_effect(demo))
	_row_buttons(v, [["Zavrieť", _close_overlay]])


func _theme_card(id: String, group: ButtonGroup) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.button_pressed = id == Settings.theme
	b.custom_minimum_size = Vector2(176, 118)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(TileDefs.theme(id)["bg"])
	bg.set_corner_radius_all(12)
	bg.set_border_width_all(2)
	bg.border_color = Color(1, 1, 1, 0.15)
	var sel := bg.duplicate()
	sel.border_color = GOLD
	sel.set_border_width_all(5)
	b.add_theme_stylebox_override("normal", bg)
	b.add_theme_stylebox_override("hover", bg)
	b.add_theme_stylebox_override("pressed", sel)
	b.add_theme_stylebox_override("hover_pressed", sel)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var faces := ["Man5", "Pin3", "Sou7", "Chun"]
	for k in faces.size():
		var t := MjTile.new()
		t.theme_id = id
		t.face = faces[k]
		t.depth = 3.0
		t.tile_size = Vector2(32, 43)
		t.position = Vector2(14 + k * 37, 12 + (k % 2) * 6)
		b.add_child(t)
	var l := Label.new()
	l.text = TileDefs.theme(id)["name"]
	l.add_theme_color_override("font_color", TEXT)
	l.add_theme_font_size_override("font_size", 17)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = Vector2(0, 80)
	l.size = Vector2(176, 34)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	b.pressed.connect(func():
		Settings.theme = id
		Settings.save_settings()
		UiStyle.refresh_backdrop(backdrop)
		_build_deco())
	return b


func _demo_effect(anchor: Control) -> void:
	var pos := anchor.get_global_rect().get_center() - root.get_global_rect().position + Vector2(0, -120)
	var accent := Color(TileDefs.theme()["accent"])
	match Settings.effects:
		"sparkle":
			Fx.ring(root, pos, accent)
			Fx.sparkle(root, pos, accent, 40)
			Fx.float_text(root, pos, "+15", accent, 36)
		"confetti":
			Fx.ring(root, pos, accent)
			Fx.confetti(root, pos, 50)
			Fx.float_text(root, pos, "+15", accent, 36)
		"simple":
			Fx.float_text(root, pos, "+15", accent, 36)
		_:
			pass


# ------------------------------------------------------------ pravidlá

const HELP_TEXT := """[b]Cieľ:[/b] odstráň všetky kamene. Klikni na dva rovnaké [b]voľné[/b] kamene – voľný je ten, na ktorom nič neleží a má voľnú ľavú alebo pravú stranu. Kvety sa párujú s ľubovoľným kvetom, ročné obdobia s ľubovoľným obdobím.

[b]Body[/b]
• pár = 10 bodov; ďalší pár do 3 s je kombo: +5 za každý ďalší v rade (najviac +25)
• voľná hra: bonus za čas pri výhre (600 − sekundy); nápoveda −20, zamiešanie −30
• výzva: body za pár × číslo úrovne; za dohranú hru 100 × úroveň (majstrovské kolo ×3) a bonus za rýchlosť: každá sekunda pod limitom (2,5 s na kameň) = 2 × úroveň bodov; nápoveda bez zásob −20, zamiešanie po minutí −50

[b]Hviezdy za výhru (voľná hra)[/b] – za každú hviezdu jeden pomocník
★ dohraté · ★ bez nápovedy, zamiešania a magnetu · ★ rýchlo (do 2,5 s na kameň)

[b]Pomocníci[/b] (zostávajú ti aj do ďalších hier)
• Nápoveda zdarma – bez straty bodov aj času
• Zamiešanie zdarma – aj vo výzve, keď ti dôjdu zamiešania
• Magnet – sám odstráni jeden voľný pár
Získaš ich za výhru vo voľnej hre (1–3 podľa hviezd) a za každú dohranú hru výzvy (majstrovské kolo 2).

[b]Špeciálny pár a drahokamy[/b]
V každej hre (aj v každom kole výzvy) sú dva rovnaké kamene so zlatým žiariacim rámom a drahokamom v rohu. Sú ukryté hlboko pod ostatnými a dajú sa spárovať len navzájom. Za špeciálny pár dostaneš 35 drahokamov a 150 bodov (vo výzve viac podľa úrovne, v majstrovskom kole dvojnásobok drahokamov). Za každých 100 drahokamov si vyberieš darček: 3× nápoveda, 2× zamiešanie alebo 2× magnet. Po spárovaní špeciálneho páru sa už nedá ísť späť.

[b]Výzva[/b]
Spustí sa hneď po otvorení a nikdy sa nekončí – hry idú jedna za druhou. Nemá časový limit, rýchle dohranie však prinesie bonus. Každá úroveň má 7 hier, 7. je majstrovské kolo (ťažké rozloženie, bez nápovedy). Každá dohraná hra sa zapíše pod tvoj účet do online rebríčka (zoradený podľa súčtu bodov) a ukáže sa tabuľka. Keď hru zavrieš alebo odídeš do menu, rozohraná hra sa uloží a pri ďalšom otvorení sa ťa opýtame, či v nej chceš pokračovať. Najviac 72 kameňov na ploche – väčšie tvary sa zmenšia.

[b]Zásobník[/b]
Klikni na [b]voľný[/b] kameň (ako v klasickom mahjongu: nič na ňom neleží a má voľnú ľavú alebo pravú stranu) – presunie sa do zásobníka so 4 miestami. Dva rovnaké kamene v zásobníku zmiznú. Keď sú v zásobníku 4 rôzne kamene, úroveň je prehratá a začína sa odznova. Každá úroveň má 2× Späť a 2× nápovedu, môžeš použiť aj nápovedy a magnety zo skladu (magnet vytiahne pár ku kameňu v zásobníku). Od úrovne 5 sú niektoré páry otočené rubom nahor – klik na otočený voľný kameň ukáže jeho hodnotu, ďalším klikom ho vezmeš. Za každú úroveň dostaneš pomocníka, postup sa ukladá."""


func _show_help() -> void:
	var v := _open_overlay("Ako sa hrá", 900)
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.text = HELP_TEXT
	t.fit_content = false
	t.custom_minimum_size = Vector2(840, 430)
	t.add_theme_color_override("default_color", TEXT)
	t.add_theme_font_size_override("normal_font_size", 20)
	t.add_theme_font_size_override("bold_font_size", 21)
	v.add_child(t)
	_row_buttons(v, [["Zavrieť", _close_overlay]])


# ------------------------------------------------------------ dekorácia menu

const DECO_FACES := ["Chun", "Pin1", "Sou1", "Man8", "Hatsu", "Flower1", "Ton", "Pin5", "Season2", "Man3"]


## Pár kameňov rozhádzaných po okrajoch menu, jemne sa vznášajú.
func _build_deco() -> void:
	for c in deco.get_children():
		c.queue_free()
	var vs := get_viewport().get_visible_rect().size
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var spots := [Vector2(0.08, 0.18), Vector2(0.16, 0.55), Vector2(0.07, 0.85), Vector2(0.22, 0.32),
		Vector2(0.92, 0.2), Vector2(0.84, 0.5), Vector2(0.93, 0.8), Vector2(0.78, 0.28), Vector2(0.2, 0.78), Vector2(0.8, 0.82)]
	for k in spots.size():
		var t := MjTile.new()
		t.face = DECO_FACES[k]
		t.tile_size = Vector2(66, 88)
		t.depth = 8.0
		t.centered = true
		t.position = Vector2(spots[k].x * vs.x, spots[k].y * vs.y)
		t.rotation = rng.randf_range(-0.35, 0.35)
		t.modulate = Color(1, 1, 1, 0.9)
		deco.add_child(t)
		var tw := t.create_tween().set_loops()
		var d := rng.randf_range(2.2, 3.6)
		tw.tween_property(t, "position:y", t.position.y - 10, d).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(t, "position:y", t.position.y, d).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Nevybraté darčeky (napr. hra sa zavrela počas výberu) sa ponúknu v menu.
func _check_gifts() -> void:
	if Rewards.gifts() <= 0 or overlay != null:
		return
	var gp := GiftPicker.new()
	root.add_child(gp)
	menu_box.visible = false
	deco.visible = false
	gp.finished.connect(func():
		menu_box.visible = true
		deco.visible = true
		_refresh_menu())


## Po synchronizácii z iného zariadenia obnov menu, pozadie a dekoráciu.
func _on_synced(changed: bool) -> void:
	if not changed or game != null:
		return
	UiStyle.refresh_backdrop(backdrop)
	_build_deco()
	_refresh_menu()
	_check_gifts()
