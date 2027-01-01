extends GdUnitTestSuite
## Unit tests for what the F-16AM may carry where, and for keeping loadouts (src/combat/loadout.gd, src/game/loadout_screen.gd).

const F16 := preload("res://src/aircraft/f16am.tscn")
const FILE := "user://loadouts_test.json"

var _real_file := Loadout.file


func before_test() -> void:
	Loadout.file = FILE
	Loadout.saved.clear()
	Loadout.current = Loadout.AIR_TO_AIR.duplicate()


func after_test() -> void:
	for ending: String in ["", ".damaged", ".new"]:
		if FileAccess.file_exists(FILE + ending):
			DirAccess.remove_absolute(FILE + ending)
	Loadout.file = _real_file
	Loadout.saved.clear()
	Loadout.current = Loadout.AIR_TO_AIR.duplicate()


func _jet(choice: Dictionary) -> Aircraft:
	var jet: Aircraft = auto_free(F16.instantiate())
	jet.fit(Loadout.build(choice))
	jet.launch(Transform3D(Basis.IDENTITY, Vector3(30000.0, 1000.0, 0.0)), 200.0)
	add_child(jet)
	jet.set_physics_process(false)
	return jet


func test_the_loadouts_that_come_with_the_game_are_allowed() -> void:
	for title in Loadout.BUILT_IN:
		assert_str(Loadout.problem(Loadout.BUILT_IN[title])).is_empty()


func test_every_store_alone_is_allowed_where_it_fits_and_nowhere_else() -> void:
	for slot in Loadout.SLOTS:
		for store in Loadout.STORES:
			var fits: bool = Loadout.kind(slot) in Loadout.STORES[store].on
			var choice: Dictionary = Loadout.changed({}, slot, store) if fits else {slot: store}
			assert_bool(Loadout.problem(choice) == "").override_failure_message("%s on %s" % [store, slot]) \
					.is_equal(fits)


func test_every_store_hangs_and_weighs_what_the_list_says() -> void:
	for store in Loadout.STORES:
		var slot: String = Loadout.STORES[store].on[0]
		slot += "" if slot in Loadout.SLOTS else "Left"
		var choice := Loadout.changed({}, slot, store)
		var jet := _jet(choice)
		var heavy := Loadout.weights(choice)
		var pod := 202.0 if "Pod" in choice else 0.0 # the jet was tuned with it, so flight leaves it out
		assert_float(jet.model.load_mass + jet.model.external_fuel).is_equal_approx(heavy.x + heavy.y + heavy.z - pod, 0.5)
		assert_int(jet._carried().size()).is_equal(Loadout.count(store) if Loadout.STORES[store].has("spec") else 0)
		var full := jet._carried().size()
		jet.rearm()
		assert_int(jet._carried().size()).is_equal(full)
		jet.free()


func test_laser_bombs_bring_the_pod_and_cannot_be_flown_without() -> void:
	var choice := Loadout.changed({}, "InnerLeft", "gbu24")
	assert_str(choice.Pod).is_equal("sniper")
	assert_str(Loadout.problem(Loadout.changed(choice, "Pod", ""))).contains("targeting pod")
	assert_str(Loadout.problem(Loadout.changed({}, "InnerLeft", "gbu31"))).is_empty()


func test_wing_tanks_come_and_go_in_pairs() -> void:
	var choice := Loadout.changed({}, "InnerLeft", "tank370")
	assert_str(choice.InnerRight).is_equal("tank370")
	assert_str(Loadout.problem({"InnerLeft": "tank370"})).contains("pairs")
	choice = Loadout.changed(choice, "InnerRight", "gbu38")
	assert_bool(choice.has("InnerLeft")).is_false()


func test_three_mavericks_block_one_beside_them_on_the_same_side_only() -> void:
	assert_str(Loadout.problem({"MiddleLeft": "agm65d_x3", "InnerLeft": "agm65g"})).contains("block")
	assert_str(Loadout.problem({"MiddleLeft": "agm65d_x3", "InnerRight": "agm65d"})).is_empty()


