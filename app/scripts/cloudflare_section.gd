extends VBoxContainer
## ဆက်တင်: ပုံထုတ်ရန် Cloudflare Workers AI (Account ID + API Token)။ Token ကို Android Keystore ဖြင့် encrypt လုပ်ပြီး သိမ်းသည်။

const Notifier := preload("res://scripts/notifier.gd")
const Settings := preload("res://scripts/settings.gd")

var _plugin: Object = Notifier.get_plugin()
var _account := LineEdit.new()
var _token := LineEdit.new()
var _status := Label.new()


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	if _plugin == null:
		add_child(_wrapped("ဤ build တွင် မရနိုင်ပါ။ APK တွင်သာ အလုပ်လုပ်ပါသည်။"))
		return
	add_child(_wrapped("သတင်းထဲမှ \"ပုံပြုလုပ်မည်\" ဖြင့် Social Media ပုံထုတ်ရန် Cloudflare Workers AI ကို သုံးသည်။ Token ကို ဖုန်း၏ Android Keystore (AES-256) ဖြင့်သာ သိမ်းသည်။"))
	_status.theme_type_variation = &"MutedLabel"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_account.placeholder_text = "Cloudflare Account ID"
	_account.text = Settings.get_cf_account()
	_account.custom_minimum_size.y = 64
	add_child(_account)
	_token.secret = true
	_token.placeholder_text = "API Token ကို paste လုပ်ပါ"
	_token.custom_minimum_size.y = 64
	add_child(_token)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var save := Button.new()
	save.text = "သိမ်းမည်"
	save.theme_type_variation = &"PrimaryButton"
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save)
	row.add_child(save)
	var test := Button.new()
	test.text = "စမ်းသပ်မည်"
	test.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test.pressed.connect(_test)
	row.add_child(test)
	var del := Button.new()
	del.text = "ဖျက်မည်"
	del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del.pressed.connect(_delete)
	row.add_child(del)
	add_child(row)
	_update("")


func _wrapped(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = &"MutedLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _update(extra: String) -> void:
	var acct := "Account ID: " + ("သိမ်းထားသည် ✓" if not Settings.get_cf_account().is_empty() else "မရှိသေးပါ")
	var tok := "Token: " + ("သိမ်းထားသည် ✓" if _plugin.hasSecret("cf_token") else "မရှိသေးပါ")
	_status.text = acct + "  |  " + tok + ("\n" + extra if not extra.is_empty() else "")


func _save() -> void:
	if not _account.text.strip_edges().is_empty():
		Settings.set_cf_account(_account.text)
	var t := _token.text.strip_edges()
	if not t.is_empty():
		if _plugin.saveSecret("cf_token", t):
			_token.text = ""
		else:
			_update("Token သိမ်း၍မရပါ။")
			return
	_update("သိမ်းပြီးပါပြီ။ \"စမ်းသပ်မည်\" ဖြင့် စစ်ကြည့်ပါ။")


func _delete() -> void:
	_plugin.clearSecret("cf_token")
	_token.text = ""
	_update("Token ကို ဖျက်ပြီးပါပြီ။")


func _test() -> void:
	_update("Cloudflare သို့ ချိတ်ဆက်စမ်းနေသည်…")
	var plugin := _plugin
	var account := Settings.get_cf_account()
	var path := ProjectSettings.globalize_path("user://cf_test.jpg")
	var thread := Thread.new()
	thread.start(func() -> void:
		var ok: bool = plugin.cloudflareImage(account, "a small red circle on white background, minimal, no text", 7, path)
		var err := str(plugin.getLastHttpError())
		_tested.call_deferred(thread, ok, err)
	)


func _tested(thread: Thread, ok: bool, err: String) -> void:
	thread.wait_to_finish()
	DirAccess.remove_absolute("user://cf_test.jpg")
	if ok:
		_update("အောင်မြင်သည် ✓")
	elif err.begins_with("net "):
		_update("ချိတ်ဆက်မရပါ။ မြန်မာမှ တိုက်ရိုက်မရလျှင် VPN ဖွင့်ပြီး ထပ်စမ်းပါ။")
	elif err.begins_with("http 401") or err.begins_with("http 403") or err == "bad account":
		_update("Account ID သို့မဟုတ် Token မမှန်ပါ (Token တွင် Workers AI ခွင့်ပြုချက် လိုသည်)။")
	elif err.begins_with("http 429"):
		_update("Token မှန်သော်လည်း ယနေ့ အခမဲ့ အသုံးပြုခွင့် ပြည့်နေသည်။")
	else:
		_update("မအောင်မြင်ပါ: " + err.left(200))
