extends Node
## Režim Zásobník: klikni na voľný kameň a presunie sa do zásobníka so 4 miestami.
## Keď sú v zásobníku dva rovnaké kamene, zmiznú. Ak sa zásobník zaplní (4 rôzne
## kamene), úroveň je prehratá. Voľný kameň ako v klasickom mahjongu: nič na ňom
## neleží a má voľnú ľavú alebo pravú stranu.
## Od úrovne 5 sú niektoré páry otočené rubom nahor – klik na otočený voľný kameň
## ukáže jeho hodnotu, ďalším klikom ho vezmeš.

signal menu_requested(action: String)

const TILE_SIZE := Vector2(75, 100)
const DEPTH := 11.0
const TOP_BAR := 64.0
const BOTTOM_BAR := 76.0
const SLOTS := 4
const SLOT_SCALE := 1.05          # veľkosť kameňa v zásobníku (pri rozlíšení 1080 p)
const SLOT_GAP := 14.0
const TRAY_H := 150.0
const PROGRESS_PATH := "user://tray.json"
const FACEDOWN_FROM := 5          # od tejto úrovne sú niektoré páry otočené
const FACEDOWN_MAX := 24          # najviac otočených párov
const UNDOS_PER_LEVEL := 2
const HINTS_PER_LEVEL := 2
const COMBO_WINDOW := 3.0
const MOVE_TIME := 0.22

const GameScript := preload("res://scripts/game.gd")
const MINI := 15
const EASY := [3, 7, 6, 4, 14]        # Drak, Kríž, Hviezda, Motýľ, Okno
const MEDIUM := [1, 5, 9, 10, 11, 8]  # Pyramída, Srdce, Hrad, Diamant, Mačka, Kriváň
const HARD := [0, 2, 12, 13]          # Korytnačka, Pevnosť, Schody, Tehly

var rules := SolitaireRules.new()
var rng := RandomNumberGenerator.new()
var faces: Array = []
var present: Array = []      # kameň je na doske
var hidden: Array = []       # kameň je otočený rubom (ešte neodkrytý)
var tiles: Array = []        # MjTile na doske
var tray: Array = []         # [{"i": index, "node": MjTile}] v poradí vloženia
var level := 1
var score := 0               # skóre celej série úrovní
var level_score := 0
var layout_name := ""
var running := false
var busy := 0                # počet bežiacich presunov
var undo_left := 0
var hint_left := 0
var combo := 0
var last_match := -100.0
var clock := 0.0
var progress := {"level": 1, "score": 0, "best_level": 1, "best_score": 0}

var board: Node2D
var tiles_root: Node2D
var tray_layer: CanvasLayer
var tray_panel: PanelContainer
var tray_root: Node2D
var slot_boxes: Array = []
var sfx: Sfx
var ui: CanvasLayer
var lbl_level: Label
var lbl_score: Label
var lbl_left: Label
var lbl_hidden: Label
var btn_undo: Button
var btn_hint: Button
var btn_magnet: Button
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
	tray_layer = CanvasLayer.new()
	tray_layer.layer = 1
	add_child(tray_layer)
	tray_panel = PanelContainer.new()
	tray_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tray_panel.add_theme_stylebox_override("panel", UiStyle.glass_panel(22, 0, UiStyle.GOLD))
	tray_layer.add_child(tray_panel)
	for k in SLOTS:
		var b := Panel.new()
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.06)
		sb.border_color = Color(UiStyle.GOLD, 0.35)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		b.add_theme_stylebox_override("panel", sb)
		tray_layer.add_child(b)
		slot_boxes.append(b)
	tray_root = Node2D.new()
	tray_layer.add_child(tray_root)
	sfx = Sfx.new()
	add_child(sfx)
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	_load_progress()


func start(_unused := false, _unused2 := false) -> void:
	level = int(progress["level"])
	score = int(progress["score"])
	_start_level()


# ---------------------------------------------------------------- úrovne

