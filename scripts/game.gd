extends Node
## Hra Mahjong solitaire – dva režimy:
##  • Voľná hra: vyberáš rozloženie, môžeš ísť späť, rekordy sa ukladajú lokálne.
##  • Výzva: beží čas, po dohraní kola hra sama vyberie náhodný tvar,
##    na konci sa skóre odošle do online rebríčka.

signal menu_requested(action: String)   # "menu", "leaderboard", "login"

const LAYOUTS := [
	"res://layouts/turtle.json",
	"res://layouts/pyramid.json",
	"res://layouts/fortress.json",
	"res://layouts/dragon.json",
	"res://layouts/butterfly.json",
	"res://layouts/heart.json",
	"res://layouts/star.json",
	"res://layouts/cross.json",
	"res://layouts/krivan.json",
	"res://layouts/castle.json",
	"res://layouts/diamond.json",
	"res://layouts/cat.json",
	"res://layouts/stairs.json",
	"res://layouts/bricks.json",
	"res://layouts/window.json",
	"res://layouts/mini.json",
]
const MINI_INDEX := 15
const RANDOM_LABEL := "Náhodný tvar"
const SAVE_FREE := "user://savegame.json"
const SAVE_CHALLENGE := "user://challenge_save.json"
const STATS_PATH := "user://stats.json"
const SAVE_VERSION := 2
const AUTOSAVE_EVERY := 5.0
const TILE_SIZE := Vector2(75, 100)
const DEPTH := 11.0
const TOP_BAR := 64.0
const BOTTOM_BAR := 76.0
const COMBO_WINDOW := 3.0

# --- nastavenia Výzvy: nekonečný rad hier, bez časového limitu
const CH_BOARD_SHUFFLES := 2        # zamiešania zdarma v každej hre
const CH_SHUFFLE_COST := 50         # keď sa minú – zamiešanie stojí body (výzva sa nikdy nekončí)
const CH_HINT_COST := 20            # nápoveda bez zásob stojí body
const CH_CLEAR_POINTS := 100        # bonus za dohranú hru = 100 × úroveň (majstrovské kolo ×3)
const CH_PAR_PER_TILE := 2.5        # bonus za rýchlosť: každá ušetrená sekunda pod limitom = 2 × úroveň bodov
const CH_RANDOM_SHAPE_CHANCE := 0.3 # šanca, že kolo bude generovaný náhodný tvar
const CH_ROUNDS_PER_LEVEL := 7      # 7 hier na úroveň, 7. je majstrovské kolo
const CH_BOSS_POINTS_MULT := 3
# skupiny rozložení podľa náročnosti (podiel voľných kameňov na začiatku)
const EASY_LAYOUTS := [3, 4, 6, 7, 14]     # Drak, Motýľ, Hviezda, Kríž, Okno
const MEDIUM_LAYOUTS := [1, 5, 9, 10, 11]  # Pyramída, Srdce, Hrad, Diamant, Mačka
const HARD_LAYOUTS := [0, 2, 8, 12, 13]    # Korytnačka, Pevnosť, Kriváň, Schody, Tehly

var rules := SolitaireRules.new()
var rng := RandomNumberGenerator.new()

var challenge := false
var layout_index := 0
var layout_name := ""
var faces: Array = []
var present: Array = []
var tiles: Array = []
var selected := -1
var undo_stack: Array = []
var score := 0
var elapsed := 0.0
var running := false
var last_match_time := -100.0
var combo := 0
var autosave_timer := 0.0
var stats := {}

# stav Výzvy
var _fresh_round := false    # po načítaní sa rozdala nová hra (nie je čo pokračovať)
var board_score := 0          # body v aktuálnej hre výzvy (idú do rebríčka)
var ch_round := 0
var ch_boards := 0
var ch_shuffles := 0
var ch_total := 0.0
var ch_last_layout := -1
var ch_between_rounds := false

# UI
var board: Node2D
var tiles_root: Node2D
var fx_layer: Node2D
var sfx: Sfx
var ui: CanvasLayer
var lbl_time: Label
var lbl_round: Label
var lbl_score: Label
var lbl_pairs: Label
var lbl_moves: Label
var layout_pick: OptionButton
var btn_undo: Button
var btn_shuffle: Button
var btn_new: Button
var btn_hint: Button
var btn_magnet: Button
var help_used := 0          # nápovedy + zamiešania + magnety v tejto hre (pre hviezdy)
var ch_rewards: Array = []  # pomocníci získaní počas výzvy

const STAR_PAR_PER_TILE := 2.5
# špeciálny pár
const SPECIAL_GEMS := 35          # drahokamy za špeciálny pár (výzva: +10 za každú úroveň, majstrovské kolo ×2)
const SPECIAL_POINTS := 150       # body navyše (vo výzve × úroveň)
var gift_panel: Control
var lbl_gems: Label   # 3. hviezda: dohrať do (počet kameňov × 2,5 s)
var dialog: PanelContainer
var toast: Label


func _ready() -> void:
	rng.randomize()
	Settings.load_settings()
	Rewards.load_inv()
	board = Node2D.new()
	add_child(board)
	tiles_root = Node2D.new()
	board.add_child(tiles_root)
	fx_layer = Node2D.new()
	board.add_child(fx_layer)
	sfx = Sfx.new()
	add_child(sfx)
	_build_ui()
	get_viewport().size_changed.connect(_fit_board)
	_load_stats()


