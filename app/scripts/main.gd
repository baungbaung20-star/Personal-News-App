extends Control
## စာမျက်နှာနှစ်ခု (ပင်မ / အသေးစိတ်) ကို ပြောင်းပေးပြီး data client နှင့် ချိတ်ပေးသည်။

const AppTheme := preload("res://scripts/app_theme.gd")
const NewsClient := preload("res://scripts/news_client.gd")
const HomeView := preload("res://scripts/home_view.gd")
const DetailView := preload("res://scripts/detail_view.gd")
const BodyTranslator := preload("res://scripts/body_translator.gd")
const Notifier := preload("res://scripts/notifier.gd")
const SettingsDialog := preload("res://scripts/settings_dialog.gd")
const Settings := preload("res://scripts/settings.gd")
const TemplateDialog := preload("res://scripts/template_dialog.gd")

var _client := NewsClient.new()
var _home: VBoxContainer = HomeView.new()
var _detail: VBoxContainer = DetailView.new()
var _translator: Node = BodyTranslator.new()
var _dialog: Control


func _ready() -> void:
	theme = AppTheme.build()
	get_window().content_scale_factor = Settings.SCALES[Settings.get_scale_index()]

	var bg := ColorRect.new()
	bg.color = AppTheme.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# ဖုန်း၏ အပေါ်ဘား (notch / status bar) နှင့် မထိစေရန် အပေါ်က နေရာချန်ထားသည်။
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	_detail.visible = false
	margin.add_child(_home)
	margin.add_child(_detail)
	add_child(_client)
	add_child(_translator)

	_home.article_selected.connect(_show_detail)
	_home.refresh_requested.connect(_refresh)
	_home.settings_requested.connect(_open_settings)
	_home.market_requested.connect(_client.fetch_market)
	_detail.back_pressed.connect(_show_home)
	_detail.body_requested.connect(_on_body_requested)
	_detail.template_requested.connect(_open_template)
	_client.loaded.connect(
		func(articles: Array, updated: String, origin: String) -> void:
			_home.set_error_note(_client.last_error if origin != "remote" else "")
			_home.set_articles(articles, updated, origin)
	)
	_client.failed.connect(_home.show_error)
	_client.market_loaded.connect(_home.set_market)
	_client.market_failed.connect(_home.set_market_failed)
	_client.body_loaded.connect(_detail.show_body)
	_client.body_failed.connect(_on_remote_body_failed)
	_translator.done.connect(_detail.show_body)
	_translator.failed.connect(_detail.show_body_failed)

	Notifier.start()
	_refresh()


## စာအပြည့်အစုံ: ဖုန်းထဲ cache -> GitHub ရှိပြီးသား -> မရှိလျှင် ဖုန်းကနေ တိုက်ရိုက် ဘာသာပြန်
func _on_body_requested(article: Dictionary) -> void:
	var id := str(article.get("id", ""))
	if _client.has_cached_body(id) or article.get("has_body", false) == true:
		_client.fetch_body(id)
	else:
		_translator.translate(id, str(article.get("url", "")))


func _on_remote_body_failed(article_id: String) -> void:
	var article: Dictionary = _detail.current_article()
	if str(article.get("id", "")) == article_id and BodyTranslator.has_key():
		_translator.translate(article_id, str(article.get("url", "")))
	else:
		_detail.show_body_failed(article_id, "other")


func _refresh() -> void:
	_home.set_loading()
	_client.refresh()


func _open_settings() -> void:
	if is_instance_valid(_dialog):
		return
	_dialog = SettingsDialog.new()
	add_child(_dialog)


func _open_template(article: Dictionary) -> void:
	if is_instance_valid(_dialog):
		return
	var dlg := TemplateDialog.new()
	dlg.article = article
	_dialog = dlg
	add_child(dlg)


func _show_detail(article: Dictionary) -> void:
	_detail.show_article(article)
	_home.visible = false
	_detail.visible = true


func _show_home() -> void:
	_detail.visible = false
	_home.visible = true


## Android ၏ Back ခလုတ် / ကွန်ပျူတာ၏ Esc: အသေးစိတ် -> ပင်မ -> "အားလုံး" -> ထွက်
func _go_back() -> void:
	if is_instance_valid(_dialog):
		_dialog.close()
	elif _detail.visible:
		_show_home()
	elif not _home.handle_back():
		get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		_go_back()
		get_viewport().set_input_as_handled()
