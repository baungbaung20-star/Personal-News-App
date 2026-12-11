extends RefCounted
## AI ထုတ်သော မြန်မာစာ၏ အမှားများ ပြင်ခြင်း။ backend/fetch_translate.py ၏ normalize_my / is_zawgyi နှင့် တူသည်။

static var _re_zawgyi: RegEx
static var _re_zero: RegEx
static var _re_marks: RegEx
static var _re_burmese: RegEx

## Unicode အစဉ်: ျ ြ ွ ှ -> ေ -> ာ ါ -> ိ ီ -> ု ူ
const RANK := {
	0x103b: 1, 0x103c: 2, 0x103d: 3, 0x103e: 4,
	0x1031: 5, 0x102c: 6, 0x102b: 6,
	0x102d: 7, 0x102e: 7, 0x102f: 8, 0x1030: 8,
}


static func _init_regex() -> void:
	if _re_zawgyi != null:
		return
	_re_zawgyi = RegEx.create_from_string("[\\x{1060}-\\x{1097}]|(?:^|[^\\x{1000}-\\x{1021}\\x{103b}-\\x{103e}\\x{1039}])\\x{1031}")
	_re_zero = RegEx.create_from_string("(?<=[\\x{1000}-\\x{1021}\\x{102b}-\\x{103e}])\\x{1040}|\\x{1040}(?=[\\x{1000}-\\x{1021}\\x{102b}-\\x{103e}])")
	_re_marks = RegEx.create_from_string("[\\x{102b}-\\x{102f}\\x{1030}\\x{1031}\\x{103b}-\\x{103e}]{2,}")
	_re_burmese = RegEx.create_from_string("[\\x{1000}-\\x{109f}]")


static func is_zawgyi(text: String) -> bool:
	_init_regex()
	return _re_zawgyi.search(text) != null


static func has_burmese(text: String) -> bool:
	_init_regex()
	return _re_burmese.search(text) != null


static func normalize(text: String) -> String:
	_init_regex()
	text = text.replace("​", "").replace("﻿", "").replace("‌", "")
	text = _re_zero.sub(text, "ဝ", true)
	var out := ""
	var pos := 0
	for m in _re_marks.search_all(text):
		out += text.substr(pos, m.get_start() - pos) + _reorder(m.get_string(0))
		pos = m.get_end()
	return (out + text.substr(pos)).strip_edges()


static func _reorder(run: String) -> String:
	var codes: Array = []
	for i in run.length():
		codes.append(run.unicode_at(i))
	# တည်ငြိမ်သော insertion sort
	for i in range(1, codes.size()):
		var c: int = codes[i]
		var j := i - 1
		while j >= 0 and RANK[codes[j]] > RANK[c]:
			codes[j + 1] = codes[j]
			j -= 1
		codes[j + 1] = c
	var s := ""
	for c: int in codes:
		s += String.chr(c)
	return s
