extends VBoxContainer
## ပင်မစာမျက်နှာ: ခေါင်းစဉ် + Menu (category tab) + သတင်းစာရင်း သို့မဟုတ် ဈေးကွက်

const Fmt := preload("res://scripts/fmt.gd")
const Categories := preload("res://scripts/categories.gd")
const CategoryBar := preload("res://scripts/category_bar.gd")
const ListView := preload("res://scripts/list_view.gd")
const MarketView := preload("res://scripts/market_view.gd")
const Pager := preload("res://scripts/pager.gd")
const IconButton := preload("res://scripts/icon_button.gd")
const Favorites := preload("res://scripts/favorites.gd")
const Logo := preload("res://scripts/logo.gd")

## စာမျက်နှာတစ်ခုတွင် ပြမည့် သတင်းအရေအတွက်
const PAGE_SIZE := 10

signal article_selected(article: Dictionary)
signal refresh_requested
signal market_requested
signal settings_requested

var _status := Label.new()
var _refresh_button := IconButton.new()
var _home_button := IconButton.new()
var _fav_button := IconButton.new()
var _mode := "latest"  ## latest | favs
var _bar: ScrollContainer = CategoryBar.new()
var _list: ScrollContainer = ListView.new()
var _market: ScrollContainer = MarketView.new()
var _pager: HBoxContainer = Pager.new()
var _page := 0
var _articles: Array = []
var _updated := ""
var _origin := ""
var _error_note := ""
var _market_loaded_once := false


func _ready() -> void:
	add_theme_constant_override("separation", 10)

	var header := HBoxContainer.new()
	add_child(header)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	var logo := Logo.new()
	logo.pixel = 8.0
	titles.add_child(logo)
	var subtitle := Label.new()
	subtitle.text = "AI ဘာသာပြန်သတင်း"
	subtitle.theme_type_variation = &"MutedLabel"
	titles.add_child(subtitle)
	# Home / ကြယ် (mode) နှင့် Refresh / Gear (လုပ်ဆောင်ချက်) ကို တစ်တန်းထဲ
	var icons := HBoxContainer.new()
	icons.add_theme_constant_override("separation", 8)
	icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(icons)
	_home_button.setup(IconButton.Kind.HOME, _on_home_pressed)
	_fav_button.setup(IconButton.Kind.STAR, _on_mode_pressed.bind("favs"))
	_refresh_button.setup(IconButton.Kind.REFRESH, _on_refresh_pressed)
	var settings_button := IconButton.new()
	settings_button.setup(IconButton.Kind.GEAR, settings_requested.emit)
	for b: Control in [_home_button, _fav_button, _refresh_button, settings_button]:
		icons.add_child(b)
	_home_button.active = true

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
	_list.favorite_changed.connect(_on_favorite_changed)
	_pager.page_selected.connect(_go_page)


func set_loading() -> void:
	_status.text = "ရယူနေသည်…"
	_refresh_button.disabled = true


func show_error(message: String) -> void:
	_status.text = message
	_refresh_button.disabled = false


## ဒေါင်းလုဒ် မအောင်မြင်ပါက အကြောင်းရင်း အတိုချုပ်ကို status တွင် ပြရန်
func set_error_note(note: String) -> void:
	_error_note = note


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


## Back ခလုတ်: Favourites -> UpToDate -> category "အားလုံး" -> false (= app ထွက်နိုင်)
func handle_back() -> bool:
	if _mode != "latest":
		_on_mode_pressed("latest")
		return true
	if _bar.current != Categories.ALL:
		_bar.select(Categories.ALL)
		return true
	return false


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
	else:
		_show_news()


