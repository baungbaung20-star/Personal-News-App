extends RefCounted
## Android native plugin "MMNewsNotify" (android_plugin/) ၏ GDScript ဘက်ခြမ်း။
## Plugin မပါသော build (Godot editor, ကွန်ပျူတာ) တွင် null ပြန်ပြီး notification ကို ကျော်သည်။

const Settings := preload("res://scripts/settings.gd")

const PLUGIN_NAME := "MMNewsNotify"


static func get_plugin() -> Object:
	if OS.get_name() != "Android" or not Engine.has_singleton(PLUGIN_NAME):
		return null
	return Engine.get_singleton(PLUGIN_NAME)


## App စဖွင့်တိုင်း: ဖွင့်ထားသည်ဆိုလျှင် permission စစ်ပြီး alarm ကို ပြန်ချိန်သည်။
static func start() -> void:
	var plugin := get_plugin()
	if plugin == null:
		return
	push_categories()
	if plugin.isEnabled():
		plugin.setEnabled(true)


## ရွေးထားသော category များကို plugin (နောက်ကွယ်စစ်ဆေးသူ) သို့ ပို့သည်။ ဗလာ = အားလုံး။
static func push_categories() -> void:
	var plugin := get_plugin()
	if plugin != null:
		plugin.setCategories(",".join(PackedStringArray(Settings.get_notify_categories())))
