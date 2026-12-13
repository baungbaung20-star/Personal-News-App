extends VBoxContainer
## သတင်းတစ်ပုဒ်၏ အသေးစိတ် စာမျက်နှာ
## အကျဉ်းချုပ်ကို ချက်ချင်းပြပြီး၊ စာအပြည့်အစုံ (has_body) ရှိလျှင် ဒေါင်းပြီး အစားထိုးပြသည်။

const Fmt := preload("res://scripts/fmt.gd")
const AppTheme := preload("res://scripts/app_theme.gd")
const Hashtags := preload("res://scripts/hashtags.gd")
const Favorites := preload("res://scripts/favorites.gd")

signal back_pressed
signal body_requested(article: Dictionary)
signal template_requested(article: Dictionary)

var _scroll: ScrollContainer
var _chip_row: HBoxContainer
var _title: Label
var _title_en: Label
var _summary: Label
var _body_status: Label
var _body_box: VBoxContainer
var _open_button: Button
var _retry_button: Button
var _url := ""
var _article_id := ""
var _article: Dictionary = {}
var _fav_button := Button.new()
var _copy_button := Button.new()
var _image_button := Button.new()
var _paragraphs: Array = []  ## ဘာသာပြန်ပြီးသော စာအပြည့်အစုံ (ရှိလျှင်)


func _ready() -> void:
	add_theme_constant_override("separation", 16)

	var top := HBoxContainer.new()
	add_child(top)
	var back := Button.new()
	back.text = "‹ နောက်သို့"
	back.pressed.connect(func() -> void: back_pressed.emit())
	top.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_image_button.text = "ပုံပြုလုပ်"
	_image_button.pressed.connect(func() -> void: template_requested.emit(_article))
	top.add_child(_image_button)
	_copy_button.text = "ကူးယူ"
	_copy_button.pressed.connect(_on_copy_pressed)
	top.add_child(_copy_button)
	_fav_button.pressed.connect(_on_fav_pressed)
	top.add_child(_fav_button)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	_scroll.add_child(body)

	_chip_row = HBoxContainer.new()
	_chip_row.add_theme_constant_override("separation", 10)
	body.add_child(_chip_row)

	_title = Label.new()
	_title.theme_type_variation = &"HeaderLabel"
	_title.add_theme_font_size_override("font_size", 30)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_title)

	_title_en = Label.new()
	_title_en.theme_type_variation = &"MutedLabel"
	_title_en.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_title_en)

	_summary = Label.new()
	_summary.add_theme_font_size_override("font_size", 22)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_summary)

	_body_status = Label.new()
	_body_status.theme_type_variation = &"MutedLabel"
	_body_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_status.visible = false
	body.add_child(_body_status)

	_retry_button = Button.new()
	_retry_button.text = "ထပ်ကြိုးစားမည်"
	_retry_button.visible = false
	_retry_button.pressed.connect(func() -> void:
		_retry_button.visible = false
		_request_body()
	)
	body.add_child(_retry_button)

	# စာအပြည့်အစုံ၏ စာပိုဒ်များ ဒီထဲ ရောက်လာမည်။
	_body_box = VBoxContainer.new()
	_body_box.add_theme_constant_override("separation", 18)
	body.add_child(_body_box)

	var note_box := PanelContainer.new()
	note_box.theme_type_variation = &"NoteBox"
	body.add_child(note_box)

	var note := Label.new()
	note.theme_type_variation = &"MutedLabel"
	note.text = "ဤစာကို AI ဖြင့် ဘာသာပြန်ထားခြင်း ဖြစ်ပါသည်။ အမှားအယွင်း ပါနိုင်သဖြင့် အရေးကြီးသောအချက်များကို မူရင်းသတင်းဌာနတွင် စစ်ဆေးပါ။"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_box.add_child(note)

	# ခလုတ်ကို scroll အပြင်မှာ ထားပြီး အောက်ခြေမှာ အမြဲမြင်ရစေသည်။
	_open_button = Button.new()
	_open_button.theme_type_variation = &"PrimaryButton"
	_open_button.text = "မူရင်းသတင်းဖတ်ရန်"
	_open_button.pressed.connect(_on_open_pressed)
	add_child(_open_button)


func show_article(article: Dictionary) -> void:
	_article = article
	_url = str(article.get("url", ""))
	_article_id = str(article.get("id", ""))
	_update_fav_button()

	for child in _chip_row.get_children():
		child.queue_free()
	_chip_row.add_child(AppTheme.make_chip(str(article.get("category", "world"))))
	var meta := Label.new()
	meta.theme_type_variation = &"MutedLabel"
	meta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta.text = "%s · %s" % [
		str(article.get("source", "")), Fmt.meta_time(str(article.get("published", "")))
	]
	_chip_row.add_child(meta)

	_title.text = str(article.get("title_my", ""))
	_title_en.text = str(article.get("title_en", ""))
	_title_en.visible = not _title_en.text.is_empty()
	_summary.text = str(article.get("summary_my", ""))
	_summary.visible = not _summary.text.is_empty()
	_open_button.disabled = _url.is_empty()
	_scroll.scroll_vertical = 0

	_clear_body()
	_paragraphs = []
	_body_status.visible = false
	_retry_button.visible = false
	if not _article_id.is_empty():
		_request_body()


