extends TestCase
## Verifies planet diversity: profiles are deterministic, the population is
## actually varied, and an ocean is a flat sea rather than a painted colour.

func run() -> void:
	_test_deterministic_from_seed()
	_test_population_is_varied()
	_test_all_palettes_are_distinct()
	_test_ocean_has_a_flat_sea_level()
	_test_ocean_colours_below_sea_level()
	_test_rocky_has_no_sea()


func _test_deterministic_from_seed() -> void:
	var a := PlanetProfile.from_seed(4242)
	var b := PlanetProfile.from_seed(4242)
	assert_eq(a.type_name, b.type_name, "same seed same type")
	assert_true(a.color_mid.is_equal_approx(b.color_mid), "same seed same palette")
	assert_almost_eq(a.sea_level, b.sea_level, 1e-9, "same seed same sea level")
	assert_almost_eq(a.displacement, b.displacement, 1e-9, "same seed same relief")


func _test_population_is_varied() -> void:
	var types := {}
	for seed_value in range(40):
		types[PlanetProfile.from_seed(seed_value).type_name] = true
	assert_true(
		types.size() >= 3,
		"40 seeds produce at least 3 planet types (got %d)" % types.size()
	)


func _test_all_palettes_are_distinct() -> void:
	var rocky := PlanetProfile.from_seed(1)
	rocky._make_rocky(RandomNumberGenerator.new())
	var icy := PlanetProfile.from_seed(1)
	icy._make_icy(RandomNumberGenerator.new())
	assert_true(not rocky.color_mid.is_equal_approx(icy.color_mid), "rocky and icy differ")


func _test_ocean_has_a_flat_sea_level() -> void:
	var profile := PlanetProfile.new()
	profile._make_ocean(RandomNumberGenerator.new())
	profile.sea_level = 0.2
	var terrain := PlanetTerrain.new(7, 1000.0, profile.displacement, profile.frequency, profile)
	var lowest := 1000.0 * (1.0 + 0.2 * profile.displacement)

	var below := 0
	for i in range(400):
		var dir := Vector3(
			sin(float(i)) * cos(float(i) * 0.7),
			cos(float(i) * 0.3),
			sin(float(i)) * sin(float(i) * 0.7)
		).normalized()
		var r := terrain.surface_radius_at(dir)
		if r < lowest - 1e-6:
			below += 1
	assert_eq(below, 0, "no surface below sea level")


func _test_ocean_colours_below_sea_level() -> void:
	var profile := PlanetProfile.new()
	profile.sea_level = 0.0
	assert_true(
		profile.colour_for(-0.5).is_equal_approx(profile.water_color), "basins are water"
	)
	assert_true(
		not profile.colour_for(0.5).is_equal_approx(profile.water_color), "peaks are land"
	)


func _test_rocky_has_no_sea() -> void:
	var profile := PlanetProfile.default_profile()
	assert_true(profile.sea_level < 0.0, "default rocky has no sea level")