## Home ခလုတ်: ဘယ်နေရာရောက်နေသည်ဖြစ်စေ (Favourites၊ ဈေးကွက်၊ တခြား category) "အားလုံး" ၏ UpToDate သို့ ပြန်ပြီး
## ထိပ်ဆုံးသတင်းသို့ scroll တင်ပေးသည်။ ထိပ်ဆုံးမဟုတ်သေးလျှင် ချောချောမွေ့မွေ့ ပြန်တက်သည်။
func _on_home_pressed() -> void:
	var already_home: bool = _mode == "latest" and _bar.current == Categories.ALL and _page == 0
	_mode = "latest"
	_home_button.active = true
	_fav_button.active = false
	_bar.scroll_horizontal = 0  # category တန်းကို "အားလုံး" ရှိရာ ဘယ်ဘက်စွန်းသို့
	if already_home:
		create_tween().tween_property(_list, "scroll_vertical", 0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return
	_page = 0
	if _bar.current != Categories.ALL:
		_bar.select(Categories.ALL)  # category ပြောင်းသဖြင့် _show_news() ကိုယ်တိုင် ခေါ်သွားမည်
	else:
		_show_news()
	_list.scroll_vertical = 0


## ကြယ် ခလုတ်: ဈေးကွက်ထဲရောက်နေလျှင် "အားလုံး" သို့ ပြန်ထွက်ပြီး mode ပြောင်း
func _on_mode_pressed(mode: String) -> void:
	_mode = mode
	_home_button.active = mode == "latest"
	_fav_button.active = mode == "favs"
	_page = 0
	if _is_market():
		_bar.select(Categories.ALL)  # category ပြောင်းသဖြင့် _show_news() ကိုယ်တိုင် ခေါ်သွားမည်
	else:
		_show_news()


## Favourites မှာ ★ ဖြုတ်လိုက်လျှင် စာရင်းမှ ချက်ချင်းပျောက်စေရန် ပြန်ဆွဲ (ကျန်သည့် mode တွင် ကတ်ကိုယ်တိုင်က ★ ပြောင်းပြီး)
func _on_favorite_changed(_article: Dictionary, _is_fav: bool) -> void:
	if _mode == "favs":
		var keep := _list.scroll_vertical
		_show_news()
		_list.scroll_vertical = keep


func _go_page(page: int) -> void:
	_page = page
	_show_news()


## mode (UpToDate/Upcoming/Favourites) + category ဖြင့် စစ်ထုတ်ပြီး စာမျက်နှာခွဲ ပြသည်။
## mode (UpToDate/Favourites) + category ဖြင့် စစ်ထုတ်ပြီး စာမျက်နှာခွဲ ပြသည်။
## ရက်စွဲအနာဂတ် (မရောက်သေးသော) သတင်းကို မပြ။
func _show_news() -> void:
	var mode := _mode
	var category: String = _bar.current
	var source: Array = Favorites.all() if mode == "favs" else _articles
	var items := source.filter(
		func(a: Dictionary) -> bool:
			if category != Categories.ALL and a.get("category", "world") != category:
				return false
			return mode == "favs" or not Fmt.is_future(str(a.get("published", "")))
	)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("published", "")) > str(b.get("published", "")))
	var pages := maxi(ceili(items.size() / float(PAGE_SIZE)), 1)
	_page = clampi(_page, 0, pages - 1)
	var empty := {
		"latest": "ဤအမျိုးအစားတွင် သတင်း မရှိသေးပါ",
		"favs": "နှစ်သက်ရာ သတင်း မရှိသေးပါ။ သတင်းကတ်ပေါ်က ☆ ကို နှိပ်ပြီး သိမ်းပါ။",
	}
	_list.show_articles(items.slice(_page * PAGE_SIZE, (_page + 1) * PAGE_SIZE), empty[mode])
	_pager.setup(_page, pages)
	_status.text = _status_text(mode, items.size())


func _status_text(mode: String, count: int) -> String:
	if mode == "favs":
		return "သိမ်းထားသော သတင်း %s ပုဒ်" % Fmt.digits(count)
	match _origin:
		"remote":
			return "နောက်ဆုံးအပ်ဒိတ် %s" % Fmt.relative_time(_updated)
		"cache":
			return "အင်တာနက် မရပါ၊ ဖုန်းထဲ သိမ်းထားသည့် သတင်းများကို ပြနေသည်"
		"":
			return "ရယူနေသည်…"
		_:
			var s := "အင်တာနက်မှ မရပါ၊ စမ်းသပ်ဒေတာကို ပြနေသည် — 'ပြန်ယူ' ကိုနှိပ်ကြည့်ပါ"
			return s + ("\n" + _error_note if not _error_note.is_empty() else "")
