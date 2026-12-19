extends Control
## ဆက်တင် ပြတင်းပေါက် (app အတွင်း overlay card): အသိပေးချက်၊ UI အရွယ်အစား၊ သိမ်းဆည်းမှု

const AppTheme := preload("res://scripts/app_theme.gd")
const Categories := preload("res://scripts/categories.gd")
const Favorites := preload("res://scripts/favorites.gd")
const Notifier := preload("res://scripts/notifier.gd")
const Settings := preload("res://scripts/settings.gd")
const Tap := preload("res://scripts/tap.gd")
const BodyTranslator := preload("res://scripts/body_translator.gd")
const CloudflareSection := preload("res://scripts/cloudflare_section.gd")
const ImageExtraSection := preload("res://scripts/image_extra_section.gd")

signal closed

var _plugin: Object = Notifier.get_plugin()
var _switch := CheckButton.new()
var _status := Label.new()
var _cleanup_note := Label.new()
var _key_edit := LineEdit.new()
var _key_status := Label.new()
var _scale_buttons: Array[Button] = []
var _cat_panels := {}  # id -> [PanelContainer, Label]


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
	var view := get_viewport_rect().size
	card.custom_minimum_size.x = minf(view.x - 72.0, 640.0)
	center.add_child(card)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 16)
	card.add_child(outer)

	outer.add_child(_title("ဆက်တင်"))

	# အကြောင်းအရာများ ရှည်နိုင်သဖြင့် scroll ထဲထည့် (မျက်နှာပြင်၏ ၆၅% အထိ)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = view.y * 0.62
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	outer.add_child(scroll)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 22)
	scroll.add_child(box)

	box.add_child(_section("သတင်းအသစ် အသိပေးချက်", _notify_section()))
	box.add_child(_section("စာအပြည့်အစုံ ဘာသာပြန်ခြင်း (Gemini)", _key_section()))
	box.add_child(_section("Social Media ပုံပြုလုပ်ခြင်း (Cloudflare)", CloudflareSection.new()))
	box.add_child(_section("အရန် အခမဲ့ ပုံထုတ်ခြင်း", ImageExtraSection.new()))
	box.add_child(_section("စာလုံးအရွယ်အစား", _scale_section()))
	box.add_child(_section("သိမ်းဆည်းမှု", _storage_section()))
	_let_scroll_through(box)

	var close_button := Button.new()
	close_button.text = "ပိတ်မည်"
	close_button.custom_minimum_size.y = 60
	close_button.pressed.connect(close)
	outer.add_child(close_button)


func close() -> void:
	closed.emit()
	queue_free()


func _card_style() -> StyleBoxFlat:
	var sb := AppTheme.box(AppTheme.CARD, 32, 32, 30)
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 28
	sb.shadow_offset = Vector2(0, 8)
	return sb


# ---------------------------------------------------------------- အပိုင်းများ

