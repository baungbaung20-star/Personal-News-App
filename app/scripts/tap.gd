extends RefCounted
## ScrollContainer ထဲမှ Control များကို "ဆွဲ scroll" နှင့် "နှိပ်" ခွဲပေးသည်။

## ဒီအကွာအဝေး (pixel) ထက် ပိုမလှုပ်ရင် "နှိပ်လိုက်သည်" ဟု သတ်မှတ်သည်။
const MAX_MOVE := 16.0


static func attach(control: Control, on_tap: Callable) -> void:
	# PASS: ဘေးပတ်လည် ScrollContainer ကိုလည်း အဖြစ်အပျက်ရောက်စေ၍ ဆွဲ scroll လုပ်လို့ရသည်။
	control.mouse_filter = Control.MOUSE_FILTER_PASS
	control.gui_input.connect(
		func(event: InputEvent) -> void:
			if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
				return
			if event.pressed:
				control.set_meta("press_pos", event.global_position)
				return
			var start: Vector2 = control.get_meta("press_pos", Vector2.INF)
			if start != Vector2.INF and start.distance_to(event.global_position) < MAX_MOVE:
				on_tap.call()
	)
