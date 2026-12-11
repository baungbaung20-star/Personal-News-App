extends VBoxContainer
## သတင်းတစ်ပုဒ်၏ အသေးစိတ် စာမျက်နှာ
## အကျဉ်းချုပ်ကို ချက်ချင်းပြပြီး၊ စာအပြည့်အစုံ (has_body) ရှိလျှင် ဒေါင်းပြီး အစားထိုးပြသည်။

const Fmt := preload("res://scripts/fmt.gd")
const AppTheme := preload("res://scripts/app_theme.gd")
const Favorites := preload("res://scripts/favorites.gd")

signal back_pressed
signal body_requested(article_id: String)

var _scroll: ScrollContainer
var _chip_row: HBoxContainer
var _title: Label
var _title_en: Label
var _summary: Label
var _body_status: Label
var _body_box: VBoxContainer
var _open_button: Button
var _url := ""
var _article_id := ""
var _article: Dictionary = {}
var _fav_button := Button.new()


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
	_body_status.visible = false
	if article.get("has_body", false) == true and not _article_id.is_empty():
		_body_status.text = "စာအပြည့်အစုံ ရယူနေသည်…"
		_body_status.visible = true
		body_requested.emit(_article_id)


## စာအပြည့်အစုံ ရောက်လာလျှင် အကျဉ်းချုပ်အစား စာပိုဒ်များကို ပြသည်။
func show_body(article_id: String, paragraphs: Array) -> void:
	if article_id != _article_id:
		return  # သတင်းတစ်ပုဒ်ပြောင်းသွားပြီ၊ ဟောင်းသောအဖြေကို လျစ်လျူရှု
	_clear_body()
	for text in paragraphs:
		var label := Label.new()
		label.text = str(text)
		label.add_theme_font_size_override("font_size", 22)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body_box.add_child(label)
	_summary.visible = false
	_body_status.visible = false


func show_body_failed(article_id: String) -> void:
	if article_id != _article_id:
		return
	_body_status.text = "စာအပြည့်အစုံ မရယူနိုင်ပါ၊ အကျဉ်းချုပ်ကိုသာ ပြထားသည်။"
	_body_status.visible = true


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
