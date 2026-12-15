extends TestCase
## Verifies gravity and atmospheres are derived per world: gravity scales with
## size, atmosphere colour comes from composition, and haze falls off with
## altitude.

func run() -> void:
	_test_atmosphere_colour_from_composition()
	_test_optical_depth_falls_with_altitude()
	_test_vacuum_has_no_haze()
	_test_haze_is_capped()
	_test_clouds_mask_the_tint()
	_test_gravity_scales_with_radius()
	_test_different_worlds_have_different_gravity()


func _test_atmosphere_colour_from_composition() -> void:
	var air := AtmosphereProfile.from_composition({"n2": 0.78, "o2": 0.22}, 1.0, 8000.0)
	assert_true(air.scatter_colour.b > air.scatter_colour.r, "nitrogen/oxygen air is blue")

	var co2 := AtmosphereProfile.from_composition({"co2": 1.0}, 1.0, 8000.0)
	assert_true(co2.scatter_colour.r > co2.scatter_colour.b, "CO2 air is warm")
	assert_true(
		not air.scatter_colour.is_equal_approx(co2.scatter_colour),
		"different mixtures give different colours"
	)


func _test_optical_depth_falls_with_altitude() -> void:
	var air := AtmosphereProfile.from_composition({"n2": 1.0}, 1.0, 8000.0)
	var low := air.optical_depth(0.0)
	var high := air.optical_depth(8000.0)
	assert_almost_eq(low, 1.0, 1e-6, "surface optical depth equals density")
	assert_true(high < low, "thinner air higher up")
	assert_almost_eq(high, low * exp(-1.0), 1e-6, "falls by 1/e over one scale height")


func _test_vacuum_has_no_haze() -> void:
	var vacuum := AtmosphereProfile.new()
	assert_true(vacuum.is_vacuum(), "default profile is vacuum")
	assert_almost_eq(vacuum.haze_alpha(0.0), 0.0, 1e-9, "no haze without air")


func _test_haze_is_capped() -> void:
	var thick := AtmosphereProfile.from_composition({"n2": 1.0}, 50.0, 8000.0)
	assert_true(thick.haze_alpha(0.0) <= 0.3501, "haze is capped at a light tint")


func _test_clouds_mask_the_tint() -> void:
	var clear := AtmosphereProfile.from_composition({"co2": 1.0}, 1.0, 8000.0, 0.0)
	var cloudy := AtmosphereProfile.from_composition({"co2": 1.0}, 1.0, 8000.0, 1.0)
	var clear_tint := clear.tint_at(0.0)
	var cloudy_tint := cloudy.tint_at(0.0)
	assert_true(
		cloudy_tint.get_luminance() > clear_tint.get_luminance(), "clouds brighten the tint"
	)
	assert_true(cloudy_tint.a < clear_tint.a, "clouds also thin it")


func _test_gravity_scales_with_radius() -> void:
	var profile := PlanetProfile.default_profile()
	profile.gravity = 10.0
	assert_almost_eq(
		profile.surface_gravity_for(40000.0), 10.0, 1e-6, "reference radius uses base gravity"
	)
	assert_true(
		profile.surface_gravity_for(4000.0) < 10.0, "a small body has less gravity"
	)
	assert_almost_eq(profile.surface_gravity_for(10.0), 2.5, 1e-6, "tiny bodies clamp at a floor")


func _test_different_worlds_have_different_gravity() -> void:
	var system := StarSystem.demo_system(2026)
	var gravities := {}
	for body in system.bodies:
		if body.body_type == CelestialBodyDef.BodyType.STAR:
			continue
		gravities[snappedf(body.surface_gravity, 0.001)] = true
	assert_true(gravities.size() >= 2, "planets do not all share one surface gravity")
