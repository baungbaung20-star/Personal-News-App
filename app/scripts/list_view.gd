extends ScrollContainer
## သတင်းကတ်များ စာရင်း (အမျိုးအစားအလိုက် စစ်ထုတ်ပြီး ပြသည်)

const Fmt := preload("res://scripts/fmt.gd")
const AppTheme := preload("res://scripts/app_theme.gd")
const Tap := preload("res://scripts/tap.gd")

signal article_selected(article: Dictionary)

var _cards := VBoxContainer.new()


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("separation", 16)
	add_child(_cards)


## ပေးထားသော သတင်းများကို ကတ်အဖြစ် ပြသည် (စစ်ထုတ်/စာမျက်နှာခွဲခြင်းကို home_view မှ လုပ်သည်)။
func show_articles(articles: Array) -> void:
	for child in _cards.get_children():
		child.queue_free()
	for article: Dictionary in articles:
		_cards.add_child(_make_card(article))
	if articles.is_empty():
		var empty := Label.new()
		empty.text = "ဤအမျိုးအစားတွင် သတင်း မရှိသေးပါ"
		empty.theme_type_variation = &"MutedLabel"
		_cards.add_child(empty)
	scroll_vertical = 0


func _make_card(article: Dictionary) -> Control:
	var category := str(article.get("category", "world"))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", AppTheme.card_style(category))
	Tap.attach(card, article_selected.emit.bind(article))

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	top.add_child(AppTheme.make_chip(category))
	var meta := _label(
		"%s · %s" % [article.get("source", ""), Fmt.relative_time(str(article.get("published", "")))],
		&"MutedLabel", Control.SIZE_SHRINK_CENTER
	)
	meta.autowrap_mode = TextServer.AUTOWRAP_OFF  # HBox ထဲတွင် autowrap သုံးလျှင် စာကြောင်းလိုက် ဒေါင်လိုက်ကျသွားသည်
	meta.clip_text = true
	meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(meta)

	box.add_child(_label(str(article.get("title_my", "")), &"TitleLabel"))

	var summary_text := str(article.get("summary_my", ""))
	if not summary_text.is_empty():
		var summary := _label(summary_text, &"SummaryLabel")
		summary.max_lines_visible = 3
		box.add_child(summary)
	return card


func _label(text: String, variation: StringName, v_flags := Control.SIZE_FILL) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.size_flags_vertical = v_flags
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
