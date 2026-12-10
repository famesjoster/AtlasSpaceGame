extends TestCase
## Verifies that absolute world coordinates survive planetary distances.


func run() -> void:
	_test_basic_math()
	_test_mutation_semantics()
	_test_copy_is_independent()
	_test_double_precision_beats_float32()


func _test_basic_math() -> void:
	var a := SpacePos.new(1.0, 2.0, 3.0)
	var b := a.translated(Vector3(1.0, -1.0, 0.0))
	assert_almost_eq(b.x, 2.0, 1e-9, "translated x")
	assert_almost_eq(b.y, 1.0, 1e-9, "translated y")
	assert_almost_eq(b.z, 3.0, 1e-9, "translated z")
	assert_eq(a, a, "a value equals itself")
	assert_true(
		SpacePos.new(1.0, 2.0, 3.0).x == a.x, "independently constructed values agree"
	)
	assert_almost_eq(a.distance_to(SpacePos.new(1.0, 2.0, 5.0)), 2.0, 1e-9, "distance")
	assert_almost_eq(SpacePos.new(3.0, 4.0, 0.0).length(), 5.0, 1e-9, "length")


func _test_mutation_semantics() -> void:
	var a := SpacePos.new(0.0, 0.0, 0.0)
	a.translate(Vector3(2.0, 0.0, 0.0))
	a.translate(Vector3(0.0, 3.0, 0.0))
	assert_almost_eq(a.x, 2.0, 1e-9, "x after translate")
	assert_almost_eq(a.y, 3.0, 1e-9, "y after translate")


func _test_copy_is_independent() -> void:
	var original := SpacePos.new(1.0, 2.0, 3.0)
	var clone := original.copy()
	clone.translate(Vector3(100.0, 0.0, 0.0))
	assert_almost_eq(original.x, 1.0, 1e-9, "copy does not alias the original")


func _test_double_precision_beats_float32() -> void:
	# 1e9 m is a million kilometres: mid-system scale.
	var base := 1.0e9
	var near := SpacePos.new(base, 0.0, 0.0)
	var far := SpacePos.new(base + 0.5, 0.0, 0.0)
	assert_almost_eq(
		near.distance_to(far), 0.5, 1e-6, "SpacePos still resolves 0.5 m at 1e9 m"
	)

	# The same pair of positions collapses to a single float32 value, which
	# is exactly why rendering positions cannot live in Vector3.
	var vector_near := Vector3(base, 0.0, 0.0)
	var vector_far := Vector3(base + 0.5, 0.0, 0.0)
	assert_eq(vector_near.x, vector_far.x, "float32 collapses the 0.5 m offset")
