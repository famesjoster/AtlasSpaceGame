extends Node
## Headless test entry point.
##
## Run with:  ./tools/test.sh
## or:        godot --headless --path . res://tests/test_runner.tscn
##
## Exits non-zero if any assertion fails, so CI can gate on it.

const SUITES = [
	preload("res://tests/test_space_pos.gd"),
	preload("res://tests/test_cube_sphere.gd"),
	preload("res://tests/test_distance_lod.gd"),
	preload("res://tests/test_frame.gd"),
	preload("res://tests/test_flight_rules.gd"),
	preload("res://tests/test_galaxy.gd"),
	preload("res://tests/test_gravity.gd"),
	preload("res://tests/test_player.gd"),
	preload("res://tests/test_life.gd"),
	preload("res://tests/test_navigation.gd"),
	preload("res://tests/test_planet_gen.gd"),
	preload("res://tests/test_atmosphere.gd"),
	preload("res://tests/test_planet_profile.gd"),
	preload("res://tests/test_planet_lod.gd"),
	preload("res://tests/test_planet_normals.gd"),
	preload("res://tests/test_sky_catalogue.gd"),
	preload("res://tests/test_starfield.gd"),
	preload("res://tests/test_surface_contact.gd"),
	preload("res://tests/test_star_system.gd"),
	preload("res://tests/test_ship_flight.gd"),
]


func _ready() -> void:
	print("")
	print("Atlas Space Game - headless test run")
	print("------------------------------------")

	var total_assertions := 0
	var total_failures := 0

	for suite_script: Script in SUITES:
		var suite: TestCase = suite_script.new()
		suite.run()
		var file_name := suite_script.resource_path.get_file()
		# A suite that asserts nothing is broken, not passing. This also
		# catches a suite that died on a runtime error before its first
		# assertion, which would otherwise report a clean PASS.
		if suite.assertion_count == 0:
			suite.failures.append("suite made no assertions (did it crash?)")
		total_assertions += suite.assertion_count
		if suite.failures.is_empty():
			print("  PASS  %-28s %3d assertions" % [file_name, suite.assertion_count])
		else:
			total_failures += suite.failures.size()
			print(
				"  FAIL  %-28s %3d assertions, %d failures"
				% [file_name, suite.assertion_count, suite.failures.size()]
			)
			for failure in suite.failures:
				print("          - %s" % failure)

	print("------------------------------------")
	print("%d assertions, %d failure(s)" % [total_assertions, total_failures])
	if total_failures == 0:
		print("RESULT: PASS")
	else:
		print("RESULT: FAIL")
	get_tree().quit(0 if total_failures == 0 else 1)
