class_name Fx
extends RefCounted
## Vizuálne efekty: odlet páru, iskry/konfety, svetelný kruh, letiace body, oslava.
## Režim berie z Settings.effects: "sparkle", "confetti", "simple", "none".

static var _glow: Texture2D
static var _star: Texture2D


static func _glow_tex() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 32
		t.height = 32
		_glow = t
	return _glow


static func _star_tex() -> Texture2D:
	if _star == null:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for y in 32:
			for x in 32:
				var dx := absf(x - 15.5) / 15.5
				var dy := absf(y - 15.5) / 15.5
				# štvorcípa hviezdička: jas klesá od osí
				var v := clampf(1.0 - (dx * dy * 9.0 + (dx + dy) * 0.55), 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, v))
		_star = ImageTexture.create_from_image(img)
	return _star


## Odstránenie páru: kópie kameňov preletia k sebe a „prasknú“.
## tiles = dva MjTile (originály sa skryjú), parent = vrstva efektov v súradniciach dosky.
static func pair_removed(parent: Node2D, tiles: Array, points: int, combo: int, accent: Color) -> void:
	var mode := Settings.effects
	var centers := []
	for t in tiles:
		centers.append(t.position + (t.tile_size + Vector2(t.depth, t.depth)) * 0.5)
	var mid: Vector2 = (centers[0] + centers[1]) * 0.5
	if mode == "none":
		for t in tiles:
			t.visible = false
		return
	for k in tiles.size():
		var t: MjTile = tiles[k]
		var ghost := MjTile.new()
		ghost.face = t.face
		ghost.tile_size = t.tile_size
		ghost.depth = t.depth
		ghost.centered = true
		ghost.selected = true
		ghost.position = centers[k]
		parent.add_child(ghost)
		t.visible = false
		var tw := ghost.create_tween()
		if mode == "simple":
			tw.set_parallel(true)
			tw.tween_property(ghost, "scale", Vector2(1.25, 1.25), 0.25)
			tw.tween_property(ghost, "modulate:a", 0.0, 0.25)
			tw.chain().tween_callback(ghost.queue_free)
		else:
			var to: Vector2 = mid + (centers[k] - mid).limit_length(26.0)
			tw.set_parallel(true)
			tw.tween_property(ghost, "position", to, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(ghost, "scale", Vector2(1.12, 1.12), 0.2)
			tw.tween_property(ghost, "rotation", 0.18 if k == 0 else -0.18, 0.2)
			tw.chain().set_parallel(true)
			tw.tween_property(ghost, "scale", Vector2(0.2, 0.2), 0.14)
			tw.tween_property(ghost, "modulate:a", 0.0, 0.14)
			tw.chain().tween_callback(ghost.queue_free)
	if mode == "simple":
		float_text(parent, mid, "+%d" % points, accent, 34)
		return
	var delay := parent.create_tween()   # tween zanikne s rodičom (žiadne volanie po zrušení hry)
	delay.tween_interval(0.2)
	delay.tween_callback(func():
		ring(parent, mid, accent)
		if mode == "sparkle":
			sparkle(parent, mid, accent, 26 + combo * 8)
		else:
			confetti(parent, mid, 34 + combo * 10)
		float_text(parent, mid, "+%d" % points, accent, 36)
		if combo >= 1:
			float_text(parent, mid + Vector2(0, 42), "Kombo ×%d!" % (combo + 1), Color("ffb703"), 30 + combo * 3))


static func sparkle(parent: Node, pos: Vector2, color: Color, amount := 28) -> void:
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.75
	p.texture = _star_tex()
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = 140.0
	p.initial_velocity_max = 360.0
	p.damping_min = 180.0
	p.damping_max = 260.0
	p.gravity = Vector2(0, 120)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(color, 0.0))
	ramp.add_point(0.3, color.lightened(0.3))
	p.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	_fire(parent, p)
	# jemná žiara pod iskrami
	var g := CPUParticles2D.new()
	g.position = pos
	g.one_shot = true
	g.explosiveness = 1.0
	g.amount = 10
	g.lifetime = 0.5
	g.texture = _glow_tex()
	g.spread = 180.0
	g.initial_velocity_min = 20.0
	g.initial_velocity_max = 80.0
	g.gravity = Vector2.ZERO
	g.scale_amount_min = 1.1
	g.scale_amount_max = 2.0
	var gr := Gradient.new()
	gr.set_color(0, Color(color, 0.45))
	gr.set_color(1, Color(color, 0.0))
	g.color_ramp = gr
	g.material = mat
	_fire(parent, g)


