extends TestCase
## Verifies that a world is described by a star system rather than by a single
## planet: zero bodies, several bodies, determinism, and sane geometry.
##
## The point of these tests is that nothing may assume "the planet" exists.


func run() -> void:
	_test_empty_system_is_valid()
	_test_demo_system_has_several_bodies()
	_test_bodies_are_well_formed()
	_test_bodies_do_not_overlap_the_spawn_point()
	_test_deterministic_from_seed()
	_test_different_seeds_differ()
	_test_primary_position()
	_test_definitions_convert_to_runtime_bodies()


func _test_empty_system_is_valid() -> void:
	# Deep space: no bodies at all must be a legal world.
	var system := StarSystem.new()
	assert_eq(system.bodies.size(), 0, "an empty system has no bodies")
	assert_true(system.spawn_position != null, "an empty system still has a spawn point")


func _test_demo_system_has_several_bodies() -> void:
	var system := StarSystem.demo_system(1)
	assert_true(system.bodies.size() >= 3, "demo system has several bodies (got %d)" % system.bodies.size())

	var names := {}
	for body: CelestialBodyDef in system.bodies:
		names[body.display_name] = true
	assert_eq(names.size(), system.bodies.size(), "body names are unique")


func _test_bodies_are_well_formed() -> void:
	for body: CelestialBodyDef in StarSystem.demo_system(42).bodies:
		assert_true(body.radius > 0.0, "%s has a positive radius" % body.display_name)
		assert_true(
			body.influence_radius > body.radius,
			"%s influence radius exceeds its radius" % body.display_name
		)
		assert_true(
			is_finite(body.abs_pos.x) and is_finite(body.abs_pos.y) and is_finite(body.abs_pos.z),
			"%s position is finite" % body.display_name
		)


func _test_bodies_do_not_overlap_the_spawn_point() -> void:
	var system := StarSystem.demo_system(3)
	for body: CelestialBodyDef in system.bodies:
		var distance := body.abs_pos.distance_to(system.spawn_position)
		assert_true(
			distance > body.radius,
			"spawn is outside %s (%.0f m from centre, radius %.0f)"
				% [body.display_name, distance, body.radius]
		)


func _test_deterministic_from_seed() -> void:
	var a := StarSystem.demo_system(777)
	var b := StarSystem.demo_system(777)
	assert_eq(a.bodies.size(), b.bodies.size(), "same seed, same body count")
	for index in range(a.bodies.size()):
		assert_true(
			a.bodies[index].abs_pos.is_equal_approx(b.bodies[index].abs_pos, 1e-6),
			"%s position reproducible" % a.bodies[index].display_name
		)


func _test_different_seeds_differ() -> void:
	var a := StarSystem.demo_system(11)
	var b := StarSystem.demo_system(12)
	var differs := false
	for index in range(mini(a.bodies.size(), b.bodies.size())):
		if a.bodies[index].abs_pos.distance_to(b.bodies[index].abs_pos) > 1.0:
			differs = true
			break
	assert_true(differs, "different seeds produce different layouts")


func _test_primary_position() -> void:
	var system := StarSystem.demo_system(5)
	assert_true(system.star_index >= 0, "the demo system has a star")
	assert_true(
		system.star_position().is_equal_approx(system.bodies[system.star_index].abs_pos, 1e-6),
		"star_position is the star body's position"
	)
	assert_eq(system.primary_index(), system.star_index, "the star is the primary body")

	var empty := StarSystem.new()
	assert_eq(empty.star_position(), null, "a system without a star has no star position")
	assert_eq(empty.primary_index(), 0, "primary_index still names an index")


func _test_definitions_convert_to_runtime_bodies() -> void:
	var definition := StarSystem.demo_system(9).bodies[0]
	var body := definition.to_massive_body()
	assert_eq(body.display_name, definition.display_name, "name carried over")
	assert_almost_eq(body.radius, definition.radius, 1e-6, "radius carried over")
	assert_true(body.abs_pos.is_equal_approx(definition.abs_pos, 1e-6), "position carried over")
