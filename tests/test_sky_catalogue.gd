extends TestCase
## Verifies the sky is built from the galaxy catalogue: a star's direction maps
## to the expected equirectangular position, and the image has content there.

func run() -> void:
	_test_direction_to_uv_cardinal_points()
	_test_star_appears_at_its_direction()
	_test_sky_is_not_blank()
	_test_empty_galaxy_is_black()


func _test_direction_to_uv_cardinal_points() -> void:
	var plus_x := StarfieldTexture.direction_to_uv(Vector3.RIGHT)
	assert_almost_eq(plus_x.x, 0.5, 1e-6, "+X at u=0.5")
	assert_almost_eq(plus_x.y, 0.5, 1e-6, "+X on the equator")

	var plus_y := StarfieldTexture.direction_to_uv(Vector3.UP)
	assert_almost_eq(plus_y.y, 0.0, 1e-6, "+Y at the top")

	var minus_y := StarfieldTexture.direction_to_uv(Vector3.DOWN)
	assert_almost_eq(minus_y.y, 1.0, 1e-6, "-Y at the bottom")


func _test_star_appears_at_its_direction() -> void:
	var star := Galaxy.Star.new()
	star.position = SpacePos.new(1.0e16, 0.0, 0.0)
	star.colour = Color(1.0, 0.9, 0.8)
	var galaxy := Galaxy.new()
	galaxy.stars = [star]

	var image := StarfieldTexture.from_galaxy(galaxy, SpacePos.new()).get_image()
	var uv := StarfieldTexture.direction_to_uv(Vector3.RIGHT)
	var x := int(uv.x * StarfieldTexture.WIDTH) % StarfieldTexture.WIDTH
	var y := int(uv.y * StarfieldTexture.HEIGHT)
	var colour := image.get_pixel(x, y)
	assert_true(colour.r > 0.2, "a bright star appears at its direction (got %s)" % colour)

	var opposite_uv := StarfieldTexture.direction_to_uv(Vector3.LEFT)
	var opposite_x := int(opposite_uv.x * StarfieldTexture.WIDTH) % StarfieldTexture.WIDTH
	var opposite := image.get_pixel(opposite_x, y)
	assert_true(
		opposite.r < 0.05, "the opposite direction is empty (got %s)" % opposite
	)


func _test_sky_is_not_blank() -> void:
	var galaxy := Galaxy.generate(40, 7)
	var image := StarfieldTexture.from_galaxy(galaxy, SpacePos.new()).get_image()
	var lit := 0
	for y in range(0, image.get_height(), 8):
		for x in range(0, image.get_width(), 8):
			if image.get_pixel(x, y).r + image.get_pixel(x, y).g + image.get_pixel(x, y).b > 0.05:
				lit += 1
	assert_true(lit > 0, "the sky contains stars")


func _test_empty_galaxy_is_black() -> void:
	var image := StarfieldTexture.from_galaxy(Galaxy.new(), SpacePos.new()).get_image()
	assert_almost_eq(image.get_pixel(0, 0).r, 0.0, 1e-6, "no stars means a black sky")
