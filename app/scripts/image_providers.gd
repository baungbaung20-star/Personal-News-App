extends RefCounted
## ပုံထုတ် provider အစီအစဉ်: Cloudflare → Pollinations → Together → Hugging Face (အားလုံး အခမဲ့သာ)။
## တစ်ခု ပြည့်/ပျက်လျှင် နောက်တစ်ခုသို့ အလိုအလျောက် ကူးသည်။ ပုံကို path သို့ ရေးသည်။

const Settings := preload("res://scripts/settings.gd")

const NAMES := {
	"cloudflare": "Cloudflare",
	"pollinations": "Pollinations",
	"together": "Together AI",
	"huggingface": "Hugging Face",
}
const ORDER: Array[String] = ["cloudflare", "pollinations", "together", "huggingface"]
## provider → Keystore secret name
const SECRETS := {"cloudflare": "cf_token", "pollinations": "pl_token", "together": "together_token", "huggingface": "hf_token"}


## ဤ provider ကို သုံးနိုင်ရန် လိုအပ်ချက် ပြည့်စုံမလား။ (Pollinations က key မလိုပါ)
static func available(plugin: Object, id: String) -> bool:
	if plugin == null:
		return false
	match id:
		"cloudflare":
			return plugin.hasSecret("cf_token") and not Settings.get_cf_account().is_empty()
		"pollinations":
			return true
		_:
			return plugin.hasSecret(str(SECRETS[id]))


static func any_available(plugin: Object) -> bool:
	for id in ORDER:
		if available(plugin, id):
			return true
	return false


## တစ်ခုတည်း ခေါ်သည် (Thread ထဲမှ ခေါ်ရမည်)။ {ok, err}
static func run_one(plugin: Object, id: String, prompt: String, path: String) -> Dictionary:
	var ok := false
	if id == "cloudflare":
		ok = plugin.cloudflareImage(Settings.get_cf_account(), prompt, 0, path)
	else:
		ok = plugin.freeImage(id, prompt, path)
	return {"ok": ok, "err": "" if ok else str(plugin.getLastHttpError())}


## အစီအစဉ်အတိုင်း ကြိုးစားသည် (Thread ထဲမှ)။ {ok, used, err (နောက်ဆုံးအမှား), tried: [[id, err], ...]}
static func generate(plugin: Object, prompt: String, path: String) -> Dictionary:
	var tried: Array = []
	for id in ORDER:
		if not available(plugin, id):
			continue
		var r := run_one(plugin, id, prompt, path)
		if r["ok"]:
			return {"ok": true, "used": id, "err": "", "tried": tried}
		tried.append([id, r["err"]])
	var last := ""
	if tried.size() > 0:
		last = str(tried[tried.size() - 1][1])
	return {"ok": false, "used": "", "err": last, "tried": tried}


static func short_error(err: String) -> String:
	if err.begins_with("net "):
		return "ချိတ်ဆက်မရ"
	if err.begins_with("http 429") or err.begins_with("http 402"):
		return "ယနေ့ အခမဲ့ ပြည့်နေ"
	if err.begins_with("http 401") or err.begins_with("http 403") or err == "bad account":
		return "Key/Token မမှန်"
	if err == "nokey":
		return "Key မရှိ"
	return err.left(60)