static func has_save(for_challenge: bool) -> bool:
	return FileAccess.file_exists(SAVE_CHALLENGE if for_challenge else SAVE_FREE)


## Spustí hru. resume = pokračovať v uloženej hre (ak existuje).
## ask = pri otvorení aplikácie sa opýtať, či pokračovať v rozohranej hre výzvy.
func start(is_challenge: bool, resume: bool, ask := false) -> void:
	challenge = is_challenge
	layout_pick.visible = not challenge
	btn_undo.visible = not challenge
	btn_new.visible = not challenge
	lbl_round.get_parent().get_parent().visible = challenge
	if resume and load_game():
		if ask and challenge and running and not _fresh_round:
			_ask_continue()
		else:
			_toast("Pokračuješ v rozohranej hre")
	elif challenge:
		start_challenge()
	else:
		new_game()


## Pri otvorení aplikácie: pokračovať v rozohranej hre výzvy, alebo začať novú hru
## (postup výzvy – úroveň a celkové skóre – zostáva).
func _ask_continue() -> void:
	running = false
	var left := present.count(true)
	_show_dialog("Rozohraná hra",
		"Úroveň %d · hra %d/%d · %s\nNa ploche zostáva %d kameňov, body v tejto hre: %d.\nPokračovať v rozohranej hre?" % [ch_level(), ch_round_in_level(), CH_ROUNDS_PER_LEVEL, layout_name, left, board_score],
		[["Pokračovať", func(): _close_dialog(); running = true; _refresh()],
		 ["Nová hra", func(): _close_dialog(); _restart_round()]])


func _process(delta: float) -> void:
	if not running:
		return
	if challenge:
		if dialog != null or ch_between_rounds or gift_panel != null:
			return
		ch_total += delta
		elapsed += delta
	else:
		elapsed += delta
	_update_time_label()
	autosave_timer += delta
	if autosave_timer >= AUTOSAVE_EVERY:
		save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:   # tlačidlo Späť na Androide
		save_game()
		menu_requested.emit("menu")


func _update_time_label() -> void:
	lbl_time.text = "Čas %s" % _fmt_time(elapsed)
	if challenge:
		var par := _par_time()
		lbl_time.add_theme_color_override("font_color", Color("f1ead8") if elapsed <= par else Color("ffb4a8"))
		lbl_time.get_parent().get_parent().tooltip_text = "Dohraj do %s a dostaneš bonus za rýchlosť" % _fmt_time(par)


# ---------------------------------------------------------------- rozdanie

func _setup_board(index: int) -> bool:
	var data: Dictionary
	if index >= LAYOUTS.size():
		data = RandomLayout.generate(rng)
	else:
		data = JSON.parse_string(FileAccess.get_file_as_string(LAYOUTS[index]))
	var pos := []
	data["tiles"] = RandomLayout.fit(data["tiles"])
	for t in data["tiles"]:
		pos.append(Vector3(t[0], t[1], t[2]))
	var new_rules := SolitaireRules.new()
	new_rules.setup(pos)
	var all_pairs := TileDefs.full_pairs()
	SolitaireRules._shuffle(all_pairs, rng)
	var order := []
	var dealt := new_rules.deal(range(pos.size()), all_pairs.slice(0, pos.size() / 2), rng, order)
	if dealt.is_empty():
		return false
	rules = new_rules
	layout_index = index
	layout_name = data["name"]
	faces.resize(pos.size())
	present.resize(pos.size())
	for i in pos.size():
		faces[i] = dealt[i]
		present[i] = true
	rules.special = rules.pick_special(order, present, rng)
	_build_tiles()
	selected = -1
	undo_stack.clear()
	combo = 0
	last_match_time = -100.0
	return true


func new_game() -> void:
	_close_dialog()
	var tries := 0
	while not _setup_board(layout_index):
		tries += 1
		if tries > 20:
			push_error("Nepodarilo sa rozdať rozloženie")
			return
	score = 0
	elapsed = 0.0
	help_used = 0
	running = true
	_refresh()
	save_game()


# ---------------------------------------------------------------- Výzva

func start_challenge() -> void:
	_close_dialog()
	challenge = true
	score = 0
	elapsed = 0.0
	ch_round = 0
	ch_boards = 0
	ch_total = 0.0
	ch_last_layout = -1
	ch_rewards = []
	_next_round()


func ch_level() -> int:
	return maxi(1, (ch_round - 1) / CH_ROUNDS_PER_LEVEL + 1)


func ch_round_in_level() -> int:
	return (ch_round - 1) % CH_ROUNDS_PER_LEVEL + 1


func is_boss_round() -> bool:
	return challenge and ch_round > 0 and ch_round % CH_ROUNDS_PER_LEVEL == 0


## Čas, do ktorého hráč dostane bonus za rýchlosť.
func _par_time() -> float:
	return rules.positions.size() * CH_PAR_PER_TILE


## Výber tvaru podľa úrovne: na začiatku ľahšie, neskôr ťažšie; majstrovské kolo vždy ťažké.
func _pick_challenge_layout() -> int:
	var pool: Array
	var lvl := ch_level()
	if is_boss_round():
		pool = HARD_LAYOUTS.duplicate()
	else:
		if rng.randf() < CH_RANDOM_SHAPE_CHANCE and lvl >= 2:
			return LAYOUTS.size()
		if lvl == 1:
			pool = EASY_LAYOUTS + MEDIUM_LAYOUTS
		elif lvl == 2:
			pool = MEDIUM_LAYOUTS.duplicate()
		elif lvl <= 4:
			pool = MEDIUM_LAYOUTS + HARD_LAYOUTS
		else:
			pool = HARD_LAYOUTS.duplicate()
	pool.erase(ch_last_layout)
	return pool[rng.randi_range(0, pool.size() - 1)]


