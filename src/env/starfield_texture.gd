class_name StarfieldTexture
extends RefCounted
## Generates a deterministic equirectangular star panorama.
##
## This replaced a 25 km inverted sphere mesh. That sphere rendered as a
## surface at the same depth range as distant planets, and with a 0.5 m near
## plane against a 60 km far plane, a planet at 24.7 km z-fought it and drew
## as a thin ring. A panorama used as the environment sky is drawn as the
## background and cannot interact with scene depth at all.
##
## A sky *shader* would be tidier still, but the Compatibility renderer does
## not provide EYE_DIRECTION in sky shaders, so the direction cannot be
## recovered there. Baking the stars into a texture sidesteps that.

const WIDTH := 2048
const HEIGHT := 1024

const STAR_COUNT := 2400

## Cosine of the polar cutoff. Equirectangular mapping stretches a single
## texel into a long streak near the poles, so the extreme caps are left
## empty. 0.99 excludes the top and bottom 8 degrees: about 1% of the sky.
const POLAR_LIMIT := 0.99


## Direction -> equirectangular texture coordinate, in 0..1.
static func direction_to_uv(direction: Vector3) -> Vector2:
	var dir := direction.normalized()
	var u := atan2(dir.z, dir.x) / TAU + 0.5
	var v := acos(clampf(dir.y, -1.0, 1.0)) / PI
	return Vector2(u, v)


## Builds the sky for a system from the galaxy catalogue: every star in the
## galaxy is drawn in its true direction as seen from [param observer]. The
## stars in the sky are therefore the stars you can jump to.
static func from_galaxy(galaxy: Galaxy, observer: SpacePos) -> ImageTexture:
	var image := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)

	for star: Galaxy.Star in galaxy.stars:
		var dx := star.position.x - observer.x
		var dy := star.position.y - observer.y
		var dz := star.position.z - observer.z
		var distance := sqrt(dx * dx + dy * dy + dz * dz)
		if distance <= 0.0:
			continue

		var uv := direction_to_uv(Vector3(dx, dy, dz) / distance)
		var x := int(uv.x * WIDTH) % WIDTH
		var y := int(uv.y * (HEIGHT - 1))

		# Nearby stars are brighter. The reference distance is the galactic
		# spacing, so a neighbour is near full brightness and a far star dims.
		var brightness := clampf(Galaxy.SPACING * 0.8 / distance, 0.35, 1.0)
		var colour := star.colour * brightness
		_plot(image, x, y, colour)
		_plot(image, posmod(x + 1, WIDTH), y, colour * 0.5)
		_plot(image, x, clampi(y + 1, 0, HEIGHT - 1), colour * 0.5)

	return ImageTexture.create_from_image(image)


## Builds a star texture. The same [param seed_value] always produces the same
## image, so a system's sky is reproducible.
static func generate(seed_value: int, star_count: int = STAR_COUNT) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var image := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)

	for _index in range(star_count):
		# Uniform on the sphere, not uniform in texture space: uniform UV would
		# pile stars up at the poles.
		var z := rng.randf_range(-POLAR_LIMIT, POLAR_LIMIT)
		var azimuth := rng.randf_range(0.0, TAU)
		var ring := sqrt(maxf(0.0, 1.0 - z * z))
		var x := int((azimuth / TAU) * WIDTH) % WIDTH
		var y := int((acos(z) / PI) * (HEIGHT - 1))
		var magnitude := rng.randf_range(0.25, 1.0)
		# Slight colour variation: most stars cool blue-white, a minority warm.
		var tint := Color(0.82, 0.90, 1.0).lerp(Color(1.0, 0.94, 0.84), rng.randf() * rng.randf())
		_plot(image, x, y, tint * magnitude)

	return ImageTexture.create_from_image(image)


## Draws a small soft dot, wrapping horizontally so the panorama seam is
## seamless. Vertical edges are clamped: the poles are a single row.
static func _plot(image: Image, x: int, y: int, colour: Color) -> void:
	image.set_pixel(x, y, colour)
	var falloff := 0.45
	for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var px := posmod(x + offset.x, WIDTH)
		var py := clampi(y + offset.y, 0, HEIGHT - 1)
		image.set_pixel(px, py, image.get_pixel(px, py) + colour * falloff)
