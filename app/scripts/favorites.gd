extends RefCounted
## နှစ်သက်ရာ (Favourite) သတင်းများ။ သတင်းတစ်ပုဒ်လုံး၏ မိတ္တူကို သိမ်းထားသဖြင့်
## server စာရင်းမှ ပျောက်သွားသည့်တိုင် ဆက်ဖတ်နိုင်သည်။

const PATH := "user://favorites.json"

static var _items: Dictionary = {}  # id -> article
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(PATH):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if typeof(data) == TYPE_DICTIONARY:
			_items = data


static func _save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_items))


static func is_fav(article_id: String) -> bool:
	_load()
	return _items.has(article_id)


## ပြောင်းပြီးနောက် အခြေအနေ (true = နှစ်သက်ရာထဲရှိ) ကို ပြန်ပေးသည်။
static func toggle(article: Dictionary) -> bool:
	_load()
	var id := str(article.get("id", ""))
	if id.is_empty():
		return false
	if _items.has(id):
		_items.erase(id)
	else:
		_items[id] = article
	_save()
	return _items.has(id)


static func all() -> Array:
	_load()
	return _items.values()