func _next_round() -> void:
	ch_round += 1
	_deal_round()
	if is_boss_round():
		_banner("Majstrovské kolo", "Ťažké rozloženie · bez nápovedy · bez stmavenia zablokovaných\nZa dohranie: body ×%d a pomocník navyše" % CH_BOSS_POINTS_MULT, Color("ff7043"))
	elif ch_round_in_level() == 1:
		_banner("Úroveň %d" % ch_level(), "Body za páry ×%d · dohraj do %s pre bonus za rýchlosť" % [ch_level(), _fmt_time(_par_time())], Color("e9c46a"))
	else:
		_toast("Úroveň %d · hra %d/%d – %s" % [ch_level(), ch_round_in_level(), CH_ROUNDS_PER_LEVEL, layout_name])


## Nová hra v tom istom kole (bez bodov za rozohranú hru).
func _restart_round() -> void:
	score = maxi(0, score - board_score)
	_deal_round()
	_toast("Nová hra · úroveň %d · %s" % [ch_level(), layout_name])


func _deal_round() -> void:
	ch_between_rounds = false
	var idx := _pick_challenge_layout()
	while not _setup_board(idx):
		idx = _pick_challenge_layout()
	ch_last_layout = idx
	board_score = 0
	elapsed = 0.0
	ch_shuffles = CH_BOARD_SHUFFLES
	running = true
	_refresh()
	save_game()


func _round_cleared() -> void:
	ch_boards += 1
	var boss := is_boss_round()
	var lvl := ch_level()
	var clear_b := CH_CLEAR_POINTS * lvl * (CH_BOSS_POINTS_MULT if boss else 1)
	var saved_s := int(maxf(0.0, _par_time() - elapsed))
	var speed_b := saved_s * 2 * lvl
	var pair_pts := board_score
	board_score += clear_b + speed_b
	score += clear_b + speed_b
	var game_time := elapsed
	ch_between_rounds = true
	running = false
	_select(-1)
	_record_result("Výzva", board_score, game_time)
	var got := Rewards.grant_random(rng, 2 if boss else 1)
	ch_rewards.append_array(got)
	save_game()   # uloží sa stav „medzi hrami“ – po zatvorení aplikácie sa pokračuje ďalšou hrou
	_refresh()
	_celebrate()
	var txt := "Body za túto hru: %d\n(páry %d · dohranie %d · rýchlosť %d)\nČas %s · celkové skóre %d · úroveň %d" % [
		board_score, pair_pts, clear_b, speed_b, _fmt_time(game_time), score, lvl]
	txt += "\nOdmena: " + Rewards.names_of(got)
	_show_results(("Majstrovské kolo zvládnuté!" if boss else "Hra dohraná!"), txt, board_score, lvl, mini(int(game_time), 86400))


## Okno po dohranej hre: výsledok, zápis do rebríčka a tabuľka. OK = ďalšia hra.
func _show_results(title: String, txt: String, pts: int, lvl: int, secs: int) -> void:
	var info := _show_dialog(title, txt, [["OK – ďalšia hra", func(): _close_dialog(); _next_round()]])
	var v: VBoxContainer = info.get_parent()
	var status := Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_color", Color(UiStyle.GOLD, 0.9))
	status.text = "Zapisujem do rebríčka…"
	v.add_child(status)
	v.move_child(status, info.get_index() + 1)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 4)
	var gc := CenterContainer.new()
	gc.add_child(grid)
	v.add_child(gc)
	v.move_child(gc, status.get_index() + 1)
	if not Cloud.is_logged_in():
		var lb := _button(v.get_child(v.get_child_count() - 1), "Prihlásiť sa", func(): save_game(); menu_requested.emit("login"))
		lb.theme_type_variation = ""
	var res: Dictionary = await Cloud.submit_score(pts, lvl, secs)
	if not is_instance_valid(status):
		return
	if res.get("ok", false):
		status.text = "Zapísané do rebríčka ✓"
	else:
		status.text = str(res.get("error", "Výsledok sa nepodarilo zapísať."))
	if not Cloud.is_configured():
		return
	var lb_res: Dictionary = await Cloud.get_leaderboard(10)
	if not is_instance_valid(grid) or not lb_res.get("ok", false) or not (lb_res["data"] is Array):
		return
	var rows: Array = lb_res["data"]
	if rows.is_empty():
		return
	for h in ["#", "Hráč", "Skóre", "Hry", "Úroveň"]:
		_grid_cell(grid, h, UiStyle.GOLD, true)
	var me := Cloud.user_id()
	var shown_me := false
	for k in rows.size():
		var r: Dictionary = rows[k]
		var mine: bool = me != "" and str(r.get("user_id", "")) == me
		shown_me = shown_me or mine
		_leader_row(grid, k + 1, r, mine)
	if me != "" and not shown_me:
		var mine_res: Dictionary = await Cloud.get_my_standing()
		if is_instance_valid(grid) and mine_res.get("ok", false):
			_leader_row(grid, int(mine_res["rank"]), mine_res["row"], true)


