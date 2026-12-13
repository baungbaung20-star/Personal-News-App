extends RefCounted
## Social Media တင်ရန် hashtag များ ပြုလုပ်သည်: #အဓိကအမည် #အမျိုးအစား #N4M2 #သတင်းဌာန
## အဓိကအမည်ကို English ခေါင်းစဉ်မှ တွက်ချက်ထုတ်သည် (အင်တာနက်/AI မလို၊ ချက်ချင်းရ)။

const CATEGORY_TAGS := {
	"world": "WorldNews", "tech": "Tech", "science": "Science", "sport": "Sport", "business": "Business",
	"entertainment": "Entertainment", "music": "Music", "arts": "Arts", "markets": "Markets",
}

## အဓိကအမည်မဟုတ်သော ခေါင်းစဉ်ထိပ်ပိုင်း စကားလုံးများ (စာကြောင်းအစ အကြီးစာလုံး ဖြစ်တတ်သဖြင့်)
const STOP := [
	"the", "a", "an", "how", "why", "what", "when", "where", "who", "which", "this", "that", "these", "those",
	"new", "first", "last", "after", "before", "over", "under", "with", "without", "from", "into", "as", "at",
	"in", "on", "of", "to", "for", "by", "and", "or", "but", "is", "are", "was", "were", "be", "has", "have",
	"will", "can", "could", "would", "should", "may", "might", "not", "no", "yes", "its", "his", "her", "their",
	"our", "your", "my", "i", "we", "you", "they", "he", "she", "it", "us", "says", "say", "said", "more",
	"most", "best", "top", "big", "all", "some", "one", "two", "three", "about", "up", "out", "off", "now",
	"here", "there", "just", "than", "then", "so", "if", "do", "does", "did", "get", "gets", "got", "make",
	"makes", "made", "watch", "live", "report", "review", "exclusive", "breaking", "latest", "update", "why",
]


static func for_article(article: Dictionary) -> String:
	var tags: Array[String] = []
	var key := _key_object(str(article.get("title_en", "")))
	if not key.is_empty():
		tags.append(key)
	var cat := str(article.get("category", ""))
	if CATEGORY_TAGS.has(cat):
		tags.append(CATEGORY_TAGS[cat])
	tags.append("N4M2")
	var src := _clean(str(article.get("source", "")))
	if not src.is_empty():
		tags.append(src)
	var seen := {}
	var out: Array[String] = []
	for t in tags:
		if not seen.has(t.to_lower()):
			seen[t.to_lower()] = true
			out.append("#" + t)
	return " ".join(out)


## ခေါင်းစဉ်ထဲက အကြီးစာလုံးစပ်သော အမည်အစုအဝေး (ဥပမာ "Strictly Come Dancing") ကို ရွေး၊ မရှိလျှင် အရှည်ဆုံး စကားလုံး
## ပုဒ်ဖြတ်/ကော်လံ/ကွင်းစသော သင်္ကေတ ကျော်လျှင် အစုအဝေး ပြတ်သည်။
static func _key_object(title: String) -> String:
	var rx := RegEx.create_from_string("[A-Za-z0-9]+(?:['’][A-Za-z]+)?")
	var ms := rx.search_all(title)
	var words: Array[String] = []
	var best: Array[String] = []
	var run: Array[String] = []
	var prev_end := -1
	for i in ms.size():
		var m := ms[i]
		var w := m.get_string()
		w = RegEx.create_from_string("['’]s$").sub(w, "")  # Liverpool's -> Liverpool
		words.append(w)
		var gap := title.substr(prev_end, m.get_start() - prev_end) if prev_end >= 0 else ""
		prev_end = m.get_end()
		if not gap.strip_edges().is_empty():
			if not best.is_empty():
				break  # ပထမ အမည်အစုအဝေး ပြီးပြီ (နောက်ပိုင်း byline စသည်ကို မယူ)
			run = []  # သင်္ကေတကျော် -> အစုအဝေးအသစ်
		var next_is_name := i + 1 < ms.size() and _is_name_word(ms[i + 1].get_string())
		if _is_name_word(w) or (run.is_empty() and w.to_lower() == "new" and next_is_name):
			run.append(w)
			if run.size() > best.size() and run.size() <= 3:
				best = run.duplicate()
		else:
			if not best.is_empty():
				break
			run = []
	if best.is_empty():
		var longest := ""
		for w in words:
			if not STOP.has(w.to_lower()) and w.length() > longest.length():
				longest = w
		return _clean(longest).capitalize() if longest == longest.to_lower() else _clean(longest)
	return _clean("".join(best))


static func _is_name_word(w: String) -> bool:
	if STOP.has(w.to_lower()):
		return false
	var c := w.unicode_at(0)
	var upper_start := (c >= 65 and c <= 90) or (c >= 48 and c <= 57)  # A-Z သို့မဟုတ် ဂဏန်း
	# "Ex", "Mr" စသော တိုလွန်းသည့် စကားလုံးကို အမည်မဟုတ် (AI, UK, US ကဲ့သို့ အကြီးစာလုံးအားလုံးသာ ခွင့်ပြု)
	return upper_start and (w.length() >= 3 or w == w.to_upper())


## hashtag ထဲ ခွင့်ပြုသည့် စာလုံး (အက္ခရာ၊ ဂဏန်း) သာထား၊ အရှည် ၃၀ အထိ
static func _clean(s: String) -> String:
	var rx := RegEx.create_from_string("[^A-Za-z0-9]")
	return rx.sub(s, "", true).left(30)
