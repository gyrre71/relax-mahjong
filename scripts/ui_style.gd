class_name UiStyle
extends RefCounted
## Spoločný vzhľad rozhrania: písmo, tlačidlá, polia, panely, ikony a pozadia plochy.

const GOLD := Color("e9c46a")
const GOLD_DARK := Color("b8860b")
const TEXT := Color("f4efe1")
const GLASS := Color(0.06, 0.09, 0.07, 0.78)

const BACKGROUNDS := {
	"plst": "Tradičná plsť",
	"bambus": "Bambusové drevo",
	"sakura": "Záhrada sakury",
	"jadeit": "Jadeit a zlato",
	"pergamen": "Starý pergamen",
	"lampiony": "Nočné lampióny",
	"porcelan": "Modrý porcelán",
	"koi": "Rybník s koi",
	"neonmesto": "Neónové mesto",
	"hory": "Hmlisté hory",
	"felt": "Zelené plátno",
	"jade": "Nefrit s vlnkami",
	"wood": "Drevený stôl",
	"night": "Nočné nebo",
	"lavender": "Levanduľa",
	"slate": "Tmavá bridlica",
}
const BG_ORDER := ["plst", "bambus", "sakura", "jadeit", "pergamen", "lampiony", "porcelan", "koi", "neonmesto", "hory",
	"felt", "jade", "wood", "night", "lavender", "slate"]
## predvolené pozadie podľa sady kameňov
const BG_FOR_THEME := {"classic": "plst", "ivory": "bambus", "jade": "jadeit", "porcelain": "lampiony", "neon": "neonmesto", "bold": "jade", "modern": "night", "symbols": "lavender", "dark": "slate"}

static var _theme: Theme
static var _icons := {}
static var _bold_font: Font


static func font_bold() -> Font:
	if _bold_font == null:
		_bold_font = load("res://assets/fonts/Inter-ExtraBold.otf")
	return _bold_font


static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://assets/icons/%s.png" % name)
	return _icons[name]


static func background_id() -> String:
	if Settings.background != "auto" and BACKGROUNDS.has(Settings.background):
		return Settings.background
	return BG_FOR_THEME.get(Settings.theme, "felt")


static func background_texture() -> Texture2D:
	return load("res://assets/bg/%s.jpg" % background_id())


static func box(bg: Color, radius := 14, border := Color(0, 0, 0, 0), bw := 0, shadow := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.anti_aliasing = true
	if shadow > 0:
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0, shadow * 0.6)
	return sb


