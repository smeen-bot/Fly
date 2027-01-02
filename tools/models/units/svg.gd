extends SceneTree
## Draws the aircraft's paint (assets/models/*.svg) big, once without its joints and once with nothing else, for paint_air.py.
## Run by make.py: Godot --headless --path . -s res://tools/models/units/svg.gd

const OUT := "res://tools/models/units/out/"


func _init() -> void:
	var line := RegEx.create_from_string('<path [^>]*stroke="#343c46"[^>]*/>')
	var shape := RegEx.create_from_string('<(polygon|rect|path)(?![^>]*stroke="#343c46")[^>]*/>')
	var width := RegEx.create_from_string('stroke-width="[^"]*"')
	for file: String in ["mig29", "tu95"]:
		var drawing := FileAccess.get_file_as_string("res://assets/models/%s.svg" % file)
		var scale := 8192.0 / (2048.0 if file == "mig29" else 3840.0)
		# One pixel wide: paint_air.py makes the joints from how far each place is from them.
		var thin := 'stroke-width="%s"' % (0.0028 if file == "mig29" else 0.47)
		for what: Array in [["color", line.sub(drawing, "", true)], ["lines", width.sub(shape.sub(drawing, "", true).replace("#343c46", "#ffffff"), thin, true)]]:
			var image := Image.new()
			image.load_svg_from_string(what[1], scale)
			image.save_png(OUT + "%s_%s.png" % [file, what[0]])
			print("SAVED ", file, " ", what[0], " ", image.get_size())
	quit()