func current_article() -> Dictionary:
	return _article


func _request_body() -> void:
	_body_status.text = "စာအပြည့်အစုံ ရယူနေသည်… (မရှိသေးလျှင် ဘာသာပြန်ရသဖြင့် စက္ကန့် ၂၀ ခန့် ကြာနိုင်သည်)"
	_body_status.visible = true
	body_requested.emit(_article)


## စာအပြည့်အစုံ ရောက်လာလျှင် အကျဉ်းချုပ်အစား စာပိုဒ်များကို ပြသည်။
func show_body(article_id: String, paragraphs: Array) -> void:
	if article_id != _article_id:
		return  # သတင်းတစ်ပုဒ်ပြောင်းသွားပြီ၊ ဟောင်းသောအဖြေကို လျစ်လျူရှု
	_clear_body()
	_paragraphs = paragraphs.duplicate()
	for text in paragraphs:
		var label := Label.new()
		label.text = str(text)
		label.add_theme_font_size_override("font_size", 22)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(label)
	_summary.visible = false
	_body_status.visible = false


## reason: nokey | badkey | region | net | quota | page | paywall | badresult | other
func show_body_failed(article_id: String, reason: String = "other") -> void:
	if article_id != _article_id:
		return
	var msgs := {
		"nokey": "စာအပြည့်အစုံ ဘာသာပြန်ရန် ဆက်တင်တွင် Gemini key ထည့်ပါ။ (အကျဉ်းချုပ်ကိုသာ ပြထားသည်)",
		"badkey": "Gemini key မမှန်ပါ။ ဆက်တင်တွင် ပြန်ထည့်ပါ။",
		"region": "Gemini ကို ဤနေရာမှ တိုက်ရိုက် မသုံးနိုင်ပါ။ VPN ဖွင့်ပြီး ထပ်ကြိုးစားပါ။",
		"net": "Gemini သို့ ချိတ်ဆက်မရပါ။ မြန်မာမှ တိုက်ရိုက်မရလျှင် VPN ဖွင့်ပြီး ထပ်ကြိုးစားပါ။",
		"quota": "Gemini အသုံးပြုခွင့် (quota) ပြည့်နေသည်။ ခဏနောက်မှ ထပ်ကြိုးစားပါ။",
		"page": "သတင်းဌာန၏ စာမျက်နှာကို မရယူနိုင်ပါ။ အင်တာနက်စစ်ပြီး ထပ်ကြိုးစားပါ။",
		"paywall": "ဤသတင်း၏ စာကို ထုတ်မရပါ (paywall သို့ ဗီဒီယိုသတင်း ဖြစ်နိုင်)။ မူရင်းသတင်းတွင် ဖတ်ပါ။",
		"badresult": "ဘာသာပြန်ရလဒ် မကောင်းပါ။ ထပ်ကြိုးစားပါ။",
	}
	_body_status.text = msgs.get(reason, "စာအပြည့်အစုံ မရယူနိုင်ပါ၊ အကျဉ်းချုပ်ကိုသာ ပြထားသည်။")
	_body_status.visible = true
	_retry_button.visible = reason in ["region", "net", "quota", "page", "badresult", "other"]


## သတင်းစာကို clipboard ထဲ ကူးသည်: ခေါင်းစဉ် + စာအပြည့်အစုံ (မရှိသေးလျှင် အကျဉ်းချုပ်) + မူရင်းလင့်ခ် + hashtag
func _on_copy_pressed() -> void:
	var parts: Array[String] = [str(_article.get("title_my", ""))]
	if not _paragraphs.is_empty():
		for p: Variant in _paragraphs:
			parts.append(str(p))
	elif not str(_article.get("summary_my", "")).is_empty():
		parts.append(str(_article.get("summary_my", "")))
	if not _url.is_empty():
		parts.append("မူရင်း: " + _url)
	var tags := Hashtags.for_article(_article)
	if not tags.is_empty():
		parts.append(tags)
	DisplayServer.clipboard_set("\n\n".join(parts))
	_copy_button.text = "✓ ကူးပြီး"
	get_tree().create_timer(1.6).timeout.connect(func() -> void: _copy_button.text = "ကူးယူ")


func _on_fav_pressed() -> void:
	Favorites.toggle(_article)
	_update_fav_button()


func _update_fav_button() -> void:
	_fav_button.text = "★ သိမ်းထားသည်" if Favorites.is_fav(_article_id) else "☆ သိမ်းမည်"


func _clear_body() -> void:
	for child in _body_box.get_children():
		child.queue_free()


func _on_open_pressed() -> void:
	# http(s) လင့်ခ်များကိုသာ ဖွင့်သည်။
	if _url.begins_with("https://") or _url.begins_with("http://"):
		OS.shell_open(_url)
