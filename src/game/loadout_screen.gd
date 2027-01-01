class_name LoadoutScreen
extends Control
## Chooses what hangs on each pylon and keeps the player's loadouts. The menu shows the jet behind it. The rules are in Loadout.

## The current loadout is another one now.
signal changed
signal closed

## The row of pylons, as seen from behind the jet, and what each is called.
const ROW: Dictionary[String, String] = {"TipLeft": "Left wingtip", "OuterLeft": "Left outer", "MiddleLeft": "Left middle", "InnerLeft": "Left inner",
		"Centre": "Centreline", "Pod": "Intake", "InnerRight": "Right inner", "MiddleRight": "Right middle", "OuterRight": "Right outer", "TipRight": "Right wingtip"}
const NAME_LENGTH := 24
const PIN := 22.0

var _slot := "MiddleLeft"
var _slots: Dictionary[String, Button] = {}
## The square on each pylon of the jet.
var _pins: Dictionary[String, Button] = {}

@onready var _stores: VBoxContainer = %Stores
@onready var _mine: VBoxContainer = %Mine
@onready var _name: LineEdit = %Name
@onready var _note: Label = %Note


func _ready() -> void:
	for slot in ROW:
		var button := _button("", _pick_slot.bind(slot))
		button.theme_type_variation = "SmallBox"
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0.0, 58.0)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.clip_text = true
		button.toggle_mode = true
		%Row.add_child(button)
		_slots[slot] = button
		var pin := _button("", _pick_slot.bind(slot))
		pin.theme_type_variation = "Pin"
		pin.toggle_mode = true
		pin.focus_mode = Control.FOCUS_NONE # the row has the same choices for the keyboard
		pin.tooltip_text = ROW[slot]
		pin.size = Vector2.ONE * PIN
		%Pins.add_child(pin)
		_pins[slot] = pin
	_name.max_length = NAME_LENGTH
	_name.text_changed.connect(func(_text: String) -> void: _name_save())
	_name.text_submitted.connect(func(_text: String) -> void: _save())
	%Save.pressed.connect(_save)
	%Flares.toggled.connect(_switch_flares)
	%Back.pressed.connect(close)


func open() -> void:
	show()
	_note.text = ""
	_refresh()
	_slots[_slot].grab_focus()


## Puts the square for a pylon where the jet has it on the screen.
func place_pin(slot: String, at: Vector2) -> void:
	_pins[slot].position = at - Vector2.ONE * PIN * 0.5


func close() -> void:
	_keep()
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _button(text: String, pressed: Callable) -> ScreenButton:
	var button := ScreenButton.new()
	button.theme_type_variation = "SmallButton"
	button.text = text
	if pressed.is_valid():
		button.pressed.connect(pressed)
	return button


func _pick_slot(slot: String) -> void:
	_slot = slot
	_refresh()


func _choose(store: String) -> void:
	_use(Loadout.changed(Loadout.current, _slot, store))


func _switch_flares(on: bool) -> void:
	_choose(Loadout.store_on(Loadout.current, _slot) + (Loadout.FLARES if on else ""))


func _use(choice: Dictionary) -> void:
	Loadout.current.assign(choice)
	changed.emit()
	_refresh()


func _refresh() -> void:
	var current := Loadout.current
	for slot in _slots:
		var title := Loadout.title(current, slot)
		_slots[slot].text = "%s\n%s" % [ROW[slot], title if title != "" else "Empty"]
		_slots[slot].set_pressed_no_signal(slot == _slot)
		_pins[slot].set_pressed_no_signal(slot == _slot)
	%Slot.text = ROW[_slot]
	_list_stores()
	var heavy := Loadout.weights(current)
	%Weight.text = "%d OF %d KG   LEFT %d   RIGHT %d" % [roundi(heavy.x + heavy.y + heavy.z), Loadout.MOST, roundi(heavy.x), roundi(heavy.z)]
	%Weight.tooltip_text = "At most %d kg under one wing, and %d kg between the two" % [Loadout.MOST_ASIDE, Loadout.MOST_UNEVEN]
	%Current.text = "LOADOUT: %s" % Loadout.current_name().to_upper()
	_list_mine()
	_name_save()


func _list_stores() -> void:
	var there := Loadout.store_on(Loadout.current, _slot)
	var flares := Loadout.has_flares(Loadout.current, _slot)
	%Flares.visible = Loadout.kind(_slot) == "Middle"
	%Flares.set_pressed_no_signal(flares)
	%Flares.disabled = not flares and not Loadout.can_have_flares(_slot, there)
	var focused := -1 # the list is made anew, and the keyboard must not lose its place in it
	for button in _stores.get_children():
		if button.has_focus():
			focused = button.get_index()
		_stores.remove_child(button)
		button.queue_free()
	for store: String in [""] + Loadout.fitting(_slot):
		var with := store + (Loadout.FLARES if flares and Loadout.can_have_flares(_slot, store) else "")
		var button := _button("Empty" if store == "" else Loadout.STORES[store].title as String, _choose.bind(with))
		if store != "":
			button.note = "%d kg" % roundi(Loadout.weight(store))
			button.beside = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART # a long reason must not widen the list
		button.toggle_mode = true
		button.button_pressed = store == there
		var problem := Loadout.problem(Loadout.changed(Loadout.current, _slot, with))
		if problem != "" and store != there:
			button.disabled = true
			button.text += "\n" + problem
		_stores.add_child(button)
	if focused >= 0 and focused < _stores.get_child_count():
		_stores.get_child(focused).grab_focus()


func _list_mine() -> void:
	for line in _mine.get_children():
		_mine.remove_child(line)
		line.queue_free()
	for all: Dictionary in [Loadout.BUILT_IN, Loadout.saved]:
		for title: String in all:
			var line := HBoxContainer.new()
			var load_it := _button(title, _load.bind(title, all[title]))
			load_it.size_flags_horizontal = SIZE_EXPAND_FILL
			load_it.alignment = HORIZONTAL_ALIGNMENT_LEFT
			load_it.clip_text = true
			load_it.toggle_mode = true
			load_it.button_pressed = all[title] == Loadout.current
			line.add_child(load_it)
			if all == Loadout.saved:
				var remove := _button("Delete", Callable())
				remove.pressed.connect(_delete.bind(title, remove))
				line.add_child(remove)
			_mine.add_child(line)


func _load(title: String, choice: Dictionary) -> void:
	_name.text = title if title not in Loadout.BUILT_IN else ""
	_note.text = ""
	_use(choice)


## The first press only asks.
func _delete(title: String, button: Button) -> void:
	if button.text == "Delete":
		button.text = "Sure?"
		return
	Loadout.saved.erase(title)
	_note.text = "Deleted %s" % title
	_keep()
	_refresh()


func _name_save() -> void:
	var title := _name.text.strip_edges()
	%Save.text = "Replace" if title in Loadout.saved else "Save"
	%Save.disabled = title == "" or title in Loadout.BUILT_IN


func _save() -> void:
	if %Save.disabled:
		return
	var title := _name.text.strip_edges()
	Loadout.saved[title] = Loadout.current.duplicate()
	_note.text = "Saved %s" % title
	_keep()
	_refresh()


## Writes everything to disk.
func _keep() -> void:
	if not Loadout.write():
		_note.text = "Could not write the loadouts to disk"
