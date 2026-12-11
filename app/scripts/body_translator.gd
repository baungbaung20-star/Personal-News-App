extends Node
## သတင်းကို ဖွင့်ကြည့်သည့်အခါ စာအပြည့်အစုံကို ဖုန်းကနေ တိုက်ရိုက် ဆွဲ၊ ဘာသာပြန်၊ ဖုန်းထဲ သိမ်းသည်။
## အဆင့်များ: သတင်းဌာန HTML ဆွဲ -> စာပိုဒ်ထုတ် -> Gemini ဘာသာပြန် -> user://bodies/<id>.json

const Extractor := preload("res://scripts/article_extractor.gd")
const Gemini := preload("res://scripts/gemini.gd")
const Notifier := preload("res://scripts/notifier.gd")

const CACHE_DIR := "user://bodies/"

signal done(article_id: String, paragraphs: Array)
## reason: nokey | badkey | region | net | quota | page | paywall | badresult | other
signal failed(article_id: String, reason: String)

var _busy := {}


static func has_key() -> bool:
	var plugin := Notifier.get_plugin()
	return plugin != null and plugin.hasApiKey()


func translate(article_id: String, url: String) -> void:
	var plugin := Notifier.get_plugin()
	if plugin == null or not plugin.hasApiKey():
		failed.emit(article_id, "nokey")
		return
	if _busy.has(article_id):
		return
	_busy[article_id] = true
	var thread := Thread.new()
	thread.start(func() -> void:
		var result := _work(plugin, url)
		_finish.call_deferred(thread, article_id, result)
	)


static func _work(plugin: Object, url: String) -> Dictionary:
	var html := str(plugin.httpGetPage(url))
	if html.is_empty():
		return {"ok": false, "reason": "page"}
	var paragraphs := Extractor.extract(html)
	if paragraphs.is_empty():
		return {"ok": false, "reason": "paywall"}
	return Gemini.translate(plugin, paragraphs)


func _finish(thread: Thread, article_id: String, result: Dictionary) -> void:
	thread.wait_to_finish()
	_busy.erase(article_id)
	if not result["ok"]:
		failed.emit(article_id, str(result["reason"]))
		return
	var paragraphs: Array = result["paragraphs"]
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var f := FileAccess.open(CACHE_DIR + article_id + ".json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"id": article_id, "paragraphs": paragraphs}))
	done.emit(article_id, paragraphs)


## ဆက်တင်မှ "စမ်းသပ်မည်": Gemini ကို တိုတောင်းစွာ ခေါ်ကြည့်ပြီး အကြောင်းရင်း ပြန်ပေးသည်။
func ping(callback: Callable) -> void:
	var plugin := Notifier.get_plugin()
	if plugin == null:
		callback.call({"ok": false, "reason": "other"})
		return
	var thread := Thread.new()
	thread.start(func() -> void:
		var body := JSON.stringify({"contents": [{"parts": [{"text": "Reply with the single word: OK"}]}]})
		var res := Gemini.call_chain(plugin, body)
		(func() -> void:
			thread.wait_to_finish()
			callback.call(res)
		).call_deferred()
	)