func _pick_layout() -> int:
	if level <= 1:
		return MINI
	if level <= 4:
		return EASY[rng.randi_range(0, EASY.size() - 1)]
	if level <= 9:
		return MEDIUM[rng.randi_range(0, MEDIUM.size() - 1)]
	if rng.randf() < 0.3:
		return GameScript.LAYOUTS.size()   # náhodný tvar
	return HARD[rng.randi_range(0, HARD.size() - 1)]


func _start_level() -> void:
	_close_dialog()
	var ok := false
	for attempt in 20:
		if _setup(_pick_layout()):
			ok = true
			break
	if not ok:
		push_error("Zásobník: nepodarilo sa rozdať")
		return
	level_score = 0
	undo_left = UNDOS_PER_LEVEL
	hint_left = HINTS_PER_LEVEL
	combo = 0
	running = true
	_refresh()
	var sub := "%s · %d kameňov" % [layout_name, rules.positions.size()]
	var n_hidden := hidden.count(true) / 2
	if n_hidden > 0:
		sub += "\nOtočené páry: %d – klikni na ne a ukážu sa" % n_hidden
	_banner("Úroveň %d" % level, sub)


func _setup(index: int) -> bool:
	var data: Dictionary
	if index >= GameScript.LAYOUTS.size():
		data = RandomLayout.generate(rng)
	else:
		data = JSON.parse_string(FileAccess.get_file_as_string(GameScript.LAYOUTS[index]))
	var pos := []
	data["tiles"] = RandomLayout.fit(data["tiles"])
	for t in data["tiles"]:
		pos.append(Vector3(t[0], t[1], t[2]))
	var r := SolitaireRules.new()
	r.setup(pos)
	var all_pairs := TileDefs.full_pairs()
	SolitaireRules._shuffle(all_pairs, rng)
	var order := []
	var dealt := r.deal(range(pos.size()), all_pairs.slice(0, pos.size() / 2), rng, order)
	if dealt.is_empty():
		return false
	rules = r
	layout_name = data["name"]
	var n := pos.size()
	faces.resize(n)
	present.resize(n)
	hidden.resize(n)
	for i in n:
		faces[i] = dealt[i]
		present[i] = true
		hidden[i] = false
	if level >= FACEDOWN_FROM:
		var most := mini(FACEDOWN_MAX, mini(level - 2, order.size() / 3))
		most = maxi(1, most)
		var cnt := rng.randi_range(maxi(1, ceili(most / 3.0)), most)
		var pool := order.duplicate()
		SolitaireRules._shuffle(pool, rng)
		for k in mini(cnt, pool.size()):
			for i in pool[k]:
				hidden[int(i)] = true
	_clear_tray()
	_build_tiles()
	return true


func _build_tiles() -> void:
	for c in tiles_root.get_children():
		tiles_root.remove_child(c)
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
		var t := MjTile.new()
		t.index = i
		t.tile_size = TILE_SIZE
		t.depth = DEPTH
		t.face = faces[i]
		t.face_down = hidden[i]
		t.position = _tile_pos(rules.positions[i])
		tiles_root.add_child(t)
		tiles[i] = t
	_layout()
	_update_dim()


func _tile_pos(p: Vector3) -> Vector2:
	return Vector2(p.x * TILE_SIZE.x - p.z * DEPTH, p.y * TILE_SIZE.y - p.z * DEPTH)


## Kameň sa dá vziať ako v klasickom mahjongu: nič na ňom neleží
## a má voľnú ľavú alebo pravú stranu.
func is_open(i: int) -> bool:
	return present[i] and rules.is_free(i, present)


func _update_dim() -> void:
	for i in tiles.size():
		if tiles[i] != null and present[i]:
			var d := not is_open(i)
			tiles[i].dimmed = d
			if d:
				tiles[i].self_modulate = Color(0.56, 0.56, 0.6)


# ---------------------------------------------------------------- rozmiestnenie

func _ui_scale() -> float:
	return clampf(get_viewport().get_visible_rect().size.y / 1080.0, 0.55, 1.6)


