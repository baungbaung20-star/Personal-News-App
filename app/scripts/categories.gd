extends RefCounted
## အမျိုးအစား (category) အားလုံးကို တစ်နေရာတည်းမှာ သတ်မှတ်ထားသည်။ (အမည်၊ အရောင်၊ menu အစဉ်)

const ALL := "all"
const MARKETS := "markets"  ## သတင်းမဟုတ်ဘဲ ဈေးကွက်ဒေတာ စာမျက်နှာ

## Menu တွင် ပြမည့် အစဉ်
const ORDER: Array[String] = [ALL, "world", "tech", "science", "sport", "business", "entertainment", "music", "arts", MARKETS]

const INFO := {
	"all": {"label": "အားလုံး", "color": Color("4f46e5")},
	"world": {"label": "ကမ္ဘာ့သတင်း", "color": Color("2563eb")},
	"tech": {"label": "နည်းပညာ", "color": Color("7c3aed")},
	"science": {"label": "သိပ္ပံ", "color": Color("059669")},
	"sport": {"label": "အားကစား", "color": Color("ea580c")},
	"business": {"label": "စီးပွားရေး", "color": Color("0d9488")},
	"entertainment": {"label": "ဖျော်ဖြေရေး", "color": Color("e11d48")},
	"music": {"label": "ဂီတ", "color": Color("c026d3")},
	"arts": {"label": "အနုပညာ", "color": Color("65a30d")},
	"markets": {"label": "ဈေးကွက်", "color": Color("ca8a04")},
}


static func label(id: String) -> String:
	return (INFO.get(id, INFO["world"]) as Dictionary)["label"]


static func color(id: String) -> Color:
	return (INFO.get(id, INFO["world"]) as Dictionary)["color"]
