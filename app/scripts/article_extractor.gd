extends RefCounted
## သတင်းဌာန၏ HTML မှ အဓိကစာပိုဒ် (<p>, <h2>, <h3>) များကို ထုတ်ယူသည်။ backend/fetch_translate.py ၏ extract_article နှင့် တူသည်။

const MIN_CHARS := 400   ## ဒီထက်တိုလျှင် "ထုတ်မရ" (paywall, ဗီဒီယို စသည်)
const MAX_CHARS := 4000  ## ဘာသာမပြန်ခင် ဒီအရှည်အထိ ဖြတ်သည်
const SKIP := ["script", "style", "nav", "footer", "aside", "header", "form", "noscript", "svg", "figure", "iframe", "button"]
const BLOCK := ["p", "h2", "h3"]

static var _re_raw: RegEx
static var _re_tok: RegEx
static var _re_space: RegEx
static var _re_boiler: RegEx
static var _re_entity: RegEx

const NAMED := {
	"amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
	"rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“", "ndash": "–", "mdash": "—",
	"hellip": "…", "pound": "£", "euro": "€", "copy": "©",
}


static func _init_regex() -> void:
	if _re_raw != null:
		return
	_re_raw = RegEx.create_from_string("(?is)<!--.*?-->|<(script|style|noscript|svg)\\b[^>]*>.*?</\\1\\s*>")
	_re_tok = RegEx.create_from_string("<(/?)([A-Za-z][A-Za-z0-9]*)[^>]*>|([^<]+)")
	_re_space = RegEx.create_from_string("\\s+")
	_re_boiler = RegEx.create_from_string("(?i)\\b(subscribe|sign up|newsletter|cookies?|all rights reserved|follow us|advertisement)\\b")
	_re_entity = RegEx.create_from_string("&(#[0-9]+|#[xX][0-9a-fA-F]+|[A-Za-z]+);")


static func decode_entities(text: String) -> String:
	if not text.contains("&"):
		return text
	var out := ""
	var pos := 0
	for m in _re_entity.search_all(text):
		out += text.substr(pos, m.get_start() - pos)
		pos = m.get_end()
		var name := m.get_string(1)
		var rep := m.get_string(0)
		if name.begins_with("#x") or name.begins_with("#X"):
			rep = String.chr(name.substr(2).hex_to_int())
		elif name.begins_with("#"):
			rep = String.chr(int(name.substr(1)))
		elif NAMED.has(name):
			rep = NAMED[name]
		out += rep
	return out + text.substr(pos)


## စာပိုဒ်စာရင်း ပြန်ပေးသည်။ စာမလုံလောက်ရင် [] ပြန်သည်။
static func extract(html: String) -> Array:
	_init_regex()
	html = _re_raw.sub(html, " ", true)
	var skip := 0
	var st := {"buf": null, "heading": false, "article": 0}  # lambda ထဲမှာ ပြောင်းလို့ရအောင် Dictionary သုံး
	var all_paras: Array = []
	var article_paras: Array = []

	var flush := func() -> void:
		if st["buf"] == null:
			return
		var text := _re_space.sub(decode_entities("".join(PackedStringArray(st["buf"]))), " ", true).strip_edges()
		st["buf"] = null
		if text.length() >= (3 if st["heading"] else 40):
			all_paras.append(text)
			if st["article"] > 0:
				article_paras.append(text)

	for m in _re_tok.search_all(html):
		var text_part := m.get_string(3)
		if not text_part.is_empty():
			if st["buf"] != null and skip == 0:
				(st["buf"] as Array).append(text_part)
			continue
		var closing := m.get_string(1) == "/"
		var tag := m.get_string(2).to_lower()
		if not closing:
			if SKIP.has(tag):
				skip += 1
			elif skip == 0:
				if tag == "article" or tag == "main":
					st["article"] += 1
				elif BLOCK.has(tag):
					flush.call()
					st["buf"] = []
					st["heading"] = tag != "p"
				elif tag == "br" and st["buf"] != null:
					(st["buf"] as Array).append(" ")
		else:
			if SKIP.has(tag):
				if skip > 0:
					skip -= 1
			elif skip == 0:
				if tag == "article" or tag == "main":
					if st["article"] > 0:
						st["article"] -= 1
				elif BLOCK.has(tag):
					flush.call()
	flush.call()

	var paras := article_paras
	var total_len := 0
	for p: String in paras:
		total_len += p.length()
	if total_len < MIN_CHARS:
		paras = all_paras

	var out: Array = []
	var seen := {}
	var total := 0
	for p: String in paras:
		if seen.has(p) or (p.length() < 200 and _re_boiler.search(p) != null):
			continue
		seen[p] = true
		if not out.is_empty() and total + p.length() > MAX_CHARS:
			break
		out.append(p.substr(0, MAX_CHARS))
		total += out[-1].length()
	return out if total >= MIN_CHARS else []
