class_name PlanetGen
extends RefCounted
## Procedural low-poly planet mesh generation.
##
## Builds a lat/long sphere displaced by the [PlanetTerrain]'s noise, with
## flat-shaded triangles coloured by elevation. Deliberately the simplest
## thing that produces a believable rocky world from a seed; a cube-sphere
## with per-patch LOD replaces it once we need to land across a real planet.


## Builds a flat-shaded, elevation-coloured mesh for [param terrain].
##
## The same terrain always produces identical geometry, which is what makes
## the whole game reproducible from a seed - and what lets collision use the
## same function as rendering.
static func build_mesh(terrain: PlanetTerrain) -> ArrayMesh:
	# Resolution comes from the terrain, because collision interpolates across
	# the same triangles the mesh is built from.
	var segments := terrain.segments
	var rings := terrain.rings
	var radius := terrain.radius
	var displacement := terrain.displacement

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
			row.append(dir * terrain.surface_radius_at(dir))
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
	# Godot treats CLOCKWISE winding as front-facing. The order established
	# above is counter-clockwise seen from outside, so emit it reversed:
	# otherwise cull_back discards the near surface and the player sees the
	# inside of the far hemisphere, which reads as an "inside out" planet.
	# Verified with tools/winding_probe.
	for vertex in [a, c, b]:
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
	var low := Color(0.24, 0.23, 0.28)
	var mid := Color(0.47, 0.44, 0.41)
	var high := Color(0.78, 0.76, 0.72)
	if t < 0.5:
		return low.lerp(mid, t * 2.0)
	return mid.lerp(high, (t - 0.5) * 2.0)
