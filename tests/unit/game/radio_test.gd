extends GdUnitTestSuite
## Unit tests for the radio calls (src/game/radio.gd).

var _radio: Radio


func before_test() -> void:
	_radio = Radio.new()


func test_calls_take_turns_and_end() -> void:
	_radio.say("one")
	_radio.say("two")
	assert_str(_radio.text).is_equal("one")
	_radio.step(Radio.SHOWN)
	assert_str(_radio.text).is_equal("two")
	_radio.step(Radio.SHOWN)
	assert_str(_radio.text).is_equal("")


func test_more_urgent_calls_go_first_and_urgent_ones_cut_in() -> void:
	_radio.say("one")
	_radio.say("two")
	_radio.say("three", Radio.IMPORTANT)
	assert_str(_radio.text).is_equal("one")
	_radio.say("missile", Radio.URGENT)
	assert_str(_radio.text).is_equal("missile")
	_radio.step(Radio.SHOWN)
	assert_str(_radio.text).is_equal("three")


func test_repeated_and_stale_calls_are_dropped() -> void:
	_radio.say("missile", Radio.URGENT)
	_radio.say("missile", Radio.URGENT)
	assert_array(_radio._waiting).is_empty()
	for i in 4:
		_radio.say("call %d" % i)
	for i in 3:
		_radio.step(Radio.SHOWN)
	assert_str(_radio.text).is_equal("")