func _slot_scale() -> float:
	return SLOT_SCALE * _ui_scale()


func _slot_pos(k: int) -> Vector2:
	var s := _slot_scale()
	var w := (TILE_SIZE.x + DEPTH) * s
	var total := w * SLOTS + SLOT_GAP * _ui_scale() * (SLOTS - 1)
	var vs := get_viewport().get_visible_rect().size
	var x0 := (vs.x - total) * 0.5
	var y := vs.y - BOTTOM_BAR - (TRAY_H * _ui_scale() + (TILE_SIZE.y + DEPTH) * s) * 0.5 - 6.0
	return Vector2(x0 + k * (w + SLOT_GAP * _ui_scale()), y)


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	# panel zásobníka
	var s := _slot_scale()
	var p0 := _slot_pos(0)
	var p3 := _slot_pos(SLOTS - 1)
	var pad := 16.0 * _ui_scale()
	tray_panel.position = p0 - Vector2(pad, pad)
	tray_panel.size = (p3 - p0) + (TILE_SIZE + Vector2(DEPTH, DEPTH)) * s + Vector2(pad, pad) * 2.0
	for k in SLOTS:
		slot_boxes[k].position = _slot_pos(k)
		slot_boxes[k].size = TILE_SIZE * s
	for k in tray.size():
		var n: MjTile = tray[k]["node"]
		n.position = _slot_pos(k)
		n.scale = Vector2(s, s)
	# doska
	if rules.positions.is_empty():
		return
	var minp := Vector2(INF, INF)
	var maxp := Vector2(-INF, -INF)
	for p in rules.positions:
		var px := _tile_pos(p)
		minp = minp.min(px)
		maxp = maxp.max(px + TILE_SIZE + Vector2(DEPTH, DEPTH))
	var top := TOP_BAR + 6.0
	var bottom := tray_panel.position.y - 10.0
	var area := Rect2(Vector2(10, top), Vector2(vs.x - 20, bottom - top))
	var size := maxp - minp
	var sc := minf(area.size.x / size.x, area.size.y / size.y)
	board.scale = Vector2(sc, sc)
	board.position = area.position + (area.size - size * sc) * 0.5 - minp * sc


# ---------------------------------------------------------------- hranie

func _process(delta: float) -> void:
	clock += delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if dialog != null or not running or _banner_on:
			return
		click_at(board.get_global_transform().affine_inverse() * event.position)


func _hit(p: Vector2) -> int:
	var kids := tiles_root.get_children()
	for k in range(kids.size() - 1, -1, -1):
		var t: MjTile = kids[k]
		if present[t.index] and t.contains_local(p - t.position):
			return t.index
	return -1


## Klik na miesto na doske (v súradniciach dosky).
func click_at(p: Vector2) -> void:
	var i := _hit(p)
	if i >= 0:
		click_tile(i)


func click_tile(i: int) -> void:
	if not running or not present[i]:
		return
	if not is_open(i):
		_shake(tiles[i])
		sfx.play("error")
		return
	if hidden[i]:
		reveal(i)
		return
	take(i)


## Otočí kameň lícom nahor (zostane odkrytý).
func reveal(i: int) -> void:
	hidden[i] = false
	var t: MjTile = tiles[i]
	var base := t.position.x
	var tw := t.create_tween()
	tw.tween_property(t, "scale:x", 0.0, 0.1)
	tw.parallel().tween_property(t, "position:x", base + TILE_SIZE.x * 0.5, 0.1)
	tw.tween_callback(func(): t.face_down = false)
	tw.tween_property(t, "scale:x", 1.0, 0.12)
	tw.parallel().tween_property(t, "position:x", base, 0.12)
	sfx.play("select", 1.2)
	_refresh()


