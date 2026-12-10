class_name PlanetGen
extends RefCounted
## Procedural low-poly planet mesh generation.
##
## Builds a lat/long sphere displaced by 3D simplex noise, with flat-shaded
## triangles coloured by elevation. This is deliberately the simplest thing
## that produces a believable rocky world from a seed; a cube-sphere with
## per-patch LOD replaces it once we need to land on it.


## Builds a flat-shaded, elevation-coloured planet mesh of [param radius]
## metres, deterministically derived from [param planet_seed].
##
## The same arguments always produce identical geometry, which is what makes
## the whole game reproducible from a seed.
static func build_mesh(
	radius: float,
	planet_seed: int,
	segments: int = 48,
	rings: int = 24,
	displacement: float = 0.02,
	frequency: float = 1.6
) -> ArrayMesh:
	segments = maxi(segments, 3)
	rings = maxi(rings, 2)

	var noise := FastNoiseLite.new()
	noise.seed = planet_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency

	# Vertex grid, rings x segments, longitudes wrapping. The end rings are
	# pinned to exact poles: sin(PI) is not quite zero, which would otherwise
	# leave a tiny ring at the south pole and emit sliver triangles there.
	var grid: Array = []
	for r in range(rings + 1):
		var polar := PI * float(r) / float(rings)
		var at_pole := r == 0 or r == rings
		var row: Array = []
		for s in range(segments):
			var lon := TAU * float(s) / float(segments)
			var dir := Vector3(
				sin(polar) * cos(lon),
				cos(polar),
				sin(polar) * sin(lon),
			).normalized()
			if at_pole:
				dir = Vector3(0.0, 1.0 if r == 0 else -1.0, 0.0)
			var height := noise.get_noise_3dv(dir)
			row.append(dir * (radius * (1.0 + height * displacement)))
		grid.append(row)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	for r in range(rings):
		for s in range(segments):
			var s_next := (s + 1) % segments
			var top_left: Vector3 = grid[r][s]
			var top_right: Vector3 = grid[r][s_next]
			var bottom_right: Vector3 = grid[r + 1][s_next]
			var bottom_left: Vector3 = grid[r + 1][s]
			_add_triangle(surface, top_left, bottom_right, top_right, radius, displacement)
			_add_triangle(surface, top_left, bottom_left, bottom_right, radius, displacement)

	return surface.commit()


static func _add_triangle(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	radius: float,
	displacement: float
) -> void:
	# Face normal, flipped so it points away from the planet centre.
	var normal := (b - a).cross(c - a)
	if normal.length_squared() <= 0.0:
		return
	if normal.dot(a) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	normal = normal.normalized()

	var colour := elevation_colour(_normalised_elevation(a, radius, displacement))
	for vertex in [a, b, c]:
		surface.set_color(colour)
		surface.set_normal(normal)
		surface.add_vertex(vertex)


## Maps a vertex on the displaced surface to -1 (basin) .. +1 (peak).
## Guards the flat-planet case: a displacement of zero is legitimate and
## would otherwise divide zero by zero and produce NaN colours.
static func _normalised_elevation(vertex: Vector3, radius: float, displacement: float) -> float:
	var relief := radius * displacement
	if is_zero_approx(relief):
		return 0.0
	return (vertex.length() - radius) / relief


## Maps normalised elevation (-1 = basins, +1 = peaks) to a rock palette.
static func elevation_colour(elevation: float) -> Color:
	var t := clampf((elevation + 1.0) * 0.5, 0.0, 1.0)
	var low := Color(0.16, 0.15, 0.20)
	var mid := Color(0.38, 0.35, 0.33)
	var high := Color(0.74, 0.72, 0.68)
	if t < 0.5:
		return low.lerp(mid, t * 2.0)
	return mid.lerp(high, (t - 0.5) * 2.0)
