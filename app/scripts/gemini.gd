extends RefCounted
## Gemini ဖြင့် စာပိုဒ်များ ဘာသာပြန်ခြင်း။ ခေါ်ဆိုမှုကို Android plugin (geminiGenerate) က လုပ်ပြီး key ကို plugin အတွင်းမှာပဲ decrypt လုပ်သုံးသည်။
## Thread ထဲမှ ခေါ်ရမည် (network စောင့်သဖြင့်)။

const MyText := preload("res://scripts/my_text.gd")

## model တစ်ခုချင်းစီ၏ free quota သီးခြားဖြစ်၍ ပြည့်လျှင် နောက်တစ်ခုသို့ ပြောင်း
const MODELS: Array[String] = [
	"gemini-3.5-flash-lite", "gemini-3.5-flash", "gemini-3.1-flash-lite", "gemini-3-flash-preview",
	"gemini-2.5-flash-lite", "gemini-2.5-flash", "gemini-3.6-flash", "gemini-3.7-flash",
]

const PROMPT := (
	"You are a professional news translator. Below is a JSON array containing the "
	+ "paragraphs of one English news article. Translate every paragraph into natural "
	+ "Burmese (Myanmar language).\n"
	+ "Rules:\n"
	+ "- Use standard Myanmar Unicode. NEVER use Zawgyi encoding. Type diacritics in the correct "
	+ "Unicode order so every syllable renders without dotted circles.\n"
	+ "- Write ALL numbers (dates, scores, prices, percentages) with Western digits 0-9, never "
	+ "Myanmar digits. Never use the Myanmar digit zero as the letter wa.\n"
	+ "- Use plain, common Burmese vocabulary as in Burmese news media; avoid rare literary "
	+ "or Pali words, and avoid inventing words.\n"
	+ "- Translate faithfully. Do not add facts, opinions, or explanations. Do not summarize.\n"
	+ "- Keep numbers accurate. Write names of people, organizations and places in a form "
	+ "Burmese readers recognize (transliterate when a common Burmese form exists, otherwise "
	+ "keep the Latin spelling). Keep well-known tech terms such as AI, iPhone, Windows in "
	+ "Latin letters.\n"
	+ "- Return a JSON array of strings: the translation of each paragraph, in the same "
	+ "order and with the same number of items as the input.\n\n"
	+ "Paragraphs:\n"
)

static var _model_index := 0


## {"ok": true, "paragraphs": [...]} သို့မဟုတ် {"ok": false, "reason": "..."}
## reason: nokey | badkey | region | net | quota | badresult | other
static func translate(plugin: Object, paragraphs: Array) -> Dictionary:
	var body := {
		"contents": [{"parts": [{"text": PROMPT + JSON.stringify(paragraphs)}]}],
		"generationConfig": {
			"temperature": 0.2,
			"responseMimeType": "application/json",
			"responseSchema": {"type": "ARRAY", "items": {"type": "STRING"}},
		},
	}
	var res := call_chain(plugin, JSON.stringify(body))
	if not res["ok"]:
		return res
	var out := parse_translation(str(res["text"]))
	return {"ok": true, "paragraphs": out} if not out.is_empty() else {"ok": false, "reason": "badresult"}


## model များကို တစ်ခုပြီးတစ်ခု စမ်းသည်။ ပထမ အောင်မြင်သည့် model ကို မှတ်ထားသည်။
static func call_chain(plugin: Object, body_json: String) -> Dictionary:
	var last := "other"
	var tried := 0
	while tried < MODELS.size():
		var model := MODELS[_model_index % MODELS.size()]
		var text := str(plugin.geminiGenerate(model, body_json))
		if not text.is_empty():
			return {"ok": true, "text": text, "model": model}
		var reason := classify(str(plugin.getLastHttpError()))
		last = reason
		if reason == "quota" or reason == "missing":  # ဒီ model သုံးမရ -> နောက်တစ်ခု
			_model_index = (_model_index + 1) % MODELS.size()
			tried += 1
			continue
		return {"ok": false, "reason": reason, "detail": str(plugin.getLastHttpError()).left(300)}
	return {"ok": false, "reason": "quota" if last == "quota" else "other"}


static func classify(err: String) -> String:
	if err == "nokey":
		return "nokey"
	if err.begins_with("net "):
		return "net"
	if err.begins_with("http 429") or err.begins_with("http 503") or err.begins_with("http 500"):
		return "quota"
	if err.begins_with("http 404"):
		return "missing"
	if err.contains("location is not supported"):
		return "region"
	if err.begins_with("http 400") or err.begins_with("http 401") or err.begins_with("http 403"):
		return "badkey" if (err.contains("API key") or err.begins_with("http 401") or err.begins_with("http 403")) else "other"
	return "other"


## Gemini ၏ response JSON မှ စာပိုဒ်များကို ဖတ်၍ သန့်ရှင်းရေးလုပ်သည်။ မမှန်လျှင် [] ပြန်သည်။
static func parse_translation(response_text: String) -> Array:
	var data: Variant = JSON.parse_string(response_text)
	if typeof(data) != TYPE_DICTIONARY:
		return []
	var cands: Variant = data.get("candidates")
	if typeof(cands) != TYPE_ARRAY or cands.is_empty():
		return []
	var parts: Variant = cands[0].get("content", {}).get("parts")
	if typeof(parts) != TYPE_ARRAY or parts.is_empty():
		return []
	var arr: Variant = JSON.parse_string(str(parts[0].get("text", "")))
	if typeof(arr) != TYPE_ARRAY:
		return []
	var out: Array = []
	for s: Variant in arr:
		if typeof(s) == TYPE_STRING and not (s as String).strip_edges().is_empty():
			out.append(MyText.normalize(s))
	if out.is_empty():
		return []
	var burmese := 0
	for s: String in out:
		if MyText.is_zawgyi(s):
			return []
		if MyText.has_burmese(s):
			burmese += 1
	return out if burmese * 2 >= out.size() else []
