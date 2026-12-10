class_name TestCase
extends RefCounted
## Minimal assertion base class for headless test suites.
##
## Suites extend this, implement [method run], and are listed in
## tests/test_runner.gd. Failures are collected rather than aborting, so one
## run reports everything that is broken.

var failures: PackedStringArray = PackedStringArray()
var assertion_count: int = 0


## Entry point for a suite. Override in subclasses.
func run() -> void:
	_record(false, "TestCase.run() was not overridden")


func assert_true(condition: bool, message: String = "") -> void:
	assertion_count += 1
	if not condition:
		_record(false, "expected true: %s" % message)


func assert_false(condition: bool, message: String = "") -> void:
	assertion_count += 1
	if condition:
		_record(false, "expected false: %s" % message)


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	assertion_count += 1
	if actual != expected:
		_record(false, "%s (got %s, expected %s)" % [message, actual, expected])


func assert_almost_eq(
	actual: float, expected: float, tolerance: float = 1e-6, message: String = ""
) -> void:
	assertion_count += 1
	# NaN compares false against everything, so a NaN result would silently
	# pass a naive abs(actual - expected) <= tolerance check.
	if not (is_finite(actual) and is_finite(expected)):
		_record(false, "%s (non-finite value: got %s, expected %s)" % [message, actual, expected])
		return
	if absf(actual - expected) > tolerance:
		_record(
			false,
			"%s (got %.6f, expected %.6f +/- %.6f)" % [message, actual, expected, tolerance]
		)


func assert_vector_approx(
	actual: Vector3, expected: Vector3, tolerance: float = 1e-4, message: String = ""
) -> void:
	assertion_count += 1
	for component: float in [actual.x, actual.y, actual.z, expected.x, expected.y, expected.z]:
		if not is_finite(component):
			_record(false, "%s (non-finite vector: got %s, expected %s)" % [message, actual, expected])
			return
	if actual.distance_to(expected) > tolerance:
		_record(false, "%s (got %s, expected %s)" % [message, actual, expected])


func _record(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
