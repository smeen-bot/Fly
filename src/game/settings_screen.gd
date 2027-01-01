class_name SettingsScreen
extends Control
## Changes the Settings, and lists the keys. The menu shows it.

signal closed

const ROW_HEIGHT := 38.0
const LINE := Color(0.427, 1.0, 0.561, 0.28)

var _rows: Array[Control] = []

@onready var _list: VBoxContainer = %Rows


func _ready() -> void:
	%Back.pressed.connect(close)
	for column in Sortie.CONTROLS:
		for key: String in column:
			_add_key(key, column[key])


func open() -> void:
	for row in _rows:
		row.free()
	_rows.clear()
	_add_heading("Sound")
	_add_slider("Master volume", "master")
	_add_slider("Engine", "engine")
	_add_slider("Weapons", "weapons")
	_add_switch("Radio calls", Settings.values.radio, _set_to.bind("radio"))
	_add_heading("Picture")
	_add_switch("Full screen", Settings.values.full_screen, _set_to.bind("full_screen"))
	_add_choice("Clouds", ["Low", "Medium", "High"], "clouds")
	_add_slider("Field of view", "fov")
	_add_heading("Flying")
	_add_slider("Mouse speed", "mouse")
	_add_switch("Invert mouse", Settings.values.invert, _set_to.bind("invert"))
	_add_switch("Fortun valley enemies", FortunValley.with_enemies, func(on: bool) -> void: FortunValley.with_enemies = on)
	show()
	%Back.grab_focus()


func close() -> void:
	if not Settings.write():
		push_warning("Could not write %s" % Settings.file)
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _set_to(value: Variant, key: String) -> void:
	Settings.values[key] = value
	Settings.apply()


func _add_heading(title: String) -> void:
	var label := Label.new()
	label.text = title
	var line := ColorRect.new()
	line.color = Hud.INK
	line.custom_minimum_size.y = 2.0
	for row: Control in [label, line]:
		_list.add_child(row)
		_rows.append(row)


func _add_row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = ROW_HEIGHT
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 20)
	row.add_child(label)
	_list.add_child(row)
	_rows.append(row)
	return row


func _add_slider(title: String, key: String) -> void:
	var row := _add_row(title)
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 184.0
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.min_value = Settings.RANGES[key].x
	slider.max_value = Settings.RANGES[key].y
	slider.value = Settings.values[key]
	var number := Label.new()
	number.custom_minimum_size.x = 48.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.text = "%d" % slider.value
	slider.value_changed.connect(func(value: float) -> void:
		number.text = "%d" % value
		_set_to(value, key))
	row.add_child(slider)
	row.add_child(number)


func _add_switch(title: String, on: bool, changed: Callable) -> void:
	var button := _box("On" if on else "Off", on)
	button.toggled.connect(func(now: bool) -> void:
		button.text = "On" if now else "Off"
		changed.call(now))
	_add_row(title).add_child(button)


func _add_choice(title: String, names: Array[String], key: String) -> void:
	var row := _add_row(title)
	var group := ButtonGroup.new()
	for i in names.size():
		var button := _box(names[i], Settings.values[key] == i)
		button.button_group = group
		button.pressed.connect(_set_to.bind(i, key))
		row.add_child(button)


func _box(text: String, on: bool) -> Button:
	var button := Button.new()
	button.theme_type_variation = "SmallBox"
	button.text = text
	button.toggle_mode = true
	button.button_pressed = on
	button.custom_minimum_size.x = 62.0
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	return button


func _add_key(key: String, meaning: String) -> void:
	var row := HBoxContainer.new()
	for text: String in [key, meaning]:
		var label := Label.new()
		label.text = text
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.size_flags_stretch_ratio = 0.62 if text == key else 1.0
		label.add_theme_font_size_override("font_size", 17)
		row.add_child(label)
	%List.add_child(row)
	var line := ColorRect.new()
	line.color = LINE
	line.custom_minimum_size.y = 1.0
	%List.add_child(line)
