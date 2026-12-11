extends VBoxContainer
## ပင်မစာမျက်နှာ: ခေါင်းစဉ် + Menu (category tab) + သတင်းစာရင်း သို့မဟုတ် ဈေးကွက်

const Fmt := preload("res://scripts/fmt.gd")
const Categories := preload("res://scripts/categories.gd")
const CategoryBar := preload("res://scripts/category_bar.gd")
const ListView := preload("res://scripts/list_view.gd")
const MarketView := preload("res://scripts/market_view.gd")
const Pager := preload("res://scripts/pager.gd")
const ModeBar := preload("res://scripts/mode_bar.gd")
const Favorites := preload("res://scripts/favorites.gd")
const Logo := preload("res://scripts/logo.gd")

## စာမျက်နှာတစ်ခုတွင် ပြမည့် သတင်းအရေအတွက်
const PAGE_SIZE := 10

signal article_selected(article: Dictionary)
signal refresh_requested
signal market_requested
signal settings_requested

var _status := Label.new()
var _refresh_button := Button.new()
var _modes: HBoxContainer = ModeBar.new()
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
	var settings_button := Button.new()
	settings_button.text = "ဆက်တင်"
	settings_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	settings_button.pressed.connect(settings_requested.emit)
	header.add_child(settings_button)
	_refresh_button.text = "ပြန်ယူ"
	_refresh_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_refresh_button.pressed.connect(_on_refresh_pressed)
	header.add_child(_refresh_button)

	add_child(_modes)
	add_child(_bar)
	_status.theme_type_variation = &"MutedLabel"
	add_child(_status)

	for view: ScrollContainer in [_list, _market]:
		view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(view)
	_market.visible = false
	add_child(_pager)

	_modes.selected.connect(_on_mode_selected)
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


## Back ခလုတ်: Upcoming/Favourites -> UpToDate -> category "အားလုံး" -> false (= app ထွက်နိုင်)
func handle_back() -> bool:
	if _modes.current != "latest":
		_modes.select("latest")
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
	_modes.visible = not market  # ဈေးကွက်သည် သတင်းမဟုတ်၍ mode ခွဲမရှိ
	_page = 0
	if market:
		if _market_loaded_once:
			return
		set_loading()
		market_requested.emit()
	else:
		_show_news()


func _on_mode_selected(_mode: String) -> void:
	_page = 0
	_show_news()


## Favourites မှာ ★ ဖြုတ်လိုက်လျှင် စာရင်းမှ ချက်ချင်းပျောက်စေရန် ပြန်ဆွဲ (ကျန်သည့် mode တွင် ကတ်ကိုယ်တိုင်က ★ ပြောင်းပြီး)
func _on_favorite_changed(_article: Dictionary, _is_fav: bool) -> void:
	if _modes.current == "favs":
		var keep := _list.scroll_vertical
		_show_news()
		_list.scroll_vertical = keep


func _go_page(page: int) -> void:
	_page = page
	_show_news()


## mode (UpToDate/Upcoming/Favourites) + category ဖြင့် စစ်ထုတ်ပြီး စာမျက်နှာခွဲ ပြသည်။
func _show_news() -> void:
	var mode: String = _modes.current
	var category: String = _bar.current
	var source: Array = Favorites.all() if mode == "favs" else _articles
	var items := source.filter(
		func(a: Dictionary) -> bool:
			if category != Categories.ALL and a.get("category", "world") != category:
				return false
			var future := Fmt.is_future(str(a.get("published", "")))
			return future if mode == "upcoming" else (mode == "favs" or not future)
	)
	# UpToDate/Favourites = အသစ်ဆုံးအရင်၊ Upcoming = အနီးဆုံးရက်စွဲအရင်
	items.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa := str(a.get("published", ""))
			var pb := str(b.get("published", ""))
			return pa < pb if mode == "upcoming" else pa > pb
	)
	var pages := maxi(ceili(items.size() / float(PAGE_SIZE)), 1)
	_page = clampi(_page, 0, pages - 1)
	var empty := {
		"latest": "ဤအမျိုးအစားတွင် သတင်း မရှိသေးပါ",
		"upcoming": "ရက်စွဲအနာဂတ်ပါသော သတင်း မရှိသေးပါ",
		"favs": "နှစ်သက်ရာ သတင်း မရှိသေးပါ။ သတင်းကတ်ပေါ်က ☆ ကို နှိပ်ပြီး သိမ်းပါ။",
	}
	_list.show_articles(items.slice(_page * PAGE_SIZE, (_page + 1) * PAGE_SIZE), empty[mode])
	_pager.setup(_page, pages)
	_status.text = _status_text(mode, items.size())


func _status_text(mode: String, count: int) -> String:
	if mode == "upcoming":
		return "ကြိုတင်ကြော်ငြာ/အနာဂတ်ရက်စွဲ သတင်း %s ပုဒ်" % Fmt.digits(count)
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
