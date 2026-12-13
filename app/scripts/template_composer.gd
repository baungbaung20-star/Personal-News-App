extends RefCounted
## သတင်းတစ်ပုဒ်ကို Social Media တင်ရန် ပုံပြုလုပ်သည်: AI ထုတ်ပုံ (နောက်ခံ) + category အရောင် + မြန်မာစာတန်းထိုး။
## စာကို app ကိုယ်တိုင် ရေးထိုးသဖြင့် (AI က မြန်မာစာ မရေးတတ်) မြန်မာစာ မှန်ကန်သည်။

const AppTheme := preload("res://scripts/app_theme.gd")
const Categories := preload("res://scripts/categories.gd")
const Logo := preload("res://scripts/logo.gd")

const SIZE_WIDE := Vector2i(1600, 900)  ## 16:9 (Facebook)
const SIZE_SQUARE := Vector2i(1080, 1080)  ## 1:1 (Instagram / Facebook)

const PALETTE := {
	"world": "deep blue and indigo",
	"tech": "electric blue and violet neon",
	"science": "emerald green and cyan",
	"sport": "energetic orange and red",
	"business": "teal and gold",
	"entertainment": "rose pink and magenta stage lights",
	"music": "fuchsia and purple neon",
	"arts": "lime green and warm amber",
}


## AI ပုံထုတ်ရန် English prompt (ပုံထဲတွင် စာမပါစေရန် တားထား)
static func make_prompt(article: Dictionary) -> String:
	var category := str(article.get("category", "world"))
	var title := str(article.get("title_en", "")).strip_edges()
	var summary := str(article.get("summary_en", "")).strip_edges().left(160)
	if title.is_empty():
		title = "breaking news"
	return (
		"Vibrant cinematic digital illustration for a news story: %s. %s "
		+ "Glowing %s color scheme, dramatic lighting, dynamic composition, rich detail, "
		+ "stylized illustration, no text, no letters, no words, no logos, no watermark."
	) % [title, summary, PALETTE.get(category, PALETTE["world"])]


## bg = AI ပုံ (null ဖြစ်လျှင် category အရောင် gradient နောက်ခံ)။ ပြီးလျှင် Image ပြန်ပေးသည်။ `await` ဖြင့်ခေါ်ပါ။
static func render(host: Node, article: Dictionary, bg: Texture2D, size: Vector2i) -> Image:
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	host.add_child(vp)
	vp.add_child(build(article, bg, size))
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