## Presunie voľný kameň z dosky do zásobníka.
func take(i: int) -> void:
	if tray.size() >= SLOTS:
		return
	_clear_hints()
	present[i] = false
	var src: MjTile = tiles[i]
	src.visible = false
	var n := MjTile.new()
	n.index = i
	n.tile_size = TILE_SIZE
	n.depth = DEPTH
	n.face = faces[i]
	tray_root.add_child(n)
	n.position = src.get_global_transform().origin
	n.scale = board.scale
	var match_k := -1
	for k in tray.size():
		if rules.key_of(tray[k]["i"], faces) == rules.key_of(i, faces):
			match_k = k
			break
	tray.append({"i": i, "node": n})
	var slot := tray.size() - 1
	busy += 1
	var tw := n.create_tween().set_parallel(true)
	tw.tween_property(n, "position", _slot_pos(slot), MOVE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "scale", Vector2(_slot_scale(), _slot_scale()), MOVE_TIME)
	sfx.play("select")
	_update_dim()
	_refresh()
	if match_k >= 0:
		var a: Dictionary = tray[match_k]
		var b: Dictionary = tray[slot]
		tray.erase(a)
		tray.erase(b)
		tw.chain().tween_callback(func():
			busy -= 1
			_pair_done(a, b))
	else:
		tw.chain().tween_callback(func():
			busy -= 1
			_after_move())


func _pair_done(a: Dictionary, b: Dictionary) -> void:
	if clock - last_match <= COMBO_WINDOW:
		combo = mini(combo + 1, 5)
	else:
		combo = 0
	last_match = clock
	var pts := (10 + combo * 5) * level
	level_score += pts
	score += pts
	var na: MjTile = a["node"]
	var nb: MjTile = b["node"]
	# Fx počíta s polohou bez mierky – dočasne prepočítame do mierky 1
	var holder := Node2D.new()
	holder.scale = na.scale
	tray_root.add_child(holder)
	for n in [na, nb]:
		var gp: Vector2 = n.position
		tray_root.remove_child(n)
		holder.add_child(n)
		n.scale = Vector2.ONE
		n.position = gp / holder.scale.x
	Fx.pair_removed(holder, [na, nb], pts, combo, Color(TileDefs.theme()["accent"]))
	var ht := holder.create_tween()
	ht.tween_interval(2.5)
	ht.tween_callback(holder.queue_free)
	sfx.play("match", 1.0 + combo * 0.07)
	_arrange_tray()
	_refresh()
	_after_move()


func _arrange_tray() -> void:
	for k in tray.size():
		var n: MjTile = tray[k]["node"]
		var tw := n.create_tween()
		tw.tween_property(n, "position", _slot_pos(k), 0.15)


func _after_move() -> void:
	if not running or busy > 0:
		return
	if present.count(true) == 0 and tray.is_empty():
		_level_won()
	elif tray.size() >= SLOTS:
		_level_lost()


func _level_won() -> void:
	running = false
	var bonus := 100 * level + undo_left * 25 * level
	score += bonus
	level_score += bonus
	var reward := Rewards.grant_random(rng, 2 if level % 5 == 0 else 1)
	level += 1
	progress["level"] = level
	progress["score"] = score
	progress["best_level"] = maxi(int(progress["best_level"]), level)
	progress["best_score"] = maxi(int(progress["best_score"]), score)
	_save_progress()
	_refresh()
	sfx.play("clear")
	Fx.celebrate(ui.get_child(0), get_viewport().get_visible_rect().size)
	var txt := "Body za úroveň: %d (bonus %d)\nCelkové skóre: %d" % [level_score, bonus, score]
	txt += "\nOdmena: " + Rewards.names_of(reward)
	if level == FACEDOWN_FROM:
		txt += "\n\nOd teraz budú niektoré páry otočené rubom nahor!"
	_show_dialog("Úroveň %d hotová!" % (level - 1), txt,
		[["Ďalšia úroveň", _start_level], ["Menu", func(): menu_requested.emit("menu")]])


func _level_lost() -> void:
	running = false
	sfx.play("error")
	var btns := []
	if undo_left > 0:
		btns.append(["Späť (%d)" % undo_left, func(): _close_dialog(); running = true; undo()])
	btns.append(["Skúsiť znova", retry])
	btns.append(["Menu", func(): menu_requested.emit("menu")])
	_show_dialog("Zásobník je plný", "V zásobníku sú 4 rôzne kamene.\nÚroveň %d sa začne odznova (skóre série zostáva %d)." % [level, score - level_score], btns)


