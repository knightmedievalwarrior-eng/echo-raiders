extends Node

func _ready() -> void:
	var checks := 0
	var failures := 0
	var project_name := str(ProjectSettings.get_setting("application/config/name", ""))
	if project_name == "ECHO RAIDERS":
		checks += 1
	else:
		print("name mismatch: %s" % project_name)
		failures += 1
	var scene_path := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if scene_path == "res://scenes/main.tscn":
		checks += 1
	else:
		print("scene mismatch: %s" % scene_path)
		failures += 1
	if FileAccess.file_exists("res://scripts/main.gd"):
		checks += 1
	else:
		print("main script missing")
		failures += 1
	if FileAccess.file_exists("res://web/loading.html"):
		checks += 1
	else:
		print("loading page missing")
		failures += 1
	if failures == 0:
		print("[echo-raiders-tests] PASS: %d checks" % checks)
		get_tree().quit(0)
	else:
		push_error("[echo-raiders-tests] FAIL: %d failures across %d checks" % [failures, checks + failures])
		get_tree().quit(1)
