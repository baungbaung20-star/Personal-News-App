extends Node
## GitHub Pages မှ သတင်း၊ စာအပြည့်အစုံ၊ ဈေးကွက်ဒေတာကို ယူသည်။
## အင်တာနက်မရလျှင် ဖုန်းထဲ cache (သတင်းအတွက် mock data ပါ) သို့ ပြန်သွားသည်။

## origin = "remote" (အင်တာနက်မှ) | "cache" (ဖုန်းထဲ သိမ်းထားသည်) | "bundled" (mock data)
signal loaded(articles: Array, updated: String, origin: String)
signal failed(message: String)
signal body_loaded(article_id: String, paragraphs: Array)
signal body_failed(article_id: String)
signal market_loaded(data: Dictionary, origin: String)
signal market_failed

## GitHub Pages ၏ လိပ်စာ ("/" ဖြင့် အဆုံးသတ်)။ ဗလာထားလျှင် res://data/news.json (mock data) ကို သုံးမည်။
const BASE_URL := "https://baungbaung20-star.github.io/Personal-News-App/"

const Notifier := preload("res://scripts/notifier.gd")

const NEWS_CACHE := "user://news_cache.json"
const MARKET_CACHE := "user://market_cache.json"
const BUNDLED_NEWS := "res://data/news.json"
const BODY_CACHE_DIR := "user://bodies/"
const TIMEOUT_SECONDS := 30.0

## နောက်ဆုံး ဒေါင်းလုဒ် မအောင်မြင်ရသော အကြောင်းရင်း (ပြဿနာရှာရန်)
var last_error := ""
var _safe_id := RegEx.create_from_string("^[A-Za-z0-9_-]+$")


func refresh() -> void:
	if BASE_URL.is_empty() or not _http_get(BASE_URL + "news.json", _on_news):
		_load_local_news()


func fetch_market() -> void:
	if BASE_URL.is_empty() or not _http_get(BASE_URL + "market.json", _on_market):
		_market_from_cache()


func has_cached_body(article_id: String) -> bool:
	return _safe_id.search(article_id) != null and FileAccess.file_exists(BODY_CACHE_DIR + article_id + ".json")


## သတင်းတစ်ပုဒ်၏ စာအပြည့်အစုံကို ယူသည်။ ဖုန်းထဲ cache ရှိလျှင် အဲဒီကယူ၊ မရှိလျှင် ဒေါင်းပြီး သိမ်းသည်။
func fetch_body(article_id: String) -> void:
	# ဖိုင်လမ်းကြောင်း ဆန့်ကျင်ဘက် တိုက်ခိုက်မှု မဖြစ်စေရန် id ကို စစ်သည်။
	if BASE_URL.is_empty() or _safe_id.search(article_id) == null:
		body_failed.emit(article_id)
		return
	var cache_path := BODY_CACHE_DIR + article_id + ".json"
	if FileAccess.file_exists(cache_path):
		var cached := _read_body(FileAccess.get_file_as_string(cache_path))
		if not cached.is_empty():
			body_loaded.emit(article_id, cached)
			return
	var url := BASE_URL + "articles/" + article_id + ".json"
	if not _http_get(url, _on_body.bind(article_id, cache_path)):
		body_failed.emit(article_id)


## HTTP GET တစ်ခု ပို့သည်။ ပြီးလျှင် handler(text: String) ကို ခေါ်သည် (မအောင်မြင်လျှင် text = "")။
## ပို့မရလျှင် false ပြန်သည် (handler မခေါ်)။
## Android တွင် plugin ၏ ကိုယ်ပိုင် network ဖြင့် အရင်ကြိုးစားပြီး (မြန်မာ ISP များတွင် ပိုခံသည်)၊ မရလျှင် Godot HTTPRequest သို့ ပြောင်းသည်။
func _http_get(url: String, handler: Callable) -> bool:
	var plugin := Notifier.get_plugin()
	if plugin != null:
		var thread := Thread.new()
		thread.start(func() -> void:
			var body := str(plugin.httpGet(url))
			var err := str(plugin.getLastHttpError()) if body.is_empty() else ""
			_native_done.call_deferred(thread, url, handler, body, err)
		)
		return true
	return _godot_get(url, handler)