func retry() -> void:
	score -= level_score
	_start_level()


# ---------------------------------------------------------------- pomocníci

## Vráti posledný kameň zo zásobníka späť na dosku.
func undo() -> void:
	if not running or busy > 0 or tray.is_empty():
		return
	if undo_left <= 0:
		_toast("V tejto úrovni už nemáš Späť")
		sfx.play("error")
		return
	undo_left -= 1
	var e: Dictionary = tray.pop_back()
	var i: int = e["i"]
	var n: MjTile = e["node"]
	present[i] = true
	var dst: MjTile = tiles[i]
	busy += 1
	var tw := n.create_tween().set_parallel(true)
	tw.tween_property(n, "position", dst.get_global_transform().origin, MOVE_TIME)
	tw.tween_property(n, "scale", board.scale, MOVE_TIME)
	tw.chain().tween_callback(func():
		busy -= 1
		n.queue_free()
		dst.visible = true
		_update_dim())
	combo = 0
	_refresh()


## Zvýrazní kameň, ktorý sa hodí do zásobníka (alebo voľný pár na doske).
func hint() -> void:
	if not running or busy > 0:
		return
	var pick := _hint_tiles()
	if pick.is_empty():
		_toast("Odkry otočené kamene – žiadny známy pár")
		return
	if hint_left > 0:
		hint_left -= 1
	elif Rewards.use("hint"):
		_toast("Nápoveda zo skladu (zostáva %d)" % Rewards.count("hint"))
	else:
		_toast("Nápovedy došli")
		sfx.play("error")
		return
	_clear_hints()
	for i in pick:
		tiles[i].hinted = true
	_refresh()
	get_tree().create_timer(1.8).timeout.connect(_clear_hints)


func _hint_tiles() -> Array:
	var open := []
	for i in present.size():
		if is_open(i) and not hidden[i]:
			open.append(i)
	for e in tray:
		for i in open:
			if rules.key_of(i, faces) == rules.key_of(e["i"], faces):
				return [i]
	for a in open.size():
		for b in range(a + 1, open.size()):
			if rules.key_of(open[a], faces) == rules.key_of(open[b], faces):
				return [open[a], open[b]]
	return []


func _clear_hints() -> void:
	for t in tiles:
		if t != null and is_instance_valid(t):
			t.hinted = false


## Magnet: vytiahne pár pre kameň v zásobníku (aj spod iných kameňov).
func magnet() -> void:
	if not running or busy > 0:
		return
	if Rewards.count("magnet") <= 0:
		_toast("Nemáš magnet – získaš ho za dohrané úrovne")
		sfx.play("error")
		return
	var target := -1
	if not tray.is_empty():
		var k := rules.key_of(tray[0]["i"], faces)
		for i in present.size():
			if present[i] and rules.key_of(i, faces) == k:
				target = i
				break
	else:
		var open := []
		for i in present.size():
			if is_open(i):
				open.append(i)
		if not open.is_empty():
			target = open[0]
	if target < 0:
		return
	Rewards.use("magnet")
	if not tray.is_empty():
		hidden[target] = false
		tiles[target].face_down = false
		_force_take(target)
	else:
		hidden[target] = false
		tiles[target].face_down = false
		var k2 := rules.key_of(target, faces)
		var partner := -1
		for i in present.size():
			if i != target and present[i] and rules.key_of(i, faces) == k2:
				partner = i
				break
		_force_take(target)
		if partner >= 0:
			hidden[partner] = false
			tiles[partner].face_down = false
			_force_take(partner)
	_toast("Magnet (zostáva %d)" % Rewards.count("magnet"))


func _force_take(i: int) -> void:
	take(i)


# ---------------------------------------------------------------- UI

