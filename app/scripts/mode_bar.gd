extends HBoxContainer
## UpToDate / Upcoming / Favourites ကို ရွေးသော အပေါ်ဆုံး ခလုတ်သုံးခု (segmented)

const AppTheme := preload("res://scripts/app_theme.gd")
const Tap := preload("res://scripts/tap.gd")

signal selected(mode: String)

const MODES := [
	["latest", "UpToDate"],
	["upcoming", "Upcoming"],
	["favs", "★ Favourites"],
]

var current := "latest"
var _tabs := {}  # id -> [PanelContainer, Label]


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	for m: Array in MODES:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var label := Label.new()
		label.text = m[1]
		label.theme_type_variation = &"ChipLabel"
		label.add_theme_font_size_override("font_size", 18)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(label)
		Tap.attach(panel, select.bind(m[0]))
		add_child(panel)
		_tabs[m[0]] = [panel, label]
	_restyle()


func select(mode: String) -> void:
	if mode == current:
		return
	current = mode
	_restyle()
	selected.emit(mode)


func _restyle() -> void:
	for id: String in _tabs:
		var on := id == current
		_tabs[id][0].add_theme_stylebox_override(
			"panel", AppTheme.box(AppTheme.INK if on else AppTheme.SOFT, 22, 12, 10)
		)
		_tabs[id][1].add_theme_color_override("font_color", Color.WHITE if on else AppTheme.INK)
