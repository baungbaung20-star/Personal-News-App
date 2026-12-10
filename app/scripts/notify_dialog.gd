extends Control
## သတင်းအသစ် Notification ဖွင့်/ပိတ်၊ စမ်းသပ်၊ အခြေအနေကြည့်သည့် ပြတင်းပေါက်
## (Window အစား app အတွင်း overlay card သုံးသည် — app theme/အရောင်နှင့် ကိုက်ညီစေရန်)

const AppTheme := preload("res://scripts/app_theme.gd")
const Notifier := preload("res://scripts/notifier.gd")
const Tap := preload("res://scripts/tap.gd")

signal closed

var _plugin: Object = Notifier.get_plugin()
var _switch := CheckButton.new()
var _status := Label.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.07, 0.16, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Tap.attach(dim, close)  # နောက်ခံကို နှိပ်ရင် ပိတ်
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style())
	card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 72.0, 640.0)
	center.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	card.add_child(box)

	var title := Label.new()
	title.text = "သတင်းအသစ် အသိပေးချက်"
	title.theme_type_variation = &"TitleLabel"
	box.add_child(title)

	if _plugin == null:
		box.add_child(_wrapped("ဤ build တွင် Android notification plugin မပါပါ။ GitHub Actions ဖြင့် build လုပ်ထားသော APK တွင်သာ အလုပ်လုပ်ပါသည်။", &"MutedLabel"))
	else:
		box.add_child(_switch_row())
		var test := Button.new()
		test.text = "စမ်းသပ် notification ပို့မည်"
		test.theme_type_variation = &"PrimaryButton"
		test.custom_minimum_size.y = 64
		test.pressed.connect(func() -> void:
			_plugin.testNotify()
			_refresh()
		)
		box.add_child(test)
		box.add_child(_status_box())
		_refresh()

	var close_button := Button.new()
	close_button.text = "ပိတ်မည်"
	close_button.custom_minimum_size.y = 60
	close_button.pressed.connect(close)
	box.add_child(close_button)


func close() -> void:
	closed.emit()
	queue_free()


func _card_style() -> StyleBoxFlat:
	var sb := AppTheme.box(AppTheme.CARD, 32, 32, 30)
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 28
	sb.shadow_offset = Vector2(0, 8)
	return sb


func _switch_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.add_theme_constant_override("separation", 2)
	texts.add_child(_wrapped("သတင်းအသစ်ဝင်လျှင် အသိပေးမည်", &""))
	texts.add_child(_wrapped("၁၅ မိနစ်တစ်ကြိမ် စစ်ဆေးမည်", &"MutedLabel"))
	row.add_child(texts)
	_switch.button_pressed = _plugin.isEnabled()
	_switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_switch.toggled.connect(func(on: bool) -> void:
		_plugin.setEnabled(on)
		_refresh()
	)
	row.add_child(_switch)
	return row


func _status_box() -> Control:
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"NoteBox"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 240
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	panel.add_child(scroll)
	_status.theme_type_variation = &"MutedLabel"
	_status.add_theme_font_size_override("font_size", 17)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_status)
	return panel


func _wrapped(text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	if variation != &"":
		label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _refresh() -> void:
	_status.text = str(_plugin.getStatus())
