class_name MjTile
extends Node2D
## Jeden kameň: kreslí telo (bok + líce) a motív podľa zvolenej sady.

var index := -1
var face := "":
	set(v):
		face = v
		queue_redraw()
var tile_size := Vector2(75, 100)
var depth := 7.0
var theme_id := ""        # "" = aktuálna sada (TileDefs.theme_id)
var centered := false     # kreslenie okolo stredu (pre animované kópie)

var selected := false:
	set(v):
		selected = v
		queue_redraw()
var hinted := false:
	set(v):
		hinted = v
		queue_redraw()
var shine := 0.0:
	set(v):
		shine = v
		queue_redraw()
var _shine_tw: Tween
var special := false:
	set(v):
		special = v
		if _shine_tw != null:
			_shine_tw.kill()
			_shine_tw = null
		if v and is_inside_tree():
			_start_shine()
		queue_redraw()
var face_down := false:   # otočený kameň – kreslí sa rub (režim Zásobník)
	set(v):
		face_down = v
		queue_redraw()
var dimmed := false:
	set(v):
		dimmed = v
		self_modulate = Color(0.68, 0.68, 0.68) if v else Color.WHITE

static var _styles := {}


static func _box(bg: String, border: String, bw: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(bg)
	sb.border_color = Color(border)
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


static func _overlay(bg: String, border: String, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Color(bg), 0.42)
	sb.border_color = Color(border)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


static func styles_for(id: String) -> Dictionary:
	if not _styles.has(id):
		var t := TileDefs.theme(id)
		var r: int = t["radius"]
		_styles[id] = {
			"side": _box(t["side"], t["side_border"], 1, r),
			"mid": _box(t["mid"], t["border"], 1, r),
			"face": _box(t["face"], t["border"], 1, r),
			"sel": _box(t["sel"], t["sel_border"], 3, r),
			"hint": _box(t["hint"], t["hint_border"], 3, r),
			"sel_ov": _overlay(t["sel"], t["sel_border"], r),
			"hint_ov": _overlay(t["hint"], t["hint_border"], r),
		}
	return _styles[id]


func _ready() -> void:
	if special and _shine_tw == null:
		_start_shine()


func _start_shine() -> void:
	_shine_tw = create_tween().set_loops()
	_shine_tw.tween_property(self, "shine", 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	_shine_tw.tween_property(self, "shine", 0.0, 0.9).set_trans(Tween.TRANS_SINE)


func _draw() -> void:
	var id := theme_id if theme_id != "" else TileDefs.theme_id
	var st := styles_for(id)
	if centered:
		draw_set_transform(-(tile_size + Vector2(depth, depth)) * 0.5)
	if special:
		# zlatá žiara okolo kameňa
		var g := 5.0 + shine * 5.0
		var glow := StyleBoxFlat.new()
		glow.bg_color = Color(1.0, 0.82, 0.3, 0.35 + shine * 0.35)
		glow.set_corner_radius_all(int(TileDefs.theme(id)["radius"]) + 6)
		glow.anti_aliasing = true
		draw_style_box(glow, Rect2(Vector2(-g, -g), tile_size + Vector2(depth, depth) + Vector2(g, g) * 2.0))
	draw_style_box(st["side"], Rect2(Vector2(depth, depth), tile_size))
	draw_style_box(st["mid"], Rect2(Vector2(depth * 0.5, depth * 0.5), tile_size))
	if face_down:
		_draw_back(id)
		return
	var sb: StyleBox = st["face"]
	if selected:
		sb = st["sel"]
	elif hinted:
		sb = st["hint"]
	draw_style_box(sb, Rect2(Vector2.ZERO, tile_size))
	var ftex := TileDefs.face_texture(id)
	if ftex != null:
		draw_texture_rect(ftex, Rect2(Vector2.ZERO, tile_size), false)
		if selected:
			draw_style_box(st["sel_ov"], Rect2(Vector2.ZERO, tile_size))
		elif hinted:
			draw_style_box(st["hint_ov"], Rect2(Vector2.ZERO, tile_size))
	if face != "":
		var pad := tile_size.x * float(TileDefs.theme(id).get("pad", 0.08))
		draw_texture_rect(TileDefs.texture(face, id), Rect2(Vector2(pad, pad), tile_size - Vector2(pad, pad) * 2.0), false)
	if special:
		var r := Rect2(Vector2(1.5, 1.5), tile_size - Vector2(3, 3))
		var frame := StyleBoxFlat.new()
		frame.draw_center = false
		frame.border_color = Color("f2b705").lerp(Color("fff1a8"), shine)
		frame.set_border_width_all(int(max(3.0, tile_size.x * 0.06)))
		frame.set_corner_radius_all(int(TileDefs.theme(id)["radius"]))
		frame.anti_aliasing = true
		draw_style_box(frame, r)
		_draw_gem(Vector2(tile_size.x - tile_size.x * 0.17, tile_size.x * 0.17), tile_size.x * 0.13)


## Rub kameňa: farba boku sady, zlatý rámik a kosoštvorcový vzor s otáznikom.
func _draw_back(id: String) -> void:
	var t := TileDefs.theme(id)
	var r: int = t["radius"]
	var base := Color(t.get("bg", "263f33")).lightened(0.12)
	var acc := Color(t.get("accent", "ffd166"))
	var sb := _box(t["side"], t["side_border"], 2, r)
	sb.bg_color = base
	sb.border_color = Color(acc, 0.6)
	draw_style_box(sb, Rect2(Vector2.ZERO, tile_size))
	if hinted or selected:
		draw_style_box(styles_for(id)["hint_ov" if hinted else "sel_ov"], Rect2(Vector2.ZERO, tile_size))
	var m := tile_size.x * 0.1
	var inner := Rect2(Vector2(m, m), tile_size - Vector2(m, m) * 2.0)
	var fr := StyleBoxFlat.new()
	fr.draw_center = false
	fr.border_color = Color(acc, 0.85)
	fr.set_border_width_all(int(max(2.0, tile_size.x * 0.035)))
	fr.set_corner_radius_all(maxi(2, r - 3))
	fr.anti_aliasing = true
	draw_style_box(fr, inner)
	var lat := Color(acc, 0.22)
	var step := inner.size.x / 3.0
	var y := inner.position.y + step * 0.5
	while y < inner.end.y:
		var x := inner.position.x + step * 0.5
		while x < inner.end.x:
			var d := step * 0.32
			draw_colored_polygon(PackedVector2Array([Vector2(x, y - d), Vector2(x + d, y), Vector2(x, y + d), Vector2(x - d, y)]), lat)
			x += step
		y += step
	var c := tile_size * 0.5
	var R := tile_size.x * 0.26
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -R * 1.25), c + Vector2(R, 0), c + Vector2(0, R * 1.25), c + Vector2(-R, 0)]), base.darkened(0.35))
	draw_polyline(PackedVector2Array([c + Vector2(0, -R * 1.25), c + Vector2(R, 0), c + Vector2(0, R * 1.25), c + Vector2(-R, 0), c + Vector2(0, -R * 1.25)]), acc, max(2.0, tile_size.x * 0.03), true)
	var font := ThemeDB.fallback_font
	var fs := int(tile_size.x * 0.42)
	var w := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, c + Vector2(-w * 0.5, fs * 0.36), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, acc)


## Malý drahokam (odznak špeciálneho kameňa).
func _draw_gem(c: Vector2, r: float) -> void:
	var outer := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, -r * 0.2), c + Vector2(0, r * 1.1), c + Vector2(-r, -r * 0.2)])
	draw_colored_polygon(outer, Color("22d3ee"))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, -r * 0.2), c + Vector2(0, -r * 0.05)]), Color("a5f3fc"))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.05), c + Vector2(r, -r * 0.2), c + Vector2(0, r * 1.1)]), Color("0e7490"))
	outer.append(outer[0])
	draw_polyline(outer, Color("083344"), max(1.5, r * 0.18), true)


func contains_local(p: Vector2) -> bool:
	return Rect2(Vector2.ZERO, tile_size).has_point(p)
