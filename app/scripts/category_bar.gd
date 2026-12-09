extends ScrollContainer
## အပေါ်ဆုံး Menu: အရောင်ခွဲထားသော category tab များ (ဘေးသို့ ချောချော ဆွဲ scroll လုပ်နိုင်)

const AppTheme := preload("res://scripts/app_theme.gd")
const Categories := preload("res://scripts/categories.gd")
const Tap := preload("res://scripts/tap.gd")

signal selected(category: String)

var current := Categories.ALL
var _tabs := {}  # id -> [PanelContainer, Label]


func _ready() -> void:
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	custom_minimum_size.y = 64

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	for id in Categories.ORDER:
		# Button သည် ဆွဲလျှင် scroll မလုပ်ဘဲ နှိပ်ခံရသဖြင့် Panel + tap စစ်ခြင်း သုံးသည်။
		var panel := PanelContainer.new()
		var label := Label.new()
		label.text = Categories.label(id)
		label.theme_type_variation = &"ChipLabel"
		label.add_theme_font_size_override("font_size", 19)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(label)
		Tap.attach(panel, select.bind(id))
		row.add_child(panel)
		_tabs[id] = [panel, label]
	_restyle()


func select(id: String) -> void:
	if id == current:
		return
	current = id
	_restyle()
	selected.emit(id)


func _restyle() -> void:
	for id: String in _tabs:
		AppTheme.style_tab(_tabs[id][0], _tabs[id][1], id, id == current)
