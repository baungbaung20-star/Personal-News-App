extends AcceptDialog
## သတင်းအသစ် Notification ဖွင့်/ပိတ်၊ စမ်းသပ်၊ အခြေအနေကြည့်သည့် ပြတင်းပေါက်

const Notifier := preload("res://scripts/notifier.gd")

var _plugin: Object = Notifier.get_plugin()
var _switch := CheckButton.new()
var _status := Label.new()


func _ready() -> void:
	title = "သတင်းအသစ် အသိပေးချက်"
	ok_button_text = "ပိတ်မည်"
	min_size = Vector2i(620, 0)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	add_child(box)

	if _plugin == null:
		var info := Label.new()
		info.text = "ဤ build တွင် Android notification plugin မပါပါ။ GitHub Actions ဖြင့် build လုပ်ထားသော APK တွင်သာ အလုပ်လုပ်ပါသည်။"
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(info)
		return

	_switch.text = "သတင်းအသစ်ဝင်လျှင် အသိပေးမည် (၁၅ မိနစ်တစ်ကြိမ် စစ်)"
	_switch.button_pressed = _plugin.isEnabled()
	_switch.toggled.connect(_on_toggled)
	box.add_child(_switch)

	var test := Button.new()
	test.text = "စမ်းသပ် notification ပို့မည်"
	test.pressed.connect(func() -> void:
		_plugin.testNotify()
		_refresh()
	)
	box.add_child(test)

	_status.theme_type_variation = &"MutedLabel"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_refresh()


func _on_toggled(on: bool) -> void:
	_plugin.setEnabled(on)
	_refresh()


func _refresh() -> void:
	_status.text = str(_plugin.getStatus())
