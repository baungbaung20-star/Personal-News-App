extends ScrollContainer
## ဈေးကွက်စာမျက်နှာ: ငွေလဲလှယ်နှုန်း၊ ရွှေ/ငွေ/သတ္ထု၊ crypto

const Fmt := preload("res://scripts/fmt.gd")
const AppTheme := preload("res://scripts/app_theme.gd")

## အုပ်စုတစ်ခုချင်း၏ အရောင်
const GROUP_COLORS := {
	"fx": Color("0284c7"),
	"gold": Color("ca8a04"),
	"crypto": Color("ea580c"),
}

var _box := VBoxContainer.new()


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 18)
	add_child(_box)


func show_message(text: String) -> void:
	_clear()
	_box.add_child(_text(text, &"MutedLabel"))


## Panel/Separator များသည် မူလအတိုင်း အဖြစ်အပျက်ကို ကိုင်ထားသဖြင့် ဆွဲ scroll မရခြင်းကို ကာကွယ်ရန်
## ဘောင်ထဲက Control အားလုံးကို PASS လုပ်ပေးသည် (Label များ IGNORE အတိုင်းထား)။
func _let_scroll_through(node: Node) -> void:
	for child in node.get_children():
		if child is Control and (child as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		_let_scroll_through(child)


func show_market(data: Dictionary) -> void:
	_clear()
	for group: Dictionary in data.get("groups", []):
		_box.add_child(_make_group(group))
	var note := str(data.get("note", ""))
	if not note.is_empty():
		var panel := PanelContainer.new()
		panel.theme_type_variation = &"NoteBox"
		panel.add_child(_text(note, &"MutedLabel"))
		_box.add_child(panel)
	_let_scroll_through(_box)


func _clear() -> void:
	for child in _box.get_children():
		child.queue_free()


func _make_group(group: Dictionary) -> Control:
	var color: Color = GROUP_COLORS.get(str(group.get("id", "")), AppTheme.ACCENT)
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 8)

	var title := _text(str(group.get("title", "")), &"TitleLabel")
	title.add_theme_color_override("font_color", color)
	wrap.add_child(title)
	if group.get("stale", false) == true:
		wrap.add_child(_text("ယာယီ မရယူနိုင်၊ ယခင်ဈေးကို ပြထားသည်", &"MutedLabel"))

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", AppTheme.card_style_color(color))
	wrap.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	card.add_child(rows)

	var items: Array = group.get("items", [])
	for i in items.size():
		if i > 0:
			rows.add_child(HSeparator.new())
		rows.add_child(_make_row(items[i]))
	return wrap


func _make_row(item: Dictionary) -> Control:
	var row := HBoxContainer.new()
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_text(str(item.get("label", "")), &""))
	left.add_child(_text(str(item.get("symbol", "")), &"MutedLabel"))
	row.add_child(left)

	var right := VBoxContainer.new()
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var price := _text(
		"%s %s" % [Fmt.number(float(item.get("value", 0)), int(item.get("decimals", 2))), item.get("unit", "")],
		&"TitleLabel", false
	)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(price)

	var change: Variant = item.get("change_pct")
	if typeof(change) == TYPE_FLOAT or typeof(change) == TYPE_INT:
		var pct := float(change)
		var chg := _text(
			"%s %s%%" % ["▲" if pct >= 0 else "▼", Fmt.number(pct, 2)], &"MutedLabel", false
		)
		chg.add_theme_color_override("font_color", AppTheme.UP if pct >= 0 else AppTheme.DOWN)
		chg.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		right.add_child(chg)
	row.add_child(right)
	return row


## wrap=false: HBox ထဲ ဘယ်/ညာတွင် ထားသော စာများ (autowrap သုံးလျှင် ဒေါင်လိုက်ကျသွားသည်)
func _text(text: String, variation: StringName, wrap := true) -> Label:
	var label := Label.new()
	label.text = text
	if variation != &"":
		label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return label