func _leader_row(grid: GridContainer, rank: int, r: Dictionary, mine: bool) -> void:
	var col := UiStyle.GOLD if mine else Color("f1ead8")
	_grid_cell(grid, str(rank), col)
	_grid_cell(grid, str(r.get("nickname", "?")), col)
	_grid_cell(grid, str(int(r.get("total_score", 0))), col)
	_grid_cell(grid, str(int(r.get("games", 0))), col)
	_grid_cell(grid, str(int(r.get("best_level", 0))), col)


func _grid_cell(grid: GridContainer, text: String, color: Color, bold := false) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", 20 if bold else 19)
	grid.add_child(l)


# ---------------------------------------------------------------- dlaždice

func _build_tiles() -> void:
	for layer in [tiles_root, fx_layer]:
		for c in layer.get_children():
			layer.remove_child(c)
			c.queue_free()
	tiles.clear()
	tiles.resize(rules.positions.size())
	var order := range(rules.positions.size())
	order.sort_custom(func(a, b):
		var pa: Vector3 = rules.positions[a]
		var pb: Vector3 = rules.positions[b]
		if pa.z != pb.z:
			return pa.z < pb.z
		if pa.x + pa.y != pb.x + pb.y:
			return pa.x + pa.y < pb.x + pb.y
		return pa.x < pb.x)
	for i in order:
		var p: Vector3 = rules.positions[i]
		var t := MjTile.new()
		t.index = i
		t.tile_size = TILE_SIZE
		t.depth = DEPTH
		t.face = faces[i]
		t.special = i in rules.special
		t.position = _tile_pos(p)
		tiles_root.add_child(t)
		tiles[i] = t
	_fit_board()


func _tile_pos(p: Vector3) -> Vector2:
	return Vector2(p.x * TILE_SIZE.x - p.z * DEPTH, p.y * TILE_SIZE.y - p.z * DEPTH)


func _fit_board() -> void:
	if rules.positions.is_empty():
		return
	var minp := Vector2(INF, INF)
	var maxp := Vector2(-INF, -INF)
	for p in rules.positions:
		var px := _tile_pos(p)
		minp = minp.min(px)
		maxp = maxp.max(px + TILE_SIZE + Vector2(DEPTH, DEPTH))
	var vs := get_viewport().get_visible_rect().size
	var area := Rect2(Vector2(10, TOP_BAR), Vector2(vs.x - 20, vs.y - TOP_BAR - BOTTOM_BAR))
	var size := maxp - minp
	var s := minf(area.size.x / size.x, area.size.y / size.y)
	board.scale = Vector2(s, s)
	board.position = area.position + (area.size - size * s) * 0.5 - minp * s


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if dialog != null or not running or ch_between_rounds or gift_panel != null:
			return
		_on_click(board.get_global_transform().affine_inverse() * event.position)


func _hit(p: Vector2) -> int:
	var kids := tiles_root.get_children()
	for k in range(kids.size() - 1, -1, -1):
		var t: MjTile = kids[k]
		if present[t.index] and t.contains_local(p - t.position):
			return t.index
	return -1


func _on_click(p: Vector2) -> void:
	var i := _hit(p)
	if i < 0:
		_select(-1)
		return
	if not rules.is_free(i, present):
		_shake(tiles[i])
		sfx.play("error")
		return
	if selected == -1:
		_select(i)
	elif selected == i:
		_select(-1)
	elif rules.key_of(i, faces) == rules.key_of(selected, faces):
		_remove_pair(selected, i)
	else:
		_select(i)


func _select(i: int) -> void:
	if selected >= 0 and selected < tiles.size():
		tiles[selected].selected = false
	selected = i
	if i >= 0:
		tiles[i].selected = true
		sfx.play("select")


func _remove_pair(a: int, b: int) -> void:
	_select(-1)
	_clear_hints()
	var is_special: bool = a in rules.special and b in rules.special
	present[a] = false
	present[b] = false
	undo_stack.append([a, b])
	if elapsed - last_match_time <= COMBO_WINDOW:
		combo = mini(combo + 1, 5)
	else:
		combo = 0
	last_match_time = elapsed
	var points := 10 + combo * 5
	if challenge:
		points *= ch_level()
		board_score += points
	score += points
	Fx.pair_removed(fx_layer, [tiles[a], tiles[b]], points, combo, Color(TileDefs.theme()["accent"]))
	sfx.play("match", 1.0 + combo * 0.07)
	if is_special:
		_claim_special(a, b)
	_refresh()
	if present.count(true) == 0:
		if challenge:
			_round_cleared()
		else:
			_free_win()
	elif rules.available_pairs(present, faces).is_empty():
		_stuck()
	else:
		save_game()


func _free_win() -> void:
	running = false
	_celebrate()
	var bonus := maxi(0, 600 - int(elapsed))
	score += bonus
	_refresh()
	_delete_save()
	var rec := _record_result(layout_name, score, int(elapsed))
	var par := rules.positions.size() * STAR_PAR_PER_TILE
	var stars := 1
	var why := ["dohraté"]
	if help_used == 0:
		stars += 1
		why.append("bez pomoci")
	if elapsed <= par:
		stars += 1
		why.append("do %s" % _fmt_time(par))
	var got := Rewards.grant_random(rng, stars)
	var txt := "Čas %s · skóre %d (bonus za čas %d)" % [_fmt_time(elapsed), score, bonus]
	txt += "\nHviezdy: %d/3 (%s)" % [stars, ", ".join(why)]
	txt += "\nOdmena: " + Rewards.names_of(got)
	txt += "\n%s – najlepší čas %s, najvyššie skóre %d, výhier %d" % [layout_name, _fmt_time(rec["best_time"]), rec["best_score"], rec["wins"]]
	if rec["new_time"]:
		txt += "\nNový rekord času!"
	_show_dialog("Výhra!", txt, [["Nová hra", new_game], ["Menu", func(): menu_requested.emit("menu")]])
	_add_stars(stars)