func _notify_section() -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	if _plugin == null:
		col.add_child(_wrapped("ဤ build တွင် Android notification plugin မပါပါ။ GitHub Actions ဖြင့် build လုပ်ထားသော APK တွင်သာ အလုပ်လုပ်ပါသည်။", &"MutedLabel"))
		return col

	# ဖွင့်/ပိတ် switch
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
	col.add_child(row)

	# category ရွေးချယ်မှု (ဘာမှမရွေးထားလျှင် အားလုံး)
	col.add_child(_wrapped("အသိပေးလိုသော အမျိုးအစား (မရွေးလျှင် အားလုံး)", &"MutedLabel"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	for id in Settings.NOTIFY_CATEGORIES:
		var panel := PanelContainer.new()
		var label := Label.new()
		label.text = Categories.label(id)
		label.theme_type_variation = &"ChipLabel"
		label.add_theme_font_size_override("font_size", 18)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(label)
		Tap.attach(panel, _toggle_category.bind(id))
		flow.add_child(panel)
		_cat_panels[id] = [panel, label]
	col.add_child(flow)
	_restyle_categories()

	var test := Button.new()
	test.text = "စမ်းသပ် notification ပို့မည်"
	test.theme_type_variation = &"PrimaryButton"
	test.custom_minimum_size.y = 64
	test.pressed.connect(func() -> void:
		_plugin.testNotify()
		_refresh()
	)
	col.add_child(test)

	var panel := PanelContainer.new()
	panel.theme_type_variation = &"NoteBox"
	_status.theme_type_variation = &"MutedLabel"
	_status.add_theme_font_size_override("font_size", 16)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_status)
	col.add_child(panel)
	_refresh()
	return col


func _key_section() -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	if _plugin == null:
		col.add_child(_wrapped("ဤ build တွင် မရနိုင်ပါ။ APK တွင်သာ အလုပ်လုပ်ပါသည်။", &"MutedLabel"))
		return col
	col.add_child(_wrapped("သတင်းကို ဖွင့်ကြည့်သည့်အခါ စာအပြည့်အစုံကို ဖုန်းကနေ တိုက်ရိုက် ဘာသာပြန်ရန် Google AI Studio မှ Gemini API key ထည့်ပါ။ Key ကို ဖုန်း၏ Android Keystore (AES-256 encrypt) ဖြင့်သာ သိမ်းပြီး ဖုန်းပြင်ပသို့ မထွက်ပါ။", &"MutedLabel"))
	_key_status.theme_type_variation = &"MutedLabel"
	_key_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_key_status)
	_key_edit.secret = true
	_key_edit.placeholder_text = "Gemini API key ကို ဒီမှာ paste လုပ်ပါ"
	_key_edit.custom_minimum_size.y = 64
	col.add_child(_key_edit)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var save := Button.new()
	save.text = "သိမ်းမည်"
	save.theme_type_variation = &"PrimaryButton"
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_key)
	row.add_child(save)
	var test := Button.new()
	test.text = "စမ်းသပ်မည်"
	test.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test.pressed.connect(_test_key)
	row.add_child(test)
	var del := Button.new()
	del.text = "ဖျက်မည်"
	del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del.pressed.connect(func() -> void:
		_plugin.clearApiKey()
		_key_edit.text = ""
		_update_key_status("Key ကို ဖျက်ပြီးပါပြီ။")
	)
	row.add_child(del)
	col.add_child(row)
	_update_key_status("")
	return col


func _update_key_status(extra: String) -> void:
	var s := "Key: သိမ်းထားသည် ✓" if _plugin.hasApiKey() else "Key: မရှိသေးပါ"
	_key_status.text = s if extra.is_empty() else s + "\n" + extra


func _save_key() -> void:
	var k := _key_edit.text.strip_edges()
	if k.is_empty():
		_update_key_status("Key ကို အရင်ရိုက်ထည့်ပါ။")
		return
	if _plugin.saveApiKey(k):
		_key_edit.text = ""
		_update_key_status("Encrypt လုပ်ပြီး သိမ်းပြီးပါပြီ။ \"စမ်းသပ်မည်\" ဖြင့် စစ်ကြည့်ပါ။")
	else:
		_update_key_status("သိမ်း၍မရပါ။")


func _test_key() -> void:
	_update_key_status("Gemini သို့ ချိတ်ဆက်စမ်းနေသည်…")
	var t := BodyTranslator.new()
	add_child(t)
	t.ping(func(res: Dictionary) -> void:
		t.queue_free()
		if res["ok"]:
			_update_key_status("အောင်မြင်သည် ✓ (model: %s)" % str(res.get("model", "")))
			return
		var msgs := {
			"nokey": "Key မရှိသေးပါ။",
			"badkey": "Key မမှန်ပါ။ ပြန်ထည့်ပါ။",
			"region": "ဤနေရာမှ Gemini ကို တိုက်ရိုက် မသုံးနိုင်ပါ။ VPN ဖွင့်ပြီး ထပ်စမ်းပါ။",
			"net": "ချိတ်ဆက်မရပါ။ မြန်မာမှ တိုက်ရိုက်မရလျှင် VPN ဖွင့်ပြီး ထပ်စမ်းပါ။",
			"quota": "Key မှန်သော်လည်း quota ပြည့်နေ / server အလုပ်များနေသည်။ ခဏနောက်မှ ထပ်စမ်းပါ။",
		}
		_update_key_status(str(msgs.get(res["reason"], "မအောင်မြင်ပါ: " + str(res.get("detail", ""))))))


