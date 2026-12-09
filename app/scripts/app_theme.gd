extends RefCounted
## App တစ်ခုလုံးအတွက် အရောင်၊ ဖောင့်နှင့် စတိုင်များ

## Noto Sans Myanmar (Regular) ဖိုင်ကို ဒီနေရာမှာ ထည့်ပါ။ မရှိရင် ဖုန်း၏ system font ကို သုံးမည်။
const Categories := preload("res://scripts/categories.gd")

const FONT_PATH := "res://fonts/NotoSansMyanmar-Regular.ttf"

const BG := Color("f4f5fb")
const CARD := Color("ffffff")
const INK := Color("111827")
const MUTED := Color("6b7280")
const ACCENT := Color("4f46e5")
const SOFT := Color("e8eaee")
const BORDER := Color("e5e7eb")
const NOTE_BG := Color("eef0ff")
const UP := Color("16a34a")
const DOWN := Color("dc2626")


static func make_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		var f := load(FONT_PATH) as Font
		if f != null:
			return f
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(
		["Noto Sans Myanmar", "Myanmar Text", "Padauk", "Myanmar Sangam MN", "sans-serif"]
	)
	sys.allow_system_fallback = true
	return sys


static func box(color: Color, radius: int, margin_h: int, margin_v: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


## အမျိုးအစားကို အရောင်အသွေးပါသော ကျွတ်ပုံလေး (pill chip) အဖြစ် ပြသည်။
static func make_chip(category: String) -> Control:
	var color := Categories.color(category)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", box(Color(color, 0.12), 20, 14, 4))
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = Categories.label(category)
	label.theme_type_variation = &"ChipLabel"
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(label)
	return chip


## သတင်းကတ်၏ ဘယ်ဘက်အစွန်းတွင် အမျိုးအစားအရောင် အစင်း ထည့်သည်။
static func card_style(category: String) -> StyleBoxFlat:
	return card_style_color(Categories.color(category))


static func card_style_color(color: Color) -> StyleBoxFlat:
	var sb := box(CARD, 26, 24, 22)
	sb.border_width_left = 7
	sb.border_color = color
	sb.shadow_color = Color(0.1, 0.12, 0.3, 0.07)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 4)
	return sb


## Menu tab (PanelContainer + Label)။ ရွေးထားလျှင် အရောင်အပြည့်၊ မရွေးလျှင် အရောင်ဖျော့
static func style_tab(panel: PanelContainer, label: Label, category: String, selected: bool) -> void:
	var color := Categories.color(category)
	panel.add_theme_stylebox_override("panel", box(color if selected else Color(color, 0.12), 28, 24, 12))
	label.add_theme_color_override("font_color", Color.WHITE if selected else color)


static func build() -> Theme:
	var t := Theme.new()
	var font := make_font()
	t.default_font = font
	t.default_font_size = 20

	var bold := FontVariation.new()
	bold.base_font = font
	bold.variation_embolden = 0.5

	# Labels
	t.set_color("font_color", "Label", INK)
	t.set_constant("line_spacing", "Label", 0)

	t.set_type_variation("HeaderLabel", "Label")
	t.set_font("font", "HeaderLabel", bold)
	t.set_font_size("font_size", "HeaderLabel", 36)

	t.set_type_variation("TitleLabel", "Label")
	t.set_font("font", "TitleLabel", bold)
	t.set_font_size("font_size", "TitleLabel", 24)

	t.set_type_variation("ChipLabel", "Label")
	t.set_font("font", "ChipLabel", bold)
	t.set_font_size("font_size", "ChipLabel", 16)

	t.set_type_variation("MutedLabel", "Label")
	t.set_color("font_color", "MutedLabel", MUTED)
	t.set_font_size("font_size", "MutedLabel", 17)

	t.set_type_variation("SummaryLabel", "Label")
	t.set_color("font_color", "SummaryLabel", MUTED)
	t.set_font_size("font_size", "SummaryLabel", 20)

	# Card: အဖြူ၊ ထောင့်ဝိုင်း၊ ဘောင်ပါး၊ အရိပ်ပျော့
	var card := box(CARD, 22, 22, 20)
	card.set_border_width_all(1)
	card.border_color = BORDER
	card.shadow_color = Color(0, 0, 0, 0.05)
	card.shadow_size = 8
	card.shadow_offset = Vector2(0, 2)
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", card)

	# မှတ်ချက်ဘောက်စ်
	t.set_type_variation("NoteBox", "PanelContainer")
	t.set_stylebox("panel", "NoteBox", box(NOTE_BG, 16, 18, 14))

	# Buttons (ပျော့ပျောင်းသော pill ပုံ)
	t.set_stylebox("normal", "Button", box(SOFT, 26, 22, 10))
	t.set_stylebox("hover", "Button", box(SOFT.darkened(0.06), 26, 22, 10))
	t.set_stylebox("pressed", "Button", box(SOFT.darkened(0.12), 26, 22, 10))
	t.set_stylebox("disabled", "Button", box(SOFT.lightened(0.3), 26, 22, 10))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", MUTED)

	# Primary button
	t.set_type_variation("PrimaryButton", "Button")
	t.set_font("font", "PrimaryButton", bold)
	t.set_font_size("font_size", "PrimaryButton", 22)
	t.set_stylebox("normal", "PrimaryButton", box(ACCENT, 20, 24, 16))
	t.set_stylebox("hover", "PrimaryButton", box(ACCENT.lightened(0.08), 20, 24, 16))
	t.set_stylebox("pressed", "PrimaryButton", box(ACCENT.darkened(0.15), 20, 24, 16))
	t.set_stylebox("disabled", "PrimaryButton", box(ACCENT.lightened(0.5), 20, 24, 16))
	t.set_color("font_color", "PrimaryButton", Color.WHITE)
	t.set_color("font_hover_color", "PrimaryButton", Color.WHITE)
	t.set_color("font_pressed_color", "PrimaryButton", Color.WHITE)
	t.set_color("font_disabled_color", "PrimaryButton", Color(1, 1, 1, 0.7))

	return t
