class_name ScreenButton
extends Button
## A button on the cockpit's screen with a second text in the same colour: smaller under the first one, or at the right edge.

@export var note := "":
	set(value):
		note = value
		queue_redraw()
@export var beside := false


func _draw() -> void:
	if note == "":
		return
	var state := "font_disabled_color" if disabled else "font_hover_pressed_color" if is_hovered() and button_pressed else "font_pressed_color" if button_pressed \
			else "font_hover_color" if is_hovered() else "font_focus_color" if has_focus() else "font_color"
	var font := get_theme_font("font")
	var type := get_theme_font_size("font_size")
	var box := get_theme_stylebox("normal")
	var wide := size.x - box.content_margin_left - box.content_margin_right
	if beside:
		draw_string(font, Vector2(box.content_margin_left, box.content_margin_top + font.get_ascent(type)), note, HORIZONTAL_ALIGNMENT_RIGHT, wide, type, get_theme_color(state))
	else:
		type = roundi(type * 0.62)
		draw_string(font, Vector2(box.content_margin_left, size.y - 13.0), note, alignment, wide, type, get_theme_color(state))
