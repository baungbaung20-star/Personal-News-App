extends Control
## "ပုံပြုလုပ်မည်" ပြတင်းပေါက်: AI နောက်ခံပုံ ထုတ် -> category အရောင် + မြန်မာစာတန်းထိုး -> gallery သိမ်း / မျှဝေ

const AppTheme := preload("res://scripts/app_theme.gd")
const Notifier := preload("res://scripts/notifier.gd")
const Settings := preload("res://scripts/settings.gd")
const Tap := preload("res://scripts/tap.gd")
const Composer := preload("res://scripts/template_composer.gd")
const Providers := preload("res://scripts/image_providers.gd")

signal closed

const BG_PATH := "user://template_bg.jpg"

var article: Dictionary = {}
var _plugin: Object = Notifier.get_plugin()
var _bg: Texture2D  ## AI ထုတ်ပုံ (မထုတ်ရသေးလျှင် null)
var _image: Image  ## နောက်ဆုံး ပေါင်းစပ်ပြီးပုံ
var _size := Composer.SIZE_WIDE
var _busy := false
var _preview := TextureRect.new()
var _status := Label.new()
var _wide_btn := Button.new()
var _square_btn := Button.new()
var _again_btn := Button.new()
var _save_btn := Button.new()
var _share_btn := Button.new()
var _saved_uri := ""
var _used_note := ""
var _saved_for_image: Image


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.07, 0.16, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	var sb := AppTheme.box(AppTheme.CARD, 32, 28, 26)
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 28
	card.add_theme_stylebox_override("panel", sb)
	var view := get_viewport_rect().size
	card.custom_minimum_size.x = minf(view.x - 48.0, 700.0)
	center.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	card.add_child(col)

	var title := Label.new()
	title.text = "Social Media ပုံပြုလုပ်ခြင်း"
	title.theme_type_variation = &"HeaderLabel"
	col.add_child(title)

	_preview.custom_minimum_size = Vector2(0, minf(view.y * 0.36, 400.0))
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(_preview)

	_status.theme_type_variation = &"MutedLabel"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_status)

	var ratio := HBoxContainer.new()
	ratio.add_theme_constant_override("separation", 10)
	_wide_btn.text = "16:9"
	_square_btn.text = "1:1"
	for b: Button in [_wide_btn, _square_btn]:
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ratio.add_child(b)
	_wide_btn.pressed.connect(_set_ratio.bind(Composer.SIZE_WIDE))
	_square_btn.pressed.connect(_set_ratio.bind(Composer.SIZE_SQUARE))
	_wide_btn.button_pressed = true
	col.add_child(ratio)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	_again_btn.text = "ပုံအသစ်ထုတ်"
	_again_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_again_btn.pressed.connect(generate)
	row1.add_child(_again_btn)
	_save_btn.text = "သိမ်းမည်"
	_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_btn.pressed.connect(_on_save)
	row1.add_child(_save_btn)
	col.add_child(row1)

	_share_btn.text = "မျှဝေမည် (Facebook စသည်)"
	_share_btn.theme_type_variation = &"PrimaryButton"
	_share_btn.pressed.connect(_on_share)
	col.add_child(_share_btn)

	var close_btn := Button.new()
	close_btn.text = "ပိတ်မည်"
	close_btn.pressed.connect(close)
	col.add_child(close_btn)

	_set_busy(false)
	if _can_generate():
		generate()
	else:
		_status.text = "ဆက်တင်တွင် Cloudflare Account ID နှင့် API Token (သို့မဟုတ် အရန် provider) ထည့်ပါ။ (အရောင်နောက်ခံဖြင့် စာတန်းထိုးထားသော ပုံကိုတော့ အောက်တွင် ကြည့်၊ သိမ်းနိုင်သည်)"
		await _compose()


func close() -> void:
	closed.emit()
	queue_free()


func _can_generate() -> bool:
	return Providers.any_available(_plugin)


func _set_busy(b: bool) -> void:
	_busy = b
	for btn: Button in [_wide_btn, _square_btn, _again_btn, _save_btn, _share_btn]:
		btn.disabled = b
	_again_btn.disabled = b or not _can_generate()


func _set_ratio(size: Vector2i) -> void:
	_size = size
	_wide_btn.button_pressed = size == Composer.SIZE_WIDE
	_square_btn.button_pressed = size == Composer.SIZE_SQUARE
	if not _busy:
		_compose()


## AI နောက်ခံပုံ အသစ်ထုတ်ပြီး စာတန်းထိုးသည်။ (ဖုန်းမှ Cloudflare ကို native နည်းဖြင့် ခေါ်၊ VPN မလို)
func generate() -> void:
	if _busy or not _can_generate():
		return
	_set_busy(true)
	_status.text = "AI ပုံ ထုတ်နေသည်… (စက္ကန့် ၁၀–၃၀ ကြာနိုင်သည်)"
	var plugin := _plugin
	var prompt := Composer.make_prompt(article)
	prompt += " Variation %d." % (randi() % 1000)
	var path := ProjectSettings.globalize_path(BG_PATH)
	var thread := Thread.new()
	thread.start(func() -> void:
		var r := Providers.generate(plugin, prompt, path)
		_generated.call_deferred(thread, r)
	)


