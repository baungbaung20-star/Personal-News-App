extends Control
## "N4M2" (News For Myanmar) logo: pixel စာလုံးများ၊ pixel တစ်ခုစီကို category အရောင်ဖြင့် ဆေးထားသည်။
## app icon (icons/) ကိုလည်း ဤပုံစံအတိုင်း ထုတ်ထားသည်။

const Categories := preload("res://scripts/categories.gd")

const WORD := "N4M2"
const COLS := 5
const ROWS := 7
const GAP := 1  ## စာလုံးကြားက pixel ကွက်လပ်

## 5x7 pixel စာလုံးပုံများ ("#" = pixel)
const GLYPHS := {
	"N": ["#...#", "##..#", "#.#.#", "#.#.#", "#..##", "#...#", "#...#"],
	"4": ["..##.", ".#.#.", "#..#.", "#####", "...#.", "...#.", "...#."],
	"M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
	"2": [".###.", "#...#", "....#", "..##.", ".#...", "#....", "#####"],
}
const COLOR_IDS: Array[String] = ["world", "tech", "science", "sport", "business", "markets"]

@export var pixel := 7.0


func _ready() -> void:
	var cells := WORD.length() * (COLS + GAP) - GAP
	custom_minimum_size = Vector2(cells, ROWS) * pixel


static func pixel_color(glyph_index: int, col: int, row: int) -> Color:
	return Categories.color(COLOR_IDS[(col * 7 + row * 3 + glyph_index * 5) % COLOR_IDS.size()])


func _draw() -> void:
	for gi in WORD.length():
		var rows: Array = GLYPHS[WORD[gi]]
		for row in ROWS:
			for col in COLS:
				if (rows[row] as String)[col] == "#":
					var x := (gi * (COLS + GAP) + col) * pixel
					draw_rect(Rect2(x, row * pixel, pixel, pixel), pixel_color(gi, col, row))
