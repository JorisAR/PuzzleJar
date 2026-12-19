extends Node
## Loads every script in the project, so a typo in a screen nobody opened still shows up.
##   godot --headless --path . res://tools/compile_check.tscn

func _ready() -> void:
	var bad := 0
	for dir in ["core", "games", "mp", "ui", "tools", "."]:
		bad += _scan("res://" + dir if dir != "." else "res://", dir != ".")
	print("COMPILE OK" if bad == 0 else "COMPILE FAIL %d" % bad)
	get_tree().quit(1 if bad else 0)


func _scan(dir: String, deep: bool) -> int:
	var bad := 0
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "gd":
			var s := load(dir.path_join(f)) as GDScript
			if s == null or not s.can_instantiate():
				print("  bad: ", dir.path_join(f))
				bad += 1
	if deep:
		for d in DirAccess.get_directories_at(dir):
			bad += _scan(dir.path_join(d), true)
	return bad
