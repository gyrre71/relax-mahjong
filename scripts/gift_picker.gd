class_name GiftPicker
extends Control
## Okno s výberom darčeka za 100 drahokamov. Zatvorí sa, keď si hráč vyberie všetky čakajúce darčeky.

signal finished

var _box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.glass_panel(22, 30, Color("22d3ee")))
	center.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 16)
	panel.add_child(_box)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)
	_rebuild()


func _rebuild() -> void:
	for c in _box.get_children():
		c.queue_free()
	var t := Label.new()
	t.text = "Darček za %d drahokamov!" % Rewards.GEMS_PER_GIFT
	t.add_theme_font_override("font", UiStyle.font_bold())
	t.add_theme_font_size_override("font_size", 36)
	t.add_theme_color_override("font_color", Color("67e8f9"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(t)
	var sub := Label.new()
	sub.text = "Vyber si pomocníka" + (" (čaká %d darčekov)" % Rewards.gifts() if Rewards.gifts() > 1 else "")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(sub)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_box.add_child(row)
	for g in Rewards.GIFTS:
		var id: String = g[0]
		var amount: int = g[1]
		var b := Button.new()
		b.custom_minimum_size = Vector2(170, 150)
		b.text = "%s\n×%d" % [Rewards.SHORT[id], amount]
		b.icon = UiStyle.icon(id if id != "time" else "time")
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 44)
		b.pressed.connect(func(): _choose(id, amount))
		row.add_child(b)


func _choose(id: String, amount: int) -> void:
	Rewards.take_gift(id, amount)
	if Rewards.gifts() > 0:
		_rebuild()
	else:
		finished.emit()
		queue_free()