func _refresh() -> void:
	lbl_level.text = "Úroveň %d" % level
	lbl_score.text = "Skóre %d" % score
	lbl_left.text = "Kamene %d" % present.count(true)
	var h := 0
	for i in hidden.size():
		if hidden[i] and present[i]:
			h += 1
	lbl_hidden.get_parent().get_parent().visible = h > 0
	lbl_hidden.text = "Otočené %d" % h
	UiStyle.set_badge(btn_undo, str(undo_left))
	UiStyle.set_badge(btn_hint, str(hint_left + Rewards.count("hint")))
	UiStyle.set_badge(btn_magnet, str(Rewards.count("magnet")))


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 2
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
	lbl_level = UiStyle.pill(top, "tray")
	lbl_score = UiStyle.pill(top, "trophy")
	lbl_left = UiStyle.pill(top)
	lbl_hidden = UiStyle.pill(top, "help")
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	UiStyle.icon_button(top, "menu", "Menu", func(): menu_requested.emit("menu"))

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
	UiStyle.icon_button(bottom, "new", "Začať úroveň odznova", func():
		_show_dialog("Začať úroveň odznova?", "Body z tejto úrovne sa stratia.",
			[["Odznova", retry], ["Hrať ďalej", _close_dialog]]))
	btn_undo = UiStyle.icon_button(bottom, "undo", "Späť – vráti posledný kameň zo zásobníka", undo)
	btn_hint = UiStyle.icon_button(bottom, "hint", "Nápoveda", hint)
	btn_magnet = UiStyle.icon_button(bottom, "magnet", "Magnet – vytiahne pár ku kameňu v zásobníku", magnet)

	toast = Label.new()
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.offset_top = 84
	toast.offset_bottom = 120
	toast.offset_left = -400
	toast.offset_right = 400
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_color", Color("fff3c4"))
	toast.add_theme_color_override("font_outline_color", Color.BLACK)
	toast.add_theme_constant_override("outline_size", 6)
	toast.modulate.a = 0.0
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast)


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


func _show_dialog(title: String, text: String, buttons: Array) -> void:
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
		_button(h, buttons[k][0], buttons[k][1], "", k == 0)
	root.add_child(dialog)


func _close_dialog() -> void:
	if dialog != null:
		dialog.queue_free()
		dialog = null


var _banner_on := false

func _banner(title: String, sub: String) -> void:
	_banner_on = true
	var root: Control = ui.get_child(0)
	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", UiStyle.glass_panel(22, 32, UiStyle.GOLD))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", UiStyle.font_bold())
	t.add_theme_font_size_override("font_size", 56)
	t.add_theme_color_override("font_color", UiStyle.GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := Label.new()
	l.text = sub
	l.add_theme_font_size_override("font_size", 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	root.add_child(box)
	box.modulate.a = 0.0
	var tw := box.create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.25)
	tw.tween_interval(1.4)
	tw.tween_property(box, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func():
		box.queue_free()
		_banner_on = false)


func _shake(t: MjTile) -> void:
	var x := t.position.x
	var tw := create_tween()
	for d in [5.0, -5.0, 3.0, 0.0]:
		tw.tween_property(t, "position:x", x + d, 0.04)


func _clear_tray() -> void:
	for e in tray:
		if is_instance_valid(e["node"]):
			e["node"].queue_free()
	tray.clear()
	for c in tray_root.get_children():
		c.queue_free()


# ---------------------------------------------------------------- postup

func _load_progress() -> void:
	if FileAccess.file_exists(PROGRESS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PROGRESS_PATH))
		if d is Dictionary:
			for k in progress:
				progress[k] = int(d.get(k, progress[k]))


func _save_progress() -> void:
	var f := FileAccess.open(PROGRESS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(progress))
	LocalData.mark("tray")


## Volá menu pri odchode – postup sa ukladá po každej dohranej úrovni.
func save_game() -> void:
	pass


static func saved_level() -> int:
	if FileAccess.file_exists(PROGRESS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PROGRESS_PATH))
		if d is Dictionary:
			return int(d.get("level", 1))
	return 1