func test_weight_limits() -> void:
	assert_str(Loadout.problem({"InnerLeft": "gbu24", "MiddleLeft": "gbu24", "Pod": "sniper"})).contains("heavier on one side")
	var heaviest := {"InnerLeft": "gbu24", "MiddleLeft": "gbu24", "InnerRight": "gbu24", "MiddleRight": "gbu24", "Pod": "sniper"}
	assert_str(Loadout.problem(heaviest)).is_empty()
	assert_str(Loadout.problem(Loadout.changed(heaviest, "Centre", "tank300"))).contains("Heavier than 5420")


func test_flare_pylon_goes_with_bombs_only_and_adds_flares() -> void:
	assert_str(Loadout.problem({"MiddleLeft": "mk84" + Loadout.FLARES})).is_empty()
	assert_str(Loadout.problem({"MiddleLeft": Loadout.FLARES})).is_empty()
	assert_str(Loadout.problem({"MiddleLeft": "aim9m" + Loadout.FLARES})).is_not_empty()
	assert_str(Loadout.problem({"InnerLeft": "mk84" + Loadout.FLARES})).is_not_empty()
	var jet := _jet({"MiddleLeft": Loadout.FLARES, "MiddleRight": "gbu31" + Loadout.FLARES})
	assert_int(jet.flares).is_equal(jet.spec.flares + 180)


func test_loadouts_survive_a_restart() -> void:
	var mine := Loadout.changed(Loadout.changed({}, "MiddleLeft", "hydra70"), "Centre", "tank300")
	Loadout.saved["Rockets \"1\" ]"] = mine
	Loadout.current = mine.duplicate()
	assert_bool(Loadout.write()).is_true()
	Loadout.saved.clear()
	Loadout.current = Loadout.AIR_TO_AIR.duplicate()
	Loadout.read()
	assert_dict(Loadout.saved["Rockets \"1\" ]"]).is_equal(mine)
	assert_str(Loadout.current_name()).is_equal("Rockets \"1\" ]")


func test_a_damaged_or_forbidden_file_is_not_flown_and_not_lost() -> void:
	var out := FileAccess.open(FILE, FileAccess.WRITE)
	out.store_string('{"current": {"TipLeft": "gbu24"}, "saved": {"Bad": {"Nose": "mk84"}, "Odd": {"TipLeft": 3}, "Good": {"TipLeft": "aim9l"}, "Worse": 7}}')
	out.close()
	Loadout.read()
	assert_array(Loadout.saved.keys()).is_equal(["Good"])
	assert_dict(Loadout.current).is_equal(Loadout.AIR_TO_AIR)
	out = FileAccess.open(FILE, FileAccess.WRITE)
	out.store_string("{half a fi")
	out.close()
	Loadout.read()
	assert_str(FileAccess.get_file_as_string(FILE + ".damaged")).is_equal("{half a fi")


func test_the_menus_screen_changes_saves_loads_and_deletes() -> void:
	var menu: Menu = auto_free(load("res://src/game/menu.tscn").instantiate())
	add_child(menu)
	menu.get_node("%Loadout").pressed.emit()
	var screen: LoadoutScreen = menu.get_node("%LoadoutScreen")
	assert_bool(screen.visible).is_true()
	screen._pick_slot("InnerLeft")
	screen._choose("tank370")
	assert_str(Loadout.current.InnerRight).is_equal("tank370")
	assert_object(menu._jet.get_node("Pylons").get_node_or_null("InnerRightMount")).is_not_null()
	screen._name.text = " Far "
	screen._name_save()
	screen._save()
	assert_dict(Loadout.saved.Far).is_equal(Loadout.current)
	screen._load("Air to air", Loadout.AIR_TO_AIR)
	assert_dict(Loadout.saved.Far).contains_keys(["InnerLeft"]) # its own copy
	screen._name.text = "Air to air"
	screen._name_save()
	assert_bool(screen.get_node("%Save").disabled).is_true()
	var button: Button = auto_free(Button.new())
	button.text = "Delete"
	screen._delete("Far", button)
	assert_bool("Far" in Loadout.saved).is_true()
	screen._delete("Far", button)
	assert_bool("Far" in Loadout.saved).is_false()
	screen.close()
	assert_bool(menu.get_node("%Column").visible).is_true()