func _stuck() -> void:
	save_game()
	if challenge:
		var free_n := ch_shuffles + Rewards.count("shuffle")
		var lbl := ("Zamiešať (%d zdarma)" % free_n) if free_n > 0 else ("Zamiešať (−%d bodov)" % CH_SHUFFLE_COST)
		_show_dialog("Žiadny ťah", "Na doske už nie je voľný pár. Čas stojí.",
			[[lbl, func(): _close_dialog(); shuffle()]])
	else:
		_show_dialog("Žiadny ťah", "Na doske už nie je voľný pár.",
			[["Zamiešať", func(): _close_dialog(); shuffle()], ["Späť", func(): _close_dialog(); undo()], ["Nová hra", new_game]])


func _refresh() -> void:
	var moves := rules.available_pairs(present, faces).size()
	lbl_score.text = ("Skóre %d  (+%d)" % [score, board_score]) if challenge else ("Skóre %d" % score)
	lbl_pairs.text = "Páry %d" % (present.count(true) / 2)
	lbl_moves.text = "Možné ťahy %d" % moves
	lbl_gems.text = "%d/%d" % [Rewards.gems(), Rewards.GEMS_PER_GIFT]
	if challenge:
		if is_boss_round():
			lbl_round.text = "Úr. %d · MAJSTROVSKÉ KOLO" % ch_level()
			lbl_round.add_theme_color_override("font_color", Color("ff8a65"))
		else:
			lbl_round.text = "Úr. %d · hra %d/%d" % [ch_level(), ch_round_in_level(), CH_ROUNDS_PER_LEVEL]
			lbl_round.add_theme_color_override("font_color", Color("f1ead8"))
		var tok := Rewards.count("shuffle")
		UiStyle.set_badge(btn_shuffle, ("%d+%d" % [ch_shuffles, tok]) if tok > 0 else str(ch_shuffles))
		btn_shuffle.disabled = false
	else:
		UiStyle.set_badge(btn_shuffle, _count(Rewards.count("shuffle")))
		btn_shuffle.disabled = false
	UiStyle.set_badge(btn_hint, _count(Rewards.count("hint")))
	UiStyle.set_badge(btn_magnet, str(Rewards.count("magnet")))
	btn_magnet.disabled = Rewards.count("magnet") <= 0
	_update_time_label()
	for i in tiles.size():
		if present[i]:
			tiles[i].dimmed = Settings.dim_blocked and not is_boss_round() and not rules.is_free(i, present)


# ---------------------------------------------------------------- pomoc

func hint() -> void:
	if not running or ch_between_rounds:
		return
	if is_boss_round():
		_toast("V majstrovskom kole nápoveda nefunguje")
		sfx.play("error")
		return
	var pairs := rules.available_pairs(present, faces)
	if pairs.is_empty():
		_toast("Žiadny voľný pár – skús Zamiešať")
		return
	_clear_hints()
	var pr: Array = pairs[rng.randi_range(0, pairs.size() - 1)]
	for i in pr:
		tiles[i].hinted = true
	help_used += 1
	if Rewards.use("hint"):
		_toast("Nápoveda zdarma (zostáva %d)" % Rewards.count("hint"))
	elif challenge:
		var cost := mini(CH_HINT_COST, board_score)
		board_score -= cost
		score = maxi(0, score - cost)
		_toast("Nápoveda: −%d bodov" % cost)
	else:
		score = maxi(0, score - 20)
	_refresh()
	get_tree().create_timer(1.6).timeout.connect(_clear_hints)


func _clear_hints() -> void:
	for t in tiles:
		if t != null and is_instance_valid(t):
			t.hinted = false


func undo() -> void:
	if challenge or undo_stack.is_empty() or not running:
		return
	_select(-1)
	var pr: Array = undo_stack.pop_back()
	for i in pr:
		present[i] = true
		tiles[i].visible = true
		tiles[i].modulate.a = 1.0
	combo = 0
	_refresh()
	save_game()


