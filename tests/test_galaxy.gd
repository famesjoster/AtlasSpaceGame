extends TestCase
## Verifies the seeded galaxy: deterministic, stars named, positions spread
## across galactic distances, and nearest-star lookup works.

func run() -> void:
	_test_deterministic()
	_test_star_count_and_names()
	_test_positions_are_far_apart()
	_test_nearest()
	_test_different_seeds_differ()


func _test_deterministic() -> void:
	var a := Galaxy.generate(20, 7)
	var b := Galaxy.generate(20, 7)
	assert_eq(a.stars.size(), b.stars.size(), "same count")
	for i in range(a.stars.size()):
		assert_true(
			a.stars[i].position.is_equal_approx(b.stars[i].position, 1e-3),
			"star %d position reproducible" % i
		)
		assert_eq(a.stars[i].display_name, b.stars[i].display_name, "name reproducible")


func _test_star_count_and_names() -> void:
	var galaxy := Galaxy.generate(30, 1)
	assert_eq(galaxy.stars.size(), 30, "requested count")
	for star in galaxy.stars:
		assert_true(star.display_name.length() > 1, "star has a name")
		assert_true(star.system_seed != 0, "star has a system seed")


func _test_positions_are_far_apart() -> void:
	var galaxy := Galaxy.generate(30, 3)
	var minimum := INF
	for i in range(galaxy.stars.size()):
		for j in range(i + 1, galaxy.stars.size()):
			minimum = minf(minimum, galaxy.stars[i].position.distance_to(galaxy.stars[j].position))
	assert_true(minimum > 1.0e14, "stars are separated at galactic scale (min %.0f m)" % minimum)


func _test_nearest() -> void:
	var star := Galaxy.Star.new()
	star.position = SpacePos.new(1.0e16, 0.0, 0.0)
	star.display_name = "Target"
	var galaxy := Galaxy.new()
	galaxy.stars = [star]
	var result := galaxy.nearest(SpacePos.new(1.0e16 + 5.0e14, 0.0, 0.0))
	assert_eq(result["star"], star, "finds the nearest star")
	assert_almost_eq(result["distance"], 5.0e14, 1.0, "reports the distance")


func _test_different_seeds_differ() -> void:
	var a := Galaxy.generate(20, 1)
	var b := Galaxy.generate(20, 2)
	assert_true(
		not a.stars[0].position.is_equal_approx(b.stars[0].position, 1.0),
		"different seeds give different galaxies"
	)
