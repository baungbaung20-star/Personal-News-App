extends RefCounted
## ဆက်တင်များကို ဖုန်းထဲ (user://settings.cfg) မှာ သိမ်းသည်။

const PATH := "user://settings.cfg"
const SCALES: Array[float] = [0.9, 1.0, 1.2]  ## UI အရွယ်အစား: သေး / ပုံမှန် / ကြီး
const SCALE_LABELS: Array[String] = ["သေး", "ပုံမှန်", "ကြီး"]
## အသိပေးချက်ရွေးနိုင်သော category များ (ဈေးကွက်သည် သတင်းမဟုတ်၍ မပါ)
const NOTIFY_CATEGORIES: Array[String] = ["world", "tech", "science", "sport", "business", "entertainment", "music", "arts"]


static func _cfg() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(PATH)  # မရှိလျှင် ဗလာအတိုင်း
	return cfg


static func get_scale_index() -> int:
	return clampi(int(_cfg().get_value("ui", "scale_index", 1)), 0, SCALES.size() - 1)


static func set_scale_index(i: int) -> void:
	var cfg := _cfg()
	cfg.set_value("ui", "scale_index", i)
	cfg.save(PATH)


## အသိပေးမည့် category များ။ ဗလာ array = အားလုံး။
static func get_notify_categories() -> Array:
	return _cfg().get_value("notify", "categories", [])


static func set_notify_categories(cats: Array) -> void:
	var cfg := _cfg()
	cfg.set_value("notify", "categories", cats)
	cfg.save(PATH)


## Cloudflare account id (လျှို့ဝှက်မဟုတ်၍ ဤနေရာတွင် သိမ်းသည်၊ API token ကိုတော့ Keystore ထဲ)
static func get_cf_account() -> String:
	return str(_cfg().get_value("image", "cf_account", ""))


static func set_cf_account(id: String) -> void:
	var cfg := _cfg()
	cfg.set_value("image", "cf_account", id.strip_edges())
	cfg.save(PATH)