## Panel z „matného skla“ (dialógy, prekrytia, kapsuly).
static func glass_panel(radius := 18, margin := 26, accent := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := box(GLASS, radius, accent if accent.a > 0 else Color(1, 1, 1, 0.14), 2, 10)
	sb.set_content_margin_all(margin)
	return sb


static func _button_boxes(base: Color, border: Color) -> Dictionary:
	var n := box(base, 14, border, 1, 4)
	n.border_width_top = 2
	n.border_color = border
	n.set_content_margin_all(10)
	n.content_margin_left = 16
	n.content_margin_right = 16
	var h := n.duplicate()
	h.bg_color = base.lightened(0.12)
	h.border_color = GOLD
	var p := n.duplicate()
	p.bg_color = base.darkened(0.18)
	p.shadow_size = 1
	p.shadow_offset = Vector2(0, 1)
	p.content_margin_top = 12
	p.content_margin_bottom = 8
	var d := n.duplicate()
	d.bg_color = Color(base, 0.45)
	d.border_color = Color(border, 0.3)
	d.shadow_size = 0
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.set_corner_radius_all(14)
	f.border_color = Color(GOLD, 0.8)
	f.set_border_width_all(2)
	return {"normal": n, "hover": h, "pressed": p, "disabled": d, "focus": f, "hover_pressed": p}


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = load("res://assets/fonts/Inter-SemiBold.otf")
	t.default_font_size = 21

	var bb := _button_boxes(Color("21362c"), Color(1, 1, 1, 0.16))
	for type in ["Button", "OptionButton", "MenuButton"]:
		for k in bb:
			t.set_stylebox(k, type, bb[k])
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, GOLD)
		t.set_color("font_focus_color", type, TEXT)
		t.set_color("font_disabled_color", type, Color(TEXT, 0.35))
		t.set_color("icon_normal_color", type, TEXT)
		t.set_color("icon_hover_color", type, Color.WHITE)
		t.set_color("icon_pressed_color", type, GOLD)
		t.set_color("icon_disabled_color", type, Color(TEXT, 0.3))
		t.set_constant("h_separation", type, 10)
		t.set_constant("icon_max_width", type, 28)

	# zlaté hlavné tlačidlo
	t.add_type("PrimaryButton")
	t.set_type_variation("PrimaryButton", "Button")
	var pb := _button_boxes(Color("d9a521"), Color("fff1b8"))
	pb["hover"].bg_color = Color("efbd3a")
	pb["hover"].border_color = Color.WHITE
	for k in pb:
		t.set_stylebox(k, "PrimaryButton", pb[k])
	for c in ["font_color", "font_hover_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_focus_color"]:
		t.set_color(c, "PrimaryButton", Color("2a1a00"))
	t.set_color("font_pressed_color", "PrimaryButton", Color("4a2f00"))
	t.set_color("icon_pressed_color", "PrimaryButton", Color("4a2f00"))
	t.set_font("font", "PrimaryButton", font_bold())

	# prepínač
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_hover_color", "CheckButton", Color.WHITE)
	t.set_color("font_pressed_color", "CheckButton", TEXT)
	for k in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(k, "CheckButton", StyleBoxEmpty.new())

	# vstupné pole
	var le := box(Color(0, 0, 0, 0.35), 12, Color(1, 1, 1, 0.18), 1)
	le.set_content_margin_all(12)
	var lef := le.duplicate()
	lef.border_color = GOLD
	lef.set_border_width_all(2)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", lef)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(TEXT, 0.45))
	t.set_color("caret_color", "LineEdit", GOLD)

	# rozbaľovacie menu
	var pm := box(Color("17241d"), 12, Color(1, 1, 1, 0.15), 1, 8)
	pm.set_content_margin_all(8)
	t.set_stylebox("panel", "PopupMenu", pm)
	t.set_stylebox("hover", "PopupMenu", box(Color(GOLD, 0.25), 8))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 10)

	t.set_color("font_color", "Label", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_stylebox("panel", "PanelContainer", glass_panel())

	# posuvník
	t.set_stylebox("scroll", "VScrollBar", box(Color(1, 1, 1, 0.06), 6))
	t.set_stylebox("grabber", "VScrollBar", box(Color(GOLD, 0.6), 6))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(GOLD, 6))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(GOLD, 6))
	_theme = t
	return t


## Kapsula s textom (HUD). Vráti Label vo vnútri.
static func pill(parent: Control, icon_name := "", tint := GOLD) -> Label:
	var pc := PanelContainer.new()
	var sb := box(Color(0, 0, 0, 0.42), 20, Color(1, 1, 1, 0.12), 1)
	sb.content_margin_left = 14
	sb.content_margin_right = 16
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(h)
	if icon_name != "":
		var tr := TextureRect.new()
		tr.texture = icon(icon_name)
		tr.custom_minimum_size = Vector2(22, 22)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.modulate = tint
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(tr)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 20)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	parent.add_child(pc)
	return l


## Pozadie plochy cez celú obrazovku (vrstva pod hrou).
static func make_backdrop() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = -10
	var tr := TextureRect.new()
	tr.name = "Bg"
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.texture = background_texture()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(tr)
	return layer


static func refresh_backdrop(layer: CanvasLayer) -> void:
	if layer != null:
		(layer.get_node("Bg") as TextureRect).texture = background_texture()


## Tlačidlo len s ikonou; popis sa ukáže ako bublina pri podržaní myši.
## Počet (napr. zostávajúce pomôcky) sa zobrazí v odznaku v rohu – pozri set_badge().
static func icon_button(parent: Control, icon_name: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = icon(icon_name)
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(66, 56)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 34)
	b.pressed.connect(cb)
	var badge := Label.new()
	badge.name = "Badge"
	badge.visible = false
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_font_override("font", font_bold())
	badge.add_theme_font_size_override("font_size", 15)
	badge.add_theme_color_override("font_color", Color("2a1a00"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = GOLD
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	sb.border_color = Color("2a1a00")
	sb.set_border_width_all(1)
	badge.add_theme_stylebox_override("normal", sb)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	badge.offset_top = -8
	badge.offset_right = 8
	b.add_child(badge)
	parent.add_child(b)
	return b


## Nastaví odznak s počtom ("" = skryť) a popis tlačidla.
static func set_badge(b: Button, text: String, tip := "") -> void:
	var badge: Label = b.get_node("Badge")
	badge.text = text
	badge.visible = text != ""
	if tip != "":
		b.tooltip_text = tip