static func build(article: Dictionary, bg: Texture2D, size: Vector2i) -> Control:
	var w := float(size.x)
	var h := float(size.y)
	var category := str(article.get("category", "world"))
	var color := Categories.color(category)
	var font := AppTheme.make_font()

	var root := Control.new()
	root.size = Vector2(size)
	root.clip_contents = true

	# --- နောက်ခံ: AI ပုံ (အပြည့်ဖုံး) သို့မဟုတ် အရောင် gradient
	if bg != null:
		var tr := TextureRect.new()
		tr.texture = bg
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.size = Vector2(size)
		root.add_child(tr)
	else:
		root.add_child(_gradient_rect(size, color.darkened(0.55), color.lightened(0.1), true))

	# --- အောက်ဘက် စာဖတ်ရလွယ်အောင် category အရောင်နှင့် ရောထားသော မှောင်အိုး
	var shade := _gradient_rect(Vector2i(size.x, int(h * 0.62)), Color(color.darkened(0.7), 0.0), Color(color.darkened(0.75), 0.94), true)
	shade.position = Vector2(0, h * 0.38)
	root.add_child(shade)

	# --- ဘယ်အပေါ်: N4M2 logo + NEWS 4 MYANMAR
	var logo := Logo.new()
	logo.pixel = w / 100.0
	logo.position = Vector2(w * 0.03, h * 0.04)
	logo.size = Vector2(Logo.WORD.length() * (Logo.COLS + Logo.GAP) - Logo.GAP, Logo.ROWS) * logo.pixel  # _ready မခေါ်ရသေးသဖြင့် ကိုယ်တိုင်တွက်
	root.add_child(logo)
	var brand := _label("NEWS 4 MYANMAR", font, int(w * 0.024), Color.WHITE, 4)
	brand.position = Vector2(w * 0.03, h * 0.04 + logo.size.y + w * 0.004)
	root.add_child(brand)

	# --- ညာအပေါ်: category chip
	var chip_font := int(w * 0.028)
	var chip_label := _label(Categories.label(category), font, chip_font, Color.WHITE, 2)
	var chip_text := _text_size(font, chip_label.text, chip_font)
	var chip := Panel.new()
	var chip_size := chip_text + Vector2(w * 0.04, w * 0.016)
	chip.size = chip_size
	chip.position = Vector2(w - w * 0.03 - chip_size.x, h * 0.045)
	chip.add_theme_stylebox_override("panel", _round_box(Color(color.darkened(0.15), 0.92), int(chip_size.y / 2.0), Color(1, 1, 1, 0.55), 3))
	chip_label.size = chip_text
	chip_label.position = (chip_size - chip_text) / 2.0
	chip.add_child(chip_label)
	root.add_child(chip)

	# --- အောက်ခြေ strip: SOURCE (ဘယ်) / tagline (ညာ)
	var strip_h := h * 0.075
	var strip_y := h - strip_h - h * 0.02
	var src := _label("SOURCE: " + str(article.get("source", "")).to_upper(), font, int(w * 0.021), Color("fde047"), 3)
	src.position = Vector2(w * 0.04, strip_y + (strip_h - _text_size(font, src.text, int(w * 0.021)).y) / 2.0)
	root.add_child(src)
	var tag := _label("The World in Burmese.", font, int(w * 0.024), Color.WHITE, 3)
	var tag_size := _text_size(font, tag.text, int(w * 0.024))
	tag.position = Vector2(w - w * 0.04 - tag_size.x, strip_y + (strip_h - tag_size.y) / 2.0)
	root.add_child(tag)

	# --- ခေါင်းစဉ် panel: စာလုံးအရွယ်ကို ဆန့်ရာနှင့်လိုက် ချိန်သည်
	var panel_w := w * 0.92
	var text_w := panel_w - w * 0.08
	var max_text_h := h * (0.27 if size.x > size.y else 0.30)
	var title := str(article.get("title_my", ""))
	var fsize := int(w * 0.05)
	var min_size := int(w * 0.026)
	while fsize > min_size:
		if font.get_multiline_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, text_w, fsize).y * 1.25 <= max_text_h:
			break
		fsize -= 2
	var headline := _label(title, font, fsize, Color.WHITE, 3)
	headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	headline.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	headline.add_theme_constant_override("line_spacing", int(fsize * 0.22))
	var text_h := minf(font.get_multiline_string_size(title, HORIZONTAL_ALIGNMENT_CENTER, text_w, fsize).y * 1.3 + fsize * 0.4, max_text_h * 1.1)
	var panel_h := text_h + h * 0.06
	var panel := Panel.new()
	panel.size = Vector2(panel_w, panel_h)
	panel.position = Vector2((w - panel_w) / 2.0, strip_y - panel_h - h * 0.012)
	panel.add_theme_stylebox_override("panel", _round_box(Color(color.darkened(0.45), 0.9), int(w * 0.025), Color(color.lightened(0.45), 0.9), 4))
	root.add_child(panel)
	headline.size = Vector2(text_w, text_h)
	headline.position = Vector2((panel_w - text_w) / 2.0, (panel_h - text_h) / 2.0)
	panel.add_child(headline)
	return root


## Label မထည့်ရသေးမီ စာသား အကျယ်/အမြင့် တိုင်းရန် (get_minimum_size သည် tree ပြင်ပတွင် မမှန်)
static func _text_size(font: Font, text: String, font_size: int) -> Vector2:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)


static func _label(text: String, font: Font, font_size: int, color: Color, outline: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", outline)
	return l


static func _round_box(fill: Color, radius: int, border: Color, border_w: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(border_w)
	return sb


## ဒေါင်လိုက် (အပေါ်→အောက်) အရောင်ကူး gradient
static func _gradient_rect(size: Vector2i, top: Color, bottom: Color, vertical: bool) -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray([top, bottom])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 4
	gt.height = 256
	gt.fill = GradientTexture2D.FILL_LINEAR
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1) if vertical else Vector2(1, 0)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.size = Vector2(size)
	return tr