func shuffle() -> void:
	if not running or ch_between_rounds:
		return
	_select(-1)
	_clear_hints()
	var idx := []
	var fs := []
	for i in present.size():
		if present[i]:
			idx.append(i)
			fs.append(faces[i])
	var had_special := not rules.special.is_empty()
	var order := []
	var dealt := rules.deal(idx, TileDefs.pairs_from_faces(fs), rng, order)
	var fallback := false
	if dealt.is_empty():
		dealt = _fallback_shuffle(idx, fs)
		fallback = true
	if dealt.is_empty():
		if challenge:
			_toast("Zvyšné kamene sa už nedajú vyriešiť – nová hra")
			_restart_round()
		else:
			_toast("Toto rozloženie sa už nedá vyriešiť – použi Späť")
		return
	for i in dealt:
		faces[i] = dealt[i]
		tiles[i].face = faces[i]
		var t: MjTile = tiles[i]
		t.modulate.a = 0.0
		var tw := t.create_tween()
		tw.tween_interval(rng.randf_range(0.0, 0.25))
		tw.tween_property(t, "modulate:a", 1.0, 0.2)
	if had_special:
		rules.special = []
		if not fallback:
			rules.special = rules.pick_special(order, present, rng)
		else:
			rules.special = _any_matching_pair()
		for i in tiles.size():
			if tiles[i] != null:
				tiles[i].special = i in rules.special
	sfx.play("shuffle")
	help_used += 1
	var msg := "Zamiešané"
	if challenge and ch_shuffles > 0:
		ch_shuffles -= 1
	elif Rewards.use("shuffle"):
		msg = "Zamiešanie zdarma (zostáva %d)" % Rewards.count("shuffle")
	elif challenge:
		var cost := mini(CH_SHUFFLE_COST, board_score)
		board_score -= cost
		score = maxi(0, score - cost)
		msg = "Zamiešané: −%d bodov" % cost
	else:
		score = maxi(0, score - 30)
	_refresh()
	save_game()
	_toast(msg)


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.theme = UiStyle.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)

	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 14
	top.offset_right = -14
	top.offset_top = 10
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	lbl_round = UiStyle.pill(top, "podium")
	lbl_time = UiStyle.pill(top, "time")
	lbl_score = UiStyle.pill(top, "trophy")
	lbl_pairs = UiStyle.pill(top)
	lbl_moves = UiStyle.pill(top, "hint")
	lbl_gems = UiStyle.pill(top, "gem", Color.WHITE)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	layout_pick = OptionButton.new()
	for path in LAYOUTS:
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		layout_pick.add_item("%s (%d)" % [d["name"], RandomLayout.fit(d["tiles"]).size()])
	layout_pick.add_separator()
	layout_pick.add_item(RANDOM_LABEL, LAYOUTS.size())
	layout_pick.item_selected.connect(func(i): layout_index = layout_pick.get_item_id(i); new_game())
	top.add_child(layout_pick)
	UiStyle.icon_button(top, "menu", "Menu – samostatné hry, rebríček, nastavenia, účet", func(): save_game(); menu_requested.emit("menu"))

	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_bottom = -6
	var bsb := UiStyle.glass_panel(20, 8)
	bsb.content_margin_left = 12
	bsb.content_margin_right = 12
	bar.add_theme_stylebox_override("panel", bsb)
	root.add_child(bar)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	bar.add_child(bottom)
	btn_new = UiStyle.icon_button(bottom, "new", "Nová hra", new_game)
	btn_hint = UiStyle.icon_button(bottom, "hint", "Nápoveda", hint)
	btn_undo = UiStyle.icon_button(bottom, "undo", "Späť", undo)
	btn_shuffle = UiStyle.icon_button(bottom, "shuffle", "Zamiešať", shuffle)
	btn_magnet = UiStyle.icon_button(bottom, "magnet", "Magnet – sám odstráni voľný pár", magnet)

	toast = Label.new()
	toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast.offset_top = -120
	toast.offset_bottom = -84
	toast.offset_left = -400
	toast.offset_right = 400
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_color", Color("fff3c4"))
	toast.add_theme_color_override("font_outline_color", Color.BLACK)
	toast.add_theme_constant_override("outline_size", 6)
	toast.modulate.a = 0.0
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast)


func _label(parent: Control) -> Label:
	var l := Label.new()
	l.add_theme_color_override("font_color", Color("f1ead8"))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, cb: Callable, icon_name := "", primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 50)
	if icon_name != "":
		b.icon = UiStyle.icon(icon_name)
	if primary:
		b.theme_type_variation = "PrimaryButton"
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _toast(text: String) -> void:
	toast.text = text
	var tw := create_tween()
	tw.tween_property(toast, "modulate:a", 1.0, 0.15)
	tw.tween_interval(1.6)
	tw.tween_property(toast, "modulate:a", 0.0, 0.4)


## Zobrazí dialóg a vráti jeho textový Label (dá sa neskôr aktualizovať).
func _show_dialog(title: String, text: String, buttons: Array) -> Label:
	_close_dialog()
	var root: Control = ui.get_child(0)
	dialog = PanelContainer.new()
	dialog.set_anchors_preset(Control.PRESET_CENTER)
	dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dialog.grow_vertical = Control.GROW_DIRECTION_BOTH
	dialog.add_theme_stylebox_override("panel", UiStyle.glass_panel(20, 28, UiStyle.GOLD))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	dialog.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", UiStyle.font_bold())
	t.add_theme_color_override("font_color", UiStyle.GOLD)
	t.add_theme_font_size_override("font_size", 38)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	for k in buttons.size():
		var bdef: Array = buttons[k]
		_button(h, bdef[0], bdef[1], "", k == 0)
	root.add_child(dialog)
	return l


func _close_dialog() -> void:
	if dialog != null:
		dialog.queue_free()
		dialog = null


func _shake(t: MjTile) -> void:
	var x := _tile_pos(rules.positions[t.index]).x
	var tw := create_tween()
	for d in [5.0, -5.0, 3.0, 0.0]:
		tw.tween_property(t, "position:x", x + d, 0.04)


# ---------------------------------------------------------------- ukladanie

func _save_path() -> String:
	return SAVE_CHALLENGE if challenge else SAVE_FREE


