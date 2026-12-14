class_name PlanetGen
extends RefCounted
## Procedural planet mesh generation from a cube-sphere quadtree.
##
## Builds one mesh from the terrain's current patch selection: each leaf patch
## contributes a fixed-resolution grid, plus skirts along its edges that sink
## below the surface to hide the cracks where a coarse patch meets a fine one.

## How far skirts drop below the surface, as a fraction of the patch's edge.
const SKIRT_FRACTION := 0.08


## Builds a flat-shaded, elevation-coloured mesh for the terrain's patches.
## Builds a mesh for a single patch. This is what Planet uses: one mesh per
## leaf, so a rebuild only regenerates the patches that changed.
static func build_patch_mesh(terrain: PlanetTerrain, patch: PlanetPatch) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_patch(surface, terrain, patch, PlanetLOD.PATCH_GRID)
	return surface.commit()


## Builds one mesh covering every selected patch. Used by tests and any caller
## that wants the whole planet as a single surface.
static func build_mesh(terrain: PlanetTerrain) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	var patches := terrain.patches
	if patches.is_empty():
		for face in range(CubeSphere.FACE_COUNT):
			patches.append(PlanetPatch.new(face, 0))

	for patch: PlanetPatch in patches:
		_build_patch(surface, terrain, patch, PlanetLOD.PATCH_GRID)

	return surface.commit()


static func _build_patch(
	surface: SurfaceTool,
	terrain: PlanetTerrain,
	patch: PlanetPatch,
	grid: int
) -> void:
	var relief := terrain.radius * terrain.displacement

	var points: Array = []
	for j in range(grid + 1):
		var row: Array = []
		for i in range(grid + 1):
			row.append(terrain.patch_point(patch, i, j))
		points.append(row)

	for j in range(grid):
		for i in range(grid):
			var p00: Vector3 = points[j][i]
			var p10: Vector3 = points[j][i + 1]
			var p01: Vector3 = points[j + 1][i]
			var p11: Vector3 = points[j + 1][i + 1]
			# Split along the p00-p11 diagonal: PlanetTerrain's collision query
			# uses the same split, so the two must not diverge.
			_emit(surface, p00, p10, p11, (p00 + p10 + p11) / 3.0, terrain, relief)
			_emit(surface, p00, p11, p01, (p00 + p11 + p01) / 3.0, terrain, relief)

	_build_skirts(surface, terrain, patch, points, grid)


## Hides the T-junction cracks between patches of different levels.
##
## A crack opens wherever a fine patch's edge vertices do not line up with a
## coarse neighbour's. Rather than stitching edges - which would require every
## patch to know its neighbours' levels - each patch drops a short vertical
## skirt just below its border, filling in the ground behind the crack.
static func _build_skirts(
	surface: SurfaceTool,
	terrain: PlanetTerrain,
	patch: PlanetPatch,
	points: Array,
	grid: int
) -> void:
	var depth := patch.edge_length(terrain.radius) * SKIRT_FRACTION
	var centre := patch.center_direction()
	# Skirts are only meant to fill cracks, so colour them like ordinary
	# ground. A contrasting shade makes every patch seam visible as a dark
	# speck along the horizon.
	var shade := elevation_colour(0.0)

	var left: Array = []
	var right: Array = []
	var bottom: Array = []
	var top: Array = []
	for k in range(grid + 1):
		left.append(points[k][0])
		right.append(points[k][grid])
		bottom.append(points[0][k])
		top.append(points[grid][k])

	for edge: Array in [left, right, bottom, top]:
		_skirt_edge(surface, edge, depth, shade, centre)


static func _skirt_edge(
	surface: SurfaceTool,
	edge: Array,
	depth: float,
	shade: Color,
	centre: Vector3
) -> void:
	for step in range(edge.size() - 1):
		var top_a: Vector3 = edge[step]
		var top_b: Vector3 = edge[step + 1]
		var bottom_a := _sink(top_a, depth)
		var bottom_b := _sink(top_b, depth)

		# Outward across this edge: from the patch centre towards the edge,
		# projected into the tangent plane.
		var midpoint := (top_a + top_b) * 0.5
		var hint := midpoint - centre * midpoint.dot(centre)
		if hint.length_squared() < 1e-9:
			continue
		hint = hint.normalized()

		_emit_with_normal(surface, top_a, top_b, bottom_b, hint, shade)
		_emit_with_normal(surface, top_a, bottom_b, bottom_a, hint, shade)


## Pushes a surface point toward the planet's centre by [param depth] metres.
static func _sink(point: Vector3, depth: float) -> Vector3:
	var length := point.length()
	if length <= depth:
		return point
	return point * ((length - depth) / length)


static func _emit(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	outward: Vector3,
	terrain: PlanetTerrain,
	relief: float
) -> void:
	var elevation := 0.0
	if not is_zero_approx(relief):
		elevation = clampf((a.length() - terrain.radius) / relief, -1.0, 1.0)
	_emit_with_normal(surface, a, b, c, outward, elevation_colour(elevation))


## Emits a triangle wound clockwise as seen from [param outward], which is what
## Godot's cull_back treats as front-facing.
static func _emit_with_normal(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	outward: Vector3,
	colour: Color
) -> void:
	var wound := (b - a).cross(c - a)
	if wound.length_squared() <= 1e-12:
		return
	if outward.length_squared() < 1e-12:
		return
	var normal := outward.normalized()
	if wound.dot(normal) > 0.0:
		var swap := b
		b = c
		c = swap
	for vertex in [a, b, c]:
		surface.set_color(colour)
		surface.set_normal(normal)
		surface.add_vertex(vertex)


## Maps normalised elevation (-1 = basins, +1 = peaks) to a rock palette.
static func elevation_colour(elevation: float) -> Color:
	var t := clampf((elevation + 1.0) * 0.5, 0.0, 1.0)
	var low := Color(0.24, 0.23, 0.28)
	var mid := Color(0.47, 0.44, 0.41)
	var high := Color(0.78, 0.76, 0.72)
	if t < 0.5:
		return low.lerp(mid, t * 2.0)
	return mid.lerp(high, (t - 0.5) * 2.0)
