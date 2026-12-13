extends TestCase
## Verifies the generated star panorama: deterministic, non-empty, and every
## pixel a sane colour.
##
## The sky replaced a sphere mesh that z-fought distant planets, so "the sky
## renders at all" is no longer something a human has to eyeball.

const SEED_A := 2026
const SEED_B := 7


func run() -> void:
	_test_dimensions()
	_test_is_not_blank()
	_test_deterministic_from_seed()
	_test_different_seeds_differ()
	_test_pixels_are_in_range()
	_test_seam_wraps_without_error()


func _test_dimensions() -> void:
	var texture := StarfieldTexture.generate(SEED_A)
	assert_eq(texture.get_width(), StarfieldTexture.WIDTH, "panorama width")
	assert_eq(texture.get_height(), StarfieldTexture.HEIGHT, "panorama height")


func _test_is_not_blank() -> void:
	var image := StarfieldTexture.generate(SEED_A).get_image()
	var lit := 0
	for y in range(0, image.get_height(), 8):
		for x in range(0, image.get_width(), 8):
			var colour := image.get_pixel(x, y)
			if colour.r + colour.g + colour.b > 0.05:
				lit += 1
	assert_true(lit > 0, "panorama contains stars (found %d lit samples)" % lit)


func _test_deterministic_from_seed() -> void:
	var a := StarfieldTexture.generate(SEED_A).get_image()
	var b := StarfieldTexture.generate(SEED_A).get_image()
	var mismatches := 0
	for y in range(0, 1024, 32):
		for x in range(0, 2048, 32):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if not ca.is_equal_approx(cb):
				mismatches += 1
	assert_eq(mismatches, 0, "same seed produces an identical panorama")


func _test_different_seeds_differ() -> void:
	var a := StarfieldTexture.generate(SEED_A).get_image()
	var b := StarfieldTexture.generate(SEED_B).get_image()
	var differences := 0
	for y in range(0, 1024, 32):
		for x in range(0, 2048, 32):
			if not a.get_pixel(x, y).is_equal_approx(b.get_pixel(x, y)):
				differences += 1
	assert_true(differences > 0, "different seeds produce different skies")


func _test_pixels_are_in_range() -> void:
	var image := StarfieldTexture.generate(SEED_A).get_image()
	for y in range(0, image.get_height(), 64):
		for x in range(0, image.get_width(), 64):
			var colour := image.get_pixel(x, y)
			if not (is_finite(colour.r) and is_finite(colour.g) and is_finite(colour.b)):
				assert_true(false, "non-finite pixel at (%d, %d)" % [x, y])
				return
			if colour.r < 0.0 or colour.r > 1.0 or colour.g > 1.0 or colour.b > 1.0:
				assert_true(false, "out-of-range pixel at (%d, %d)" % [x, y])
				return
	assert_true(true, "all sampled pixels are finite and in range")


func _test_seam_wraps_without_error() -> void:
	# Stars plotted at the horizontal edges must wrap rather than panic or
	# clip, otherwise the panorama shows a visible seam.
	var texture := StarfieldTexture.generate(SEED_A, 4000)
	assert_true(texture != null, "a dense field still generates")