func save_game() -> void:
	autosave_timer = 0.0
	if challenge and ch_between_rounds:
		_save_between()
		return
	if not running and not (challenge and dialog != null):
		return
	if present.is_empty() or present.count(true) == 0:
		return
	var pos := []
	for p in rules.positions:
		pos.append([p.x, p.y, p.z])
	var data := {
		"version": SAVE_VERSION,
		"challenge": challenge,
		"layout_index": layout_index,
		"layout_name": layout_name,
		"positions": pos,
		"faces": faces,
		"present": present,
		"undo": undo_stack,
		"score": score,
		"elapsed": elapsed,
		"board_score": board_score,
		"ch_round": ch_round,
		"ch_boards": ch_boards,
		"ch_shuffles": ch_shuffles,
		"ch_total": ch_total,
		"ch_last_layout": ch_last_layout,
		"help_used": help_used,
		"special": rules.special,
		"ch_rewards": ch_rewards,
	}
	var f := FileAccess.open(_save_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
	LocalData.mark("save_challenge" if challenge else "save_free")


## Výzva medzi dvoma hrami: uloží sa len postup, po otvorení začne ďalšia hra.
func _save_between() -> void:
	var data := {"version": SAVE_VERSION, "challenge": true, "between": true, "score": score,
		"ch_round": ch_round, "ch_boards": ch_boards, "ch_total": ch_total,
		"ch_last_layout": ch_last_layout, "ch_rewards": ch_rewards}
	var f := FileAccess.open(SAVE_CHALLENGE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
	LocalData.mark("save_challenge")


func load_game() -> bool:
	var path := _save_path()
	if not FileAccess.file_exists(path):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY or int(data.get("version", 0)) < 1:
		return false
	if challenge and (data.get("between", false) or not data.has("board_score")):
		# medzi hrami (alebo uložené staršou verziou s časovým limitom) – pokračuje sa ďalšou hrou
		score = int(data.get("score", 0))
		ch_round = int(data.get("ch_round", 0))
		ch_boards = int(data.get("ch_boards", 0))
		ch_total = float(data.get("ch_total", 0.0))
		ch_last_layout = int(data.get("ch_last_layout", -1))
		ch_rewards = data.get("ch_rewards", []).duplicate()
		if not data.get("between", false):
			ch_round -= 1   # rozohraná hra zo starej verzie sa rozdá nanovo
		_next_round()
		_fresh_round = true
		return true
	var n: int = data["positions"].size()
	if n == 0 or data["faces"].size() != n or data["present"].size() != n:
		return false
	var pos := []
	for t in data["positions"]:
		pos.append(Vector3(t[0], t[1], t[2]))
	rules = SolitaireRules.new()
	rules.setup(pos)
	rules.special = []
	for v in data.get("special", []):
		rules.special.append(int(v))
	faces = data["faces"].duplicate()
	present = []
	for v in data["present"]:
		present.append(bool(v))
	undo_stack = []
	for pr in data["undo"]:
		undo_stack.append([int(pr[0]), int(pr[1])])
	layout_index = clampi(int(data["layout_index"]), 0, LAYOUTS.size())
	layout_name = str(data["layout_name"])
	score = int(data["score"])
	elapsed = float(data["elapsed"])
	board_score = int(data.get("board_score", 0))
	ch_round = int(data.get("ch_round", 1))
	ch_boards = int(data.get("ch_boards", 0))
	ch_shuffles = int(data.get("ch_shuffles", CH_BOARD_SHUFFLES))
	ch_total = float(data.get("ch_total", 0.0))
	ch_last_layout = int(data.get("ch_last_layout", -1))
	help_used = int(data.get("help_used", 0))
	ch_rewards = data.get("ch_rewards", []).duplicate()
	ch_between_rounds = false
	combo = 0
	last_match_time = -100.0
	selected = -1
	_close_dialog()
	_build_tiles()
	for i in n:
		if not present[i]:
			tiles[i].visible = false
	if not challenge:
		layout_pick.select(layout_pick.get_item_index(layout_index))
	running = true
	_refresh()
	if rules.available_pairs(present, faces).is_empty():
		_stuck()
	return true


func _delete_save() -> void:
	var path := _save_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	LocalData.mark("save_challenge" if challenge else "save_free")


func _load_stats() -> void:
	if FileAccess.file_exists(STATS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(STATS_PATH))
		if typeof(d) == TYPE_DICTIONARY:
			stats = d


func _record_result(key: String, sc: int, time_s: float) -> Dictionary:
	var rec: Dictionary = stats.get(key, {"wins": 0, "best_time": 0.0, "best_score": 0})
	var new_time: bool = float(rec["best_time"]) <= 0.0 or time_s < float(rec["best_time"])
	var new_score: bool = sc > int(rec["best_score"])
	rec["wins"] = int(rec["wins"]) + 1
	if new_time:
		rec["best_time"] = time_s
	rec["best_score"] = maxi(int(rec["best_score"]), sc)
	stats[key] = rec
	var f := FileAccess.open(STATS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(stats))
	LocalData.mark("stats")
	var out := rec.duplicate()
	out["new_time"] = new_time
	out["new_score"] = new_score
	return out


func _fmt_time(t: float) -> String:
	return "%02d:%02d" % [int(t) / 60, int(t) % 60]


func _celebrate() -> void:
	sfx.play("clear")
	var root: Control = ui.get_child(0)
	Fx.celebrate(root, get_viewport().get_visible_rect().size)


## Veľký nápis cez stred obrazovky; počas neho čas výzvy stojí a kamene sa nedajú klikať.
func _banner(title: String, sub: String, color: Color, duration := 2.6) -> void:
	ch_between_rounds = true
	var root: Control = ui.get_child(0)
	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", UiStyle.glass_panel(22, 32, color))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", UiStyle.font_bold())
	t.add_theme_font_size_override("font_size", 56)
	t.add_theme_color_override("font_color", color)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := Label.new()
	l.text = sub
	l.add_theme_font_size_override("font_size", 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	root.add_child(box)
	box.modulate.a = 0.0
	sfx.play("clear", 0.8)
	var tw := box.create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.25)
	tw.tween_interval(duration - 0.6)
	tw.tween_property(box, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func():
		box.queue_free()
		ch_between_rounds = false)


# ---------------------------------------------------------------- pomocníci

func _count(n: int) -> String:
	return str(n) if n > 0 else ""


func _with_count(text: String, n: int) -> String:
	return "%s [%d]" % [text, n] if n > 0 else text


## Magnet: sám odstráni jeden voľný pár.
func magnet() -> void:
	if not running or ch_between_rounds or dialog != null:
		return
	if Rewards.count("magnet") <= 0:
		_toast("Nemáš magnet – získaš ho za výhru")
		return
	var pairs := rules.available_pairs(present, faces)
	if pairs.is_empty():
		_toast("Žiadny voľný pár – skús Zamiešať")
		return
	Rewards.use("magnet")
	help_used += 1
	var pr: Array = pairs[rng.randi_range(0, pairs.size() - 1)]
	_remove_pair(pr[0], pr[1])
	_toast("Magnet (zostáva %d)" % Rewards.count("magnet"))


## Animované hviezdy vo výhernom dialógu.
func _add_stars(n: int) -> void:
	if dialog == null:
		return
	var v: VBoxContainer = dialog.get_child(0)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	v.move_child(row, 1)
	for i in 3:
		var st := StarIcon.new()
		st.filled = i < n
		st.custom_minimum_size = Vector2(52, 52)
		st.pivot_offset = Vector2(26, 26)
		st.scale = Vector2.ZERO
		row.add_child(st)
		var tw := st.create_tween()
		tw.tween_interval(0.25 + i * 0.3)
		tw.tween_callback(func(): if st.filled: sfx.play("select", 1.0 + i * 0.2))
		tw.tween_property(st, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


class StarIcon extends Control:
	var filled := true

	func _draw() -> void:
		var c := size * 0.5
		var pts := PackedVector2Array()
		for k in 10:
			var r := (size.x * 0.48) if k % 2 == 0 else (size.x * 0.2)
			var a := -PI / 2 + k * PI / 5
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		if filled:
			draw_colored_polygon(pts, Color("ffd166"))
		else:
			draw_colored_polygon(pts, Color(1, 1, 1, 0.12))
		pts.append(pts[0])
		draw_polyline(pts, Color("c48a00") if filled else Color(1, 1, 1, 0.35), 2.0, true)


## Keď sa zvyšok nedá rozdať úplne riešiteľne (napr. dva rovnaké kamene na sebe),
## zamieša aspoň tak, aby bol na doske hneď dostupný ťah.
func _fallback_shuffle(idx: Array, fs: Array) -> Dictionary:
	for attempt in 200:
		var pool := fs.duplicate()
		SolitaireRules._shuffle(pool, rng)
		var test_faces := faces.duplicate()
		var out := {}
		for k in idx.size():
			out[idx[k]] = pool[k]
			test_faces[idx[k]] = pool[k]
		if not rules.available_pairs(present, test_faces).is_empty():
			return out
	return {}


# ---------------------------------------------------------------- špeciálny pár

func _claim_special(a: int, b: int) -> void:
	rules.special = []
	var gems := SPECIAL_GEMS
	var pts := SPECIAL_POINTS
	if challenge:
		gems += 10 * (ch_level() - 1)
		pts *= ch_level()
		if is_boss_round():
			gems *= 2
	score += pts
	if challenge:
		board_score += pts
	var new_gifts := Rewards.add_gems(gems)
	undo_stack.clear()   # bonus sa nedá vrátiť krokom späť
	var mid: Vector2 = (tiles[a].position + tiles[b].position) * 0.5 + TILE_SIZE * 0.5
	var cyan := Color("22d3ee")
	Fx.ring(fx_layer, mid, cyan)
	Fx.sparkle(fx_layer, mid, cyan, 70)
	Fx.sparkle(fx_layer, mid, Color("ffd166"), 40)
	Fx.float_text(fx_layer, mid + Vector2(0, -70), "+%d drahokamov" % gems, Color("67e8f9"), 40)
	Fx.float_text(fx_layer, mid + Vector2(0, -20), "+%d bodov" % pts, Color("ffd166"), 32)
	sfx.play("clear", 1.25)
	_toast("Špeciálny pár! +%d bodov, +%d drahokamov" % [pts, gems])
	if new_gifts > 0 or Rewards.gifts() > 0:
		call_deferred("_show_gift")


func _show_gift() -> void:
	if gift_panel != null or Rewards.gifts() <= 0:
		return
	var root: Control = ui.get_child(0)
	gift_panel = GiftPicker.new()
	root.add_child(gift_panel)
	sfx.play("clear", 1.5)
	gift_panel.finished.connect(func():
		gift_panel = null
		_refresh())


func _any_matching_pair() -> Array:
	var by_key := {}
	for i in present.size():
		if present[i] and not rules.is_free(i, present):
			var k := TileDefs.match_key(faces[i])
			if by_key.has(k):
				return [by_key[k], i]
			by_key[k] = i
	return []
