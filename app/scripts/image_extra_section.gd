extends VBoxContainer
## ဆက်တင်: အရန် အခမဲ့ ပုံထုတ် provider များ (Cloudflare ပြည့်လျှင် အလိုအလျောက် ကူးသုံးသည်)။
## Key များကို Android Keystore ဖြင့် encrypt လုပ်ပြီး သိမ်းသည်။

const Notifier := preload("res://scripts/notifier.gd")
const Providers := preload("res://scripts/image_providers.gd")

var _plugin: Object = Notifier.get_plugin()
var _status := Label.new()
var _fields := {}  # id -> LineEdit


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	if _plugin == null:
		add_child(_wrapped("ဤ build တွင် မရနိုင်ပါ။ APK တွင်သာ အလုပ်လုပ်ပါသည်။"))
		return
	add_child(_wrapped("Cloudflare ၏ တစ်နေ့စာ အခမဲ့ ပြည့်သွားလျှင် အောက်ပါ အခမဲ့ ဝန်ဆောင်မှုများကို အစဉ်လိုက် အလိုအလျောက် ကြိုးစားမည်။ Pollinations က key မလိုဘဲ သုံးနိုင်သည် (key ရှိလျှင် ထည့်နိုင်သည်)။ ကဒ်/ငွေပေးချေမှု မထည့်ပါနှင့်၊ ပြည့်လျှင် ရပ်သွားမည်သာ ဖြစ်သည်။"))
	_status.theme_type_variation = &"MutedLabel"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	for id: String in ["pollinations", "together", "huggingface"]:
		_add_provider(id)
	_update("")


func _add_provider(id: String) -> void:
	var title := Label.new()
	title.text = str(Providers.NAMES[id])
	add_child(title)
	var f := LineEdit.new()
	f.secret = true
	f.placeholder_text = "Key ကို paste လုပ်ပါ" + (" (မလိုလည်း ရ)" if id == "pollinations" else "")
	f.custom_minimum_size.y = 64
	add_child(f)
	_fields[id] = f
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var save := Button.new()
	save.text = "သိမ်းမည်"
	save.theme_type_variation = &"PrimaryButton"
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save.bind(id))
	row.add_child(save)
	var test := Button.new()
	test.text = "စမ်းသပ်မည်"
	test.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test.pressed.connect(_test.bind(id))
	row.add_child(test)
	var del := Button.new()
	del.text = "ဖျက်မည်"
	del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del.pressed.connect(_delete.bind(id))
	row.add_child(del)
	add_child(row)


func _wrapped(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"MutedLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _mark(id: String) -> String:
	var has: bool = _plugin.hasSecret(str(Providers.SECRETS[id]))
	return str(Providers.NAMES[id]) + ": " + ("Key သိမ်းထားသည် ✓" if has else ("key မလို" if id == "pollinations" else "မရှိသေးပါ"))


func _update(extra: String) -> void:
	_status.text = "\n".join([_mark("pollinations"), _mark("together"), _mark("huggingface")]) + ("\n" + extra if not extra.is_empty() else "")


func _save(id: String) -> void:
	var t: String = (_fields[id] as LineEdit).text.strip_edges()
	if t.is_empty():
		_update("Key ကို အရင် paste လုပ်ပါ။")
		return
	if _plugin.saveSecret(str(Providers.SECRETS[id]), t):
		(_fields[id] as LineEdit).text = ""
		_update("%s သိမ်းပြီးပါပြီ။ \"စမ်းသပ်မည်\" ဖြင့် စစ်ကြည့်ပါ။" % Providers.NAMES[id])
	else:
		_update("သိမ်း၍မရပါ။")


func _delete(id: String) -> void:
	_plugin.clearSecret(str(Providers.SECRETS[id]))
	(_fields[id] as LineEdit).text = ""
	_update("%s key ကို ဖျက်ပြီးပါပြီ။" % Providers.NAMES[id])


func _test(id: String) -> void:
	if not Providers.available(_plugin, id):
		_update("%s: Key မရှိသေးပါ။" % Providers.NAMES[id])
		return
	_update("%s သို့ စမ်းနေသည်… (ကြာနိုင်သည်)" % Providers.NAMES[id])
	var plugin := _plugin
	var path := ProjectSettings.globalize_path("user://extra_test.jpg")
	var thread := Thread.new()
	thread.start(func() -> void:
		var r := Providers.run_one(plugin, id, "a small red circle on white background, minimal, no text", path)
		_tested.call_deferred(thread, id, r["ok"], r["err"])
	)


func _tested(thread: Thread, id: String, ok: bool, err: String) -> void:
	thread.wait_to_finish()
	DirAccess.remove_absolute("user://extra_test.jpg")
	if ok:
		_update("%s: အောင်မြင်သည် ✓" % Providers.NAMES[id])
	else:
		_update("%s: မအောင်ပါ — %s\n(%s)" % [Providers.NAMES[id], Providers.short_error(err), err.left(160)])