func _native_done(thread: Thread, url: String, handler: Callable, body: String, err: String) -> void:
	thread.wait_to_finish()
	if body.is_empty():
		last_error = "native: " + err
		if _godot_get(url, handler):
			return
	else:
		last_error = ""
	handler.call(body)


func _godot_get(url: String, handler: Callable) -> bool:
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT_SECONDS
	add_child(req)
	req.request_completed.connect(
		func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
			req.queue_free()
			var ok := result == HTTPRequest.RESULT_SUCCESS and code == 200
			if not ok:
				last_error += " | godot: result=%d http=%d" % [result, code]
			handler.call(body.get_string_from_utf8() if ok else "")
	)
	if req.request(url) != OK:
		req.queue_free()
		return false
	return true


# ---------------------------------------------------------------- သတင်း

func _on_news(text: String) -> void:
	var parsed := _parse_news(text)
	if parsed.is_empty():
		_load_local_news()
		return
	_save(NEWS_CACHE, text)
	loaded.emit(parsed["articles"], parsed["updated"], "remote")


func _load_local_news() -> void:
	if not BASE_URL.is_empty():
		var cached := _parse_news(_read(NEWS_CACHE))
		if not cached.is_empty():
			loaded.emit(cached["articles"], cached["updated"], "cache")
			return
	var bundled := _parse_news(_read(BUNDLED_NEWS))
	if bundled.is_empty():
		failed.emit("သတင်းများကို မရယူနိုင်ပါ။ နောက်မှ ပြန်ကြိုးစားပါ။")
	else:
		loaded.emit(bundled["articles"], bundled["updated"], "bundled")


## JSON ကို စစ်ပြီး အသစ်ဆုံးအရင် စီပေးသည်။ မမှန်ရင် {} ပြန်သည်။
func _parse_news(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("articles")) != TYPE_ARRAY:
		return {}
	var articles: Array = data["articles"].filter(
		func(a: Variant) -> bool:
			return typeof(a) == TYPE_DICTIONARY and a.has("title_my") and a.has("url")
	)
	articles.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return str(a.get("published", "")) > str(b.get("published", ""))
	)
	return {"articles": articles, "updated": str(data.get("updated", ""))}


# ------------------------------------------------------------ စာအပြည့်အစုံ

func _on_body(text: String, article_id: String, cache_path: String) -> void:
	var paragraphs := _read_body(text)
	if paragraphs.is_empty():
		body_failed.emit(article_id)
		return
	DirAccess.make_dir_recursive_absolute(BODY_CACHE_DIR)
	_save(cache_path, text)
	body_loaded.emit(article_id, paragraphs)


## {"paragraphs": ["...", ...]} ကို ဖတ်ပြီး စာသားပိုဒ်များ ပြန်ပေးသည်။ မမှန်ရင် [] ပြန်သည်။
func _read_body(text: String) -> Array:
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("paragraphs")) != TYPE_ARRAY:
		return []
	return data["paragraphs"].filter(
		func(p: Variant) -> bool: return typeof(p) == TYPE_STRING and not p.strip_edges().is_empty()
	)


# --------------------------------------------------------------- ဈေးကွက်

func _on_market(text: String) -> void:
	var data := _parse_market(text)
	if data.is_empty():
		_market_from_cache()
		return
	_save(MARKET_CACHE, text)
	market_loaded.emit(data, "remote")


func _market_from_cache() -> void:
	var data := _parse_market(_read(MARKET_CACHE))
	if data.is_empty():
		market_failed.emit()
	else:
		market_loaded.emit(data, "cache")


func _parse_market(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("groups")) != TYPE_ARRAY:
		return {}
	return data


# ------------------------------------------------------------------ ဖိုင်

func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _save(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
