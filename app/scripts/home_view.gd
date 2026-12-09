extends VBoxContainer
## ပင်မစာမျက်နှာ: ခေါင်းစဉ် + Menu (category tab) + သတင်းစာရင်း သို့မဟုတ် ဈေးကွက်

const Fmt := preload("res://scripts/fmt.gd")
const Categories := preload("res://scripts/categories.gd")
const CategoryBar := preload("res://scripts/category_bar.gd")
const ListView := preload("res://scripts/list_view.gd")
const MarketView := preload("res://scripts/market_view.gd")
const Pager := preload("res://scripts/pager.gd")

## စာမျက်နှာတစ်ခုတွင် ပြမည့် သတင်းအရေအတွက်
const PAGE_SIZE := 10

signal article_selected(article: Dictionary)
signal refresh_requested
signal market_requested
signal notify_requested

var _status := Label.new()
var _refresh_button := Button.new()
var _bar: ScrollContainer = CategoryBar.new()
var _list: ScrollContainer = ListView.new()
var _market: ScrollContainer = MarketView.new()
var _pager: HBoxContainer = Pager.new()
var _page := 0
var _articles: Array = []
var _updated := ""
var _origin := ""
var _market_loaded_once := false


func _ready() -> void:
	add_theme_constant_override("separation", 10)

	var header := HBoxContainer.new()
	add_child(header)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	var title := Label.new()
	title.text = "ကမ္ဘာ့သတင်းများ"
	title.theme_type_variation = &"HeaderLabel"
	titles.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "(AI ဘာသာပြန်)"
	subtitle.theme_type_variation = &"MutedLabel"
	titles.add_child(subtitle)
	var bell := Button.new()
	bell.text = "အသိပေး"
	bell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bell.pressed.connect(notify_requested.emit)
	header.add_child(bell)
	_refresh_button.text = "ပြန်ယူ"
	_refresh_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_refresh_button.pressed.connect(_on_refresh_pressed)
	header.add_child(_refresh_button)

	add_child(_bar)
	_status.theme_type_variation = &"MutedLabel"
	add_child(_status)

	for view: ScrollContainer in [_list, _market]:
		view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(view)
	_market.visible = false
	add_child(_pager)

	_bar.selected.connect(_on_category_selected)
	_list.article_selected.connect(article_selected.emit)
	_pager.page_selected.connect(_go_page)


func set_loading() -> void:
	_status.text = "ရယူနေသည်…"
	_refresh_button.disabled = true


func show_error(message: String) -> void:
	_status.text = message
	_refresh_button.disabled = false


func set_articles(articles: Array, updated: String, origin: String) -> void:
	_articles = articles
	_page = 0
	_updated = updated
	_origin = origin
	_refresh_button.disabled = false
	if not _is_market():
		_show_news()


func set_market(data: Dictionary, origin: String) -> void:
	_refresh_button.disabled = false
	_market_loaded_once = true
	_market.show_market(data)
	_status.text = (
		"နောက်ဆုံးအပ်ဒိတ် %s" % Fmt.relative_time(str(data.get("updated", "")))
		if origin == "remote"
		else "အင်တာနက် မရပါ၊ ဖုန်းထဲ သိမ်းထားသည့် ဈေးများကို ပြနေသည်"
	)


func set_market_failed() -> void:
	_refresh_button.disabled = false
	_market.show_message("ဈေးကွက်ဒေတာ မရယူနိုင်ပါ။ နောက်မှ ပြန်ကြိုးစားပါ။")
	_status.text = ""


## Back ခလုတ်: "အားလုံး" မဟုတ်လျှင် "အားလုံး" သို့ပြန်၊ ပြီးလျှင် false (= app ထွက်နိုင်)
func handle_back() -> bool:
	if _bar.current == Categories.ALL:
		return false
	_bar.select(Categories.ALL)
	return true


func _is_market() -> bool:
	return _bar.current == Categories.MARKETS


func _on_refresh_pressed() -> void:
	if _is_market():
		set_loading()
		market_requested.emit()
	else:
		refresh_requested.emit()


func _on_category_selected(category: String) -> void:
	var market := category == Categories.MARKETS
	_market.visible = market
	_list.visible = not market
	_pager.visible = not market
	_page = 0
	if market:
		if _market_loaded_once:
			return
		set_loading()
		market_requested.emit()
	elif not _origin.is_empty():
		_show_news()


func _go_page(page: int) -> void:
	_page = page
	_show_news()


func _show_news() -> void:
	var category: String = _bar.current
	var items := _articles.filter(
		func(a: Dictionary) -> bool: return category == Categories.ALL or a.get("category", "world") == category
	)
	var pages := maxi(ceili(items.size() / float(PAGE_SIZE)), 1)
	_page = clampi(_page, 0, pages - 1)
	_list.show_articles(items.slice(_page * PAGE_SIZE, (_page + 1) * PAGE_SIZE))
	_pager.setup(_page, pages)
	match _origin:
		"remote":
			_status.text = "နောက်ဆုံးအပ်ဒိတ် %s" % Fmt.relative_time(_updated)
		"cache":
			_status.text = "အင်တာနက် မရပါ၊ ဖုန်းထဲ သိမ်းထားသည့် သတင်းများကို ပြနေသည်"
		_:
			_status.text = "စမ်းသပ်ဒေတာ (mock) ကို ပြနေသည်"
