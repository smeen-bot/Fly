class_name MessagePanel
extends CenterContainer
## A title, some text and buttons in the middle of the screen. Hidden until open().

## Seconds the buttons ignore a player still pressing fire or launch.
const GUARD := 0.5
const WIDTH := 620.0
const TABLE_TYPE := 17

var _box: PanelContainer


## Shows the panel. choices maps each button's text to what it does. Each of lists is a column of names and what they mean.
func open(title: String, text: String, choices: Dictionary[String, Callable], lists: Array[Dictionary] = []) -> void:
	if _box != null:
		_box.queue_free()
	_box = PanelContainer.new()
	add_child(_box)
	var rows := VBoxContainer.new()
	rows.custom_minimum_size.x = WIDTH
	rows.add_theme_constant_override("separation", 18)
	_box.add_child(rows)
	var heading := Label.new()
	heading.text = title
	heading.theme_type_variation = "Heading"
	rows.add_child(heading)
	if text != "":
		var body := Label.new()
		body.text = text
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(body)
	if not lists.is_empty():
		var columns := HBoxContainer.new()
		columns.add_theme_constant_override("separation", 56)
		rows.add_child(columns)
		for list in lists:
			columns.add_child(_table(list))
	var buttons: Array[Button] = []
	for choice in choices:
		var button := Button.new()
		button.text = choice
		button.disabled = true
		button.pressed.connect(choices[choice])
		button.mouse_entered.connect(button.grab_focus) # so that only one is lit
		rows.add_child(button)
		buttons.append(button)
	show()
	var guard := create_tween()
	guard.tween_interval(GUARD)
	guard.tween_callback(func() -> void:
		for button in buttons:
			if is_instance_valid(button):
				button.disabled = false
		if is_instance_valid(buttons[0]):
			var under := buttons.filter(func(button: Button) -> bool: return button.is_hovered())
			(buttons[0] if under.is_empty() else under[0]).grab_focus())


func _table(list: Dictionary) -> GridContainer:
	var table := GridContainer.new()
	table.columns = 2
	table.add_theme_constant_override("h_separation", 24)
	table.add_theme_constant_override("v_separation", 8)
	for entry: String in list:
		var name_label := Label.new()
		name_label.text = entry
		name_label.modulate.a = 0.7
		name_label.add_theme_font_size_override("font_size", TABLE_TYPE)
		table.add_child(name_label)
		var meaning := Label.new()
		meaning.text = list[entry]
		meaning.add_theme_font_size_override("font_size", TABLE_TYPE)
		table.add_child(meaning)
	return table