static func confetti(parent: Node, pos: Vector2, amount := 40, up := false, spread := 180.0, speed := 420.0) -> void:
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 1.4
	p.direction = Vector2(0, -1)
	p.spread = spread
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.gravity = Vector2(0, 700)
	p.damping_min = 30.0
	p.damping_max = 80.0
	p.scale_amount_min = 6.0
	p.scale_amount_max = 11.0
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	var cols := Gradient.new()
	cols.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var palette := [Color("ef4444"), Color("f59e0b"), Color("22c55e"), Color("3b82f6"), Color("a855f7"), Color("ec4899")]
	cols.set_color(0, palette[0])
	cols.set_offset(1, 1.0)
	cols.set_color(1, palette[palette.size() - 1])
	for i in range(1, palette.size() - 1):
		cols.add_point(float(i) / palette.size(), palette[i])
	p.color_initial_ramp = cols
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.add_point(0.75, Color.WHITE)
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	_fire(parent, p)


static func ring(parent: Node, pos: Vector2, color: Color) -> void:
	var r := Ring.new()
	r.position = pos
	r.color = color
	parent.add_child(r)
	var tw := r.create_tween()
	tw.set_parallel(true)
	tw.tween_property(r, "radius", 95.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(r, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(r.queue_free)


static func float_text(parent: Node, pos: Vector2, text: String, color: Color, size := 34) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(300, size * 1.4)
	l.position = pos - l.size * 0.5
	l.pivot_offset = l.size * 0.5
	l.scale = Vector2(0.4, 0.4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 70.0, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.35)
	tw.chain().tween_callback(l.queue_free)


## Veľká oslava (dohrané kolo / výhra) – konfety z dolných rohov obrazovky.
static func celebrate(parent: Node, view_size: Vector2) -> void:
	if Settings.effects == "none":
		return
	for side in [0, 1]:
		var x := 40.0 if side == 0 else view_size.x - 40.0
		var p := CPUParticles2D.new()
		p.position = Vector2(x, view_size.y + 10)
		p.one_shot = true
		p.explosiveness = 0.85
		p.amount = 110
		p.lifetime = 2.2
		p.direction = Vector2(0.45 if side == 0 else -0.45, -1).normalized()
		p.spread = 22.0
		p.initial_velocity_min = view_size.y * 0.9
		p.initial_velocity_max = view_size.y * 1.45
		p.gravity = Vector2(0, view_size.y * 0.9)
		p.damping_min = 40.0
		p.damping_max = 120.0
		p.scale_amount_min = 7.0
		p.scale_amount_max = 13.0
		p.angular_velocity_min = -600.0
		p.angular_velocity_max = 600.0
		var cols := Gradient.new()
		cols.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		cols.set_color(0, Color("ef4444"))
		cols.set_color(1, Color("ec4899"))
		cols.add_point(0.2, Color("f59e0b"))
		cols.add_point(0.4, Color("22c55e"))
		cols.add_point(0.6, Color("3b82f6"))
		cols.add_point(0.8, Color("a855f7"))
		p.color_initial_ramp = cols
		_fire(parent, p, 3.0)


static func _fire(parent: Node, p: CPUParticles2D, life := 2.0) -> void:
	parent.add_child(p)
	p.emitting = true
	parent.get_tree().create_timer(life).timeout.connect(p.queue_free)


class Ring extends Node2D:
	var color := Color.WHITE
	var radius := 10.0:
		set(v):
			radius = v
			queue_redraw()

	func _draw() -> void:
		draw_arc(Vector2.ZERO, radius, 0, TAU, 48, color, 6.0, true)
		draw_arc(Vector2.ZERO, radius * 0.7, 0, TAU, 40, Color(color, 0.5), 3.0, true)
