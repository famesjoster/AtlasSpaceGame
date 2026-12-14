class_name PlanetGen
extends RefCounted
## Procedural planet mesh generation on a cube-sphere.
##
## Six square faces, each an N x N grid of quads. Compared to a lat/long
## sphere this gives near-uniform triangle size everywhere and no degenerate
## triangles at the poles, and it is the structure per-patch level-of-detail
## will subdivide next.

## Subdivision levels, as quads per face edge. Each level costs 6 * N^2 * 2
## triangles, so 8 is cheap and 32 is about 37k vertices.
const LOD_LEVELS := [8, 12, 16, 24, 32]

## Coarsest level, used far from a body.
const MIN_RESOLUTION := 8

## Finest level available from the global rebuild. Per-patch LOD will raise
## this for terrain underfoot without rebuilding the whole planet.
const MAX_RESOLUTION := 32


## Subdivision to use at a given altitude, relative to the body's radius, so
## the same thresholds work for a 3 km rock and a 300 km planet.
static func resolution_for_altitude(altitude: float, planet_radius: float) -> int:
	# Thresholds are ratios of altitude to radius so the same ladder suits a
	# 3 km rock and a 300 km planet. They are deliberately generous: dropping
	# to a coarse level too early is very visible, whereas the cost of one
	# extra level is a single mesh rebuild.
	var ratio := altitude / maxf(planet_radius, 1.0)
	if ratio <= 0.05:
		return 32
	if ratio <= 0.3:
		return 24
	if ratio <= 2.5:
		return 16
	if ratio <= 10.0:
		return 12
	return MIN_RESOLUTION


## Builds a flat-shaded, elevation-coloured cube-sphere mesh for [param terrain]
## at the terrain's current resolution.
static func build_mesh(terrain: PlanetTerrain) -> ArrayMesh:
	var resolution := terrain.resolution
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	for face in range(CubeSphere.FACE_COUNT):
		# Corner points for this face, reused by the four quads that share them.
		var grid: Array = []
		for j in range(resolution + 1):
			var row: Array = []
			for i in range(resolution + 1):
				var dir := CubeSphere.face_uv_to_direction(
					face,
					CubeSphere.grid_coordinate(i, resolution),
					CubeSphere.grid_coordinate(j, resolution)
				)
				row.append(dir * terrain.surface_radius_at(dir))
			grid.append(row)

		for j in range(resolution):
			for i in range(resolution):
				var p00: Vector3 = grid[j][i]
				var p10: Vector3 = grid[j][i + 1]
				var p01: Vector3 = grid[j + 1][i]
				var p11: Vector3 = grid[j + 1][i + 1]
				# Split along the p00-p11 diagonal: PlanetTerrain's collision
				# query uses the same split, so the two must not diverge.
				_emit_triangle(surface, p00, p10, p11, terrain)
				_emit_triangle(surface, p00, p11, p01, terrain)

	return surface.commit()


static func _emit_triangle(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	terrain: PlanetTerrain
) -> void:
	var wound := (b - a).cross(c - a)
	if wound.length_squared() <= 1e-12:
		return

	var centroid := (a + b + c) / 3.0
	# Godot treats CLOCKWISE winding as front-facing. If the winding computed
	# here is counter-clockwise seen from outside, swap two vertices to flip
	# it, otherwise cull_back discards the near surface and the planet renders
	# inside out.
	if wound.dot(centroid) > 0.0:
		var swap := b
		b = c
		c = swap
		wound = -wound

	var normal := -wound.normalized()
	var colour := elevation_colour(_normalised_elevation(a, terrain))
	for vertex in [a, b, c]:
		surface.set_color(colour)
		surface.set_normal(normal)
		surface.add_vertex(vertex)


## Maps a vertex on the displaced surface to -1 (basin) .. +1 (peak).
static func _normalised_elevation(vertex: Vector3, terrain: PlanetTerrain) -> float:
	var relief := terrain.radius * terrain.displacement
	if is_zero_approx(relief):
		return 0.0
	return (vertex.length() - terrain.radius) / relief


## Maps normalised elevation (-1 = basins, +1 = peaks) to a rock palette.
static func elevation_colour(elevation: float) -> Color:
	var t := clampf((elevation + 1.0) * 0.5, 0.0, 1.0)
	var low := Color(0.24, 0.23, 0.28)
	var mid := Color(0.47, 0.44, 0.41)
	var high := Color(0.78, 0.76, 0.72)
	if t < 0.5:
		return low.lerp(mid, t * 2.0)
	return mid.lerp(high, (t - 0.5) * 2.0)