func _generated(thread: Thread, r: Dictionary) -> void:
	thread.wait_to_finish()
	if not r["ok"]:
		_set_busy(false)
		_status.text = _error_text(str(r["err"])) + _tried_text(r["tried"])
		return
	var img := _load_any(ProjectSettings.globalize_path(BG_PATH))
	if img == null or img.is_empty():
		_set_busy(false)
		_status.text = "ထုတ်လာသော ပုံကို ဖတ်မရပါ။ ထပ်ကြိုးစားပါ။"
		return
	_bg = ImageTexture.create_from_image(img)
	_used_note = "" if r["used"] == "cloudflare" else " (%s ဖြင့် ထုတ်သည်)" % Providers.NAMES[r["used"]]
	await _compose()


## JPEG / PNG / WebP ဘယ်ဟာပဲ ဖြစ်ဖြစ် ဖတ်သည် (provider တစ်ခုချင်း format မတူနိုင်)။
func _load_any(path: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_jpg_from_buffer(bytes) == OK:
		return img
	if img.load_png_from_buffer(bytes) == OK:
		return img
	if img.load_webp_from_buffer(bytes) == OK:
		return img
	return null


func _tried_text(tried: Array) -> String:
	if tried.is_empty():
		return ""
	var parts: PackedStringArray = []
	for t: Array in tried:
		parts.append("%s: %s" % [Providers.NAMES[t[0]], Providers.short_error(str(t[1]))])
	return "\n" + " | ".join(parts)


func _error_text(err: String) -> String:
	if err.begins_with("net "):
		return "Cloudflare သို့ ချိတ်ဆက်မရပါ။ မြန်မာမှ တိုက်ရိုက်မရလျှင် VPN ဖွင့်ပြီး ထပ်ကြိုးစားပါ။"
	if err.begins_with("http 401") or err.begins_with("http 403") or err == "bad account":
		return "Account ID သို့မဟုတ် API Token မမှန်ပါ။ ဆက်တင်တွင် စစ်ပါ (Token တွင် Workers AI ခွင့်ပြုချက် လိုသည်)။"
	if err.begins_with("http 429"):
		return "တစ်နေ့စာ အခမဲ့ အသုံးပြုခွင့် ပြည့်နေပါသည်။ (Cloudflare က မနက် ၆:၃၀ တွင် ပြန်စသည်) ဆက်တင်တွင် အရန် provider ထည့်နိုင်သည်။"
	if err == "nokey":
		return "API Token မရှိပါ။ ဆက်တင်တွင် ထည့်ပါ။"
	return "ပုံမထုတ်နိုင်ပါ: " + err.left(160)


## နောက်ခံ (AI ပုံ သို့ အရောင်) ပေါ်မှာ စာတန်းထိုးပြီး preview ပြသည်။
func _compose() -> void:
	_set_busy(true)
	_status.text = "စာတန်းထိုးနေသည်…" if _bg != null else _status.text
	_image = await Composer.render(self, article, _bg, _size)
	_preview.texture = ImageTexture.create_from_image(_image)
	_set_busy(false)
	if _bg != null:
		_status.text = "အဆင်သင့်ပါပြီ။ သိမ်း သို့မဟုတ် မျှဝေပါ။ ကြိုက်မှ မရလျှင် \"ပုံအသစ်ထုတ်\" ကို နှိပ်ပါ။" + _used_note


## PNG ကို user:// မှာ ရေး၊ Android ဆိုလျှင် gallery ထဲ ထပ်သိမ်းသည်။ uri ပြန်ပေးသည် ("" = မအောင်)။
func _save_image() -> String:
	if _image == null:
		return ""
	if _saved_for_image == _image and not _saved_uri.is_empty():
		return _saved_uri  # တူသောပုံကို နှစ်ခါမသိမ်း
	var name := "N4M2_%s_%d.png" % [str(article.get("id", "x")).right(8), int(Time.get_unix_time_from_system())]
	var tmp := "user://" + name
	if _image.save_png(tmp) != OK:
		_status.text = "ပုံကို ဖိုင်အဖြစ် မရေးနိုင်ပါ။"
		return ""
	if _plugin == null:
		_status.text = "ဤစက်တွင် (APK မဟုတ်) သိမ်းပြီး: " + ProjectSettings.globalize_path(tmp)
		return ""
	var uri := str(_plugin.saveImageToGallery(ProjectSettings.globalize_path(tmp), name))
	DirAccess.remove_absolute(tmp)
	if uri.is_empty():
		_status.text = "Gallery ထဲ မသိမ်းနိုင်ပါ: " + str(_plugin.getLastHttpError())
		return ""
	_saved_uri = uri
	_saved_for_image = _image
	return uri


func _on_save() -> void:
	if _save_image() != "":
		_status.text = "Gallery ထဲ သိမ်းပြီးပါပြီ (Pictures/News4Myanmar)။"


func _on_share() -> void:
	var uri := _save_image()
	if uri.is_empty():
		return
	var caption := "%s\n\n%s" % [str(article.get("title_my", "")), str(article.get("url", ""))]
	if not _plugin.shareImage(uri, caption):
		_status.text = "မျှဝေ၍ မရပါ။ Gallery ထဲမှ ကိုယ်တိုင် တင်ပါ။"
