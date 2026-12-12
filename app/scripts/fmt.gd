extends RefCounted
## စာသားနှင့် အချိန် ပုံစံချရေး လက်ကူကိရိယာများ

const MY_DIGITS := "၀၁၂၃၄၅၆၇၈၉"


static func digits(n: int) -> String:
	var out := ""
	for ch in str(absi(n)):
		out += MY_DIGITS[int(ch)]
	return out


static func to_unix(iso: String) -> float:
	return Time.get_unix_time_from_datetime_string(iso.trim_suffix("Z")) if not iso.is_empty() else 0.0


## ရက်စွဲက အနာဂတ် (မရောက်သေးသော) ဖြစ်သလား။ ၁ မိနစ်အထိ နာရီကွာဟမှု ခွင့်ပြု။
static func is_future(iso: String) -> bool:
	return to_unix(iso) > Time.get_unix_time_from_system() + 60.0


## သတင်းကတ်ပေါ်က အချိန်စာ: အနာဂတ်ဆိုလျှင် ရက်စွဲ (လ-ရက်)၊ မဟုတ်လျှင် "၅ မိနစ်က"
static func meta_time(iso: String) -> String:
	if is_future(iso):
		return "%s/%s" % [digits(int(iso.substr(5, 2))), digits(int(iso.substr(8, 2)))]
	return relative_time(iso)


## ISO 8601 (UTC) အချိန်ကို "၅ မိနစ်က" ကဲ့သို့ မြန်မာလို ပြောင်းပေးသည်။
static func relative_time(iso: String) -> String:
	if iso.is_empty():
		return ""
	var then := Time.get_unix_time_from_datetime_string(iso.trim_suffix("Z"))
	var diff := int(Time.get_unix_time_from_system() - then)
	if diff < 60:
		return "ယခုလေးတင်"
	if diff < 3600:
		return "%sမိနစ်က" % digits(floori(diff / 60.0))
	if diff < 86400:
		return "%sနာရီက" % digits(floori(diff / 3600.0))
	return "%sရက်က" % digits(floori(diff / 86400.0))


## 1234567.891 -> "1,234,567.89" (decimals နေရာအလိုက်)
static func number(value: float, decimals: int) -> String:
	var parts := (("%." + str(decimals) + "f") % absf(value)).split(".")
	var whole: String = parts[0]
	var grouped := ""
	for i in whole.length():
		if i > 0 and (whole.length() - i) % 3 == 0:
			grouped += ","
		grouped += whole[i]
	var out := grouped if parts.size() < 2 else grouped + "." + parts[1]
	return ("-" if value < 0 else "") + out
