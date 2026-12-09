extends HBoxContainer
## စာမျက်နှာခွဲ ခလုတ်များ: ‹ 1 2 3 4 5 ›

const AppTheme := preload("res://scripts/app_theme.gd")

signal page_selected(page: int)  # 0 မှစ

const WINDOW := 5  ## တစ်ကြိမ်တွင် ပြမည့် နံပါတ်ခလုတ် အရေအတွက်


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 8)


## page: လက်ရှိ (0 မှစ)၊ count: စာမျက်နှာစုစုပေါင်း။ ၁ မျက်နှာထက်မပိုလျှင် ဖျောက်သည်။
func setup(page: int, count: int) -> void:
	for child in get_children():
		child.queue_free()
	visible = count > 1
	if count <= 1:
		return
	_add("‹", page - 1, false, page > 0)
	var first := clampi(page - WINDOW / 2, 0, maxi(count - WINDOW, 0))
	for i in range(first, mini(first + WINDOW, count)):
		_add(str(i + 1), i, i == page, true)
	_add("›", page + 1, false, page < count - 1)


func _add(text: String, target: int, current: bool, enabled: bool) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(60, 56)
	b.disabled = not enabled
	if current:
		b.theme_type_variation = &"PrimaryButton"
	b.pressed.connect(func() -> void: page_selected.emit(target))
	add_child(b)