func _scale_section() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for i in Settings.SCALES.size():
		var b := Button.new()
		b.text = Settings.SCALE_LABELS[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_scale.bind(i))
		row.add_child(b)
		_scale_buttons.append(b)
	_restyle_scale()
	return row


func _storage_section() -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.add_child(_wrapped(
		"သိမ်းထားသော သတင်း (★) %s ပုဒ်" % preload("res://scripts/fmt.gd").digits(Favorites.all().size()), &"MutedLabel"
	))
	var clear := Button.new()
	clear.text = "သတင်းဖိုင် cache ရှင်းမည်"
	clear.pressed.connect(_clear_cache)
	col.add_child(clear)
	_cleanup_note.theme_type_variation = &"MutedLabel"
	_cleanup_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_cleanup_note)
	return col


# ---------------------------------------------------------------- လုပ်ဆောင်ချက်

func _toggle_category(id: String) -> void:
	var cats: Array = Settings.get_notify_categories()
	if cats.has(id):
		cats.erase(id)
	else:
		cats.append(id)
	Settings.set_notify_categories(cats)
	Notifier.push_categories()
	_restyle_categories()


func _restyle_categories() -> void:
	var cats: Array = Settings.get_notify_categories()
	for id: String in _cat_panels:
		var on := cats.has(id)
		var color := Categories.color(id)
		_cat_panels[id][0].add_theme_stylebox_override("panel", AppTheme.box(color if on else Color(color, 0.12), 24, 20, 8))
		_cat_panels[id][1].add_theme_color_override("font_color", Color.WHITE if on else color)


func _set_scale(i: int) -> void:
	Settings.set_scale_index(i)
	get_window().content_scale_factor = Settings.SCALES[i]
	_restyle_scale()


func _restyle_scale() -> void:
	var current := Settings.get_scale_index()
	for i in _scale_buttons.size():
		_scale_buttons[i].theme_type_variation = &"PrimaryButton" if i == current else &""


## cache ဖိုင်များ (စာအပြည့်အစုံ၊ သတင်းစာရင်း၊ ဈေးကွက်) ကိုသာ ဖျက်သည်။ ★ သိမ်းထားသည်များကို မထိပါ။
func _clear_cache() -> void:
	var removed := 0
	for dir_path in ["user://bodies"]:
		var dir := DirAccess.open(dir_path)
		if dir != null:
			for f in dir.get_files():
				dir.remove(f)
				removed += 1
	for path in ["user://news_cache.json", "user://market_cache.json"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
			removed += 1
	_cleanup_note.text = "ဖိုင် %s ခု ရှင်းပြီးပါပြီ" % preload("res://scripts/fmt.gd").digits(removed)


func _refresh() -> void:
	_status.text = str(_plugin.getStatus())


# ---------------------------------------------------------------- UI လက်ကူများ

func _title(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"TitleLabel"
	return label


func _section(title: String, content: Control) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	var heading := Label.new()
	heading.text = title
	heading.theme_type_variation = &"ChipLabel"
	heading.add_theme_color_override("font_color", AppTheme.ACCENT)
	heading.add_theme_font_size_override("font_size", 19)
	col.add_child(heading)
	col.add_child(content)
	return col


func _wrapped(text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	if variation != &"":
		label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## ScrollContainer ထဲ Panel/Separator တို့က ဆွဲ scroll ကို မကာစေရန်
func _let_scroll_through(node: Node) -> void:
	for child in node.get_children():
		if child is Control and (child as Control).mouse_filter == Control.MOUSE_FILTER_STOP and not (child is BaseButton):
			(child as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		_let_scroll_through(child)
