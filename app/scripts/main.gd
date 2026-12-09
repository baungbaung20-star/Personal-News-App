extends Control
## စာမျက်နှာနှစ်ခု (ပင်မ / အသေးစိတ်) ကို ပြောင်းပေးပြီး data client နှင့် ချိတ်ပေးသည်။

const AppTheme := preload("res://scripts/app_theme.gd")
const NewsClient := preload("res://scripts/news_client.gd")
const HomeView := preload("res://scripts/home_view.gd")
const DetailView := preload("res://scripts/detail_view.gd")
const Notifier := preload("res://scripts/notifier.gd")
const NotifyDialog := preload("res://scripts/notify_dialog.gd")

var _client := NewsClient.new()
var _home: VBoxContainer = HomeView.new()
var _detail: VBoxContainer = DetailView.new()


func _ready() -> void:
	theme = AppTheme.build()

	var bg := ColorRect.new()
	bg.color = AppTheme.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# ဖုန်း၏ အပေါ်ဘား (notch / status bar) နှင့် မထိစေရန် အပေါ်က နေရာချန်ထားသည်။
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	_detail.visible = false
	margin.add_child(_home)
	margin.add_child(_detail)
	add_child(_client)

	_home.article_selected.connect(_show_detail)
	_home.refresh_requested.connect(_refresh)
	_home.notify_requested.connect(_open_notify_dialog)
	_home.market_requested.connect(_client.fetch_market)
	_detail.back_pressed.connect(_show_home)
	_detail.body_requested.connect(_client.fetch_body)
	_client.loaded.connect(_home.set_articles)
	_client.failed.connect(_home.show_error)
	_client.market_loaded.connect(_home.set_market)
	_client.market_failed.connect(_home.set_market_failed)
	_client.body_loaded.connect(_detail.show_body)
	_client.body_failed.connect(_detail.show_body_failed)

	Notifier.start()
	_refresh()


func _refresh() -> void:
	_home.set_loading()
	_client.refresh()


func _open_notify_dialog() -> void:
	var dialog := NotifyDialog.new()
	dialog.theme = theme
	dialog.close_requested.connect(dialog.queue_free)
	dialog.confirmed.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


func _show_detail(article: Dictionary) -> void:
	_detail.show_article(article)
	_home.visible = false
	_detail.visible = true


func _show_home() -> void:
	_detail.visible = false
	_home.visible = true


## Android ၏ Back ခလုတ် / ကွန်ပျူတာ၏ Esc: အသေးစိတ် -> ပင်မ -> "အားလုံး" -> ထွက်
func _go_back() -> void:
	if _detail.visible:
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
