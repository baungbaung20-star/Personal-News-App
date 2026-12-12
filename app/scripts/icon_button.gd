extends Panel
## ပုံ icon ခလုတ် (Home / ကြယ် / Refresh / Gear)။ ပုံကို code ဖြင့် ရေးဆွဲထား၍ font မလို။

const AppTheme := preload("res://scripts/app_theme.gd")
const Tap := preload("res://scripts/tap.gd")

enum Kind { HOME, STAR, REFRESH, GEAR }

const SIZE := 56.0

var kind: Kind = Kind.HOME
var active := false : set = _set_active
var disabled := false : set = _set_disabled
var _on_tap: Callable
var _glyph  # Glyph (untyped: subclass property)


func setup(k: Kind, on_tap: Callable) -> void:
	kind = k
	_on_tap = on_tap
	custom_minimum_size = Vector2(SIZE, SIZE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_glyph = Glyph.new()
	_glyph.owner_button = self
	_glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glyph)
	Tap.attach(self, func() -> void:
		if not disabled:
			_on_tap.call()
	)
	_restyle()


func _set_active(v: bool) -> void:
	active = v
	_restyle()


func _set_disabled(v: bool) -> void:
	disabled = v
	_restyle()


func ink() -> Color:
	var c := Color.WHITE if active else AppTheme.INK
	return c if not disabled else Color(c, 0.35)


func _restyle() -> void:
	if _glyph == null:
		return
	add_theme_stylebox_override("panel", AppTheme.box(AppTheme.INK if active else AppTheme.SOFT, 18, 0, 0))
	_glyph.queue_redraw()


class Glyph extends Control:
	var owner_button  # IconButton

	func _draw() -> void:
		if owner_button == null:
			return
		var c := size / 2.0
		var r := minf(size.x, size.y) * 0.30
		var col: Color = owner_button.ink()
		match owner_button.kind:
			0: _home(c, r, col)
			1: _star(c, r * 1.12, col, owner_button.active)
			2: _refresh(c, r, col)
			3: _gear(c, r, col)

	func _home(c: Vector2, r: float, col: Color) -> void:
		# ခေါင်မိုး (တြိဂံ) + နံရံ + တံခါး
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 1.15), c + Vector2(-r * 1.2, -r * 0.1), c + Vector2(r * 1.2, -r * 0.1)]), col)
		draw_rect(Rect2(c + Vector2(-r * 0.85, -r * 0.15), Vector2(r * 1.7, r * 1.25)), col)
		var door := owner_button.get_theme_stylebox("panel") as StyleBoxFlat
		draw_rect(Rect2(c + Vector2(-r * 0.25, r * 0.35), Vector2(r * 0.5, r * 0.75)), door.bg_color)

	func _star(c: Vector2, r: float, col: Color, filled: bool) -> void:
		var pts := PackedVector2Array()
		for i in 10:
			var a := -PI / 2.0 + i * PI / 5.0
			var rr := r if i % 2 == 0 else r * 0.45
			pts.append(c + Vector2(cos(a), sin(a)) * rr)
		if filled:
			draw_colored_polygon(pts, col)
		else:
			pts.append(pts[0])
			draw_polyline(pts, col, 3.0, true)

	func _refresh(c: Vector2, r: float, col: Color) -> void:
		var a0 := -PI * 0.15
		var a1 := PI * 1.55
		draw_arc(c, r, a0, a1, 40, col, 4.0, true)
		# မြှားဦး
		var tip := c + Vector2(cos(a1), sin(a1)) * r
		var dir := Vector2(-sin(a1), cos(a1))  # လှည့်သည့် ဦးတည်ရာ
		var out := Vector2(cos(a1), sin(a1))
		draw_colored_polygon(PackedVector2Array([tip + dir * r * 0.55, tip + out * r * 0.45, tip - out * r * 0.45]), col)

	func _gear(c: Vector2, r: float, col: Color) -> void:
		draw_arc(c, r * 0.72, 0.0, TAU, 32, col, r * 0.38, true)
		for i in 8:
			draw_set_transform(c, i * TAU / 8.0, Vector2.ONE)
			draw_rect(Rect2(Vector2(-r * 0.2, -r * 1.12), Vector2(r * 0.4, r * 0.45)), col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
