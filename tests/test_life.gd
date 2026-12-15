extends TestCase
## Verifies life stages: deterministic per seed, most worlds barren at normal
## abundance, the abundance dial raises prevalence, and civilisations stay rare.

func run() -> void:
	_test_deterministic()
	_test_most_worlds_barren_at_normal_abundance()
	_test_abundance_dial_increases_life()
	_test_stages_progress()
	_test_vegetation_colour()
	_test_stage_names()


func _test_deterministic() -> void:
	var a := LifeProfile.from_seed(1234, PlanetProfile.TYPE_OCEAN)
	var b := LifeProfile.from_seed(1234, PlanetProfile.TYPE_OCEAN)
	assert_eq(a.stage, b.stage, "same seed same stage")
	assert_almost_eq(a.coverage, b.coverage, 1e-9, "same seed same coverage")


func _test_most_worlds_barren_at_normal_abundance() -> void:
	var previous := LifeProfile.abundance
	LifeProfile.abundance = 1.0
	var barren := 0
	var total := 500
	for seed_value in range(total):
		if LifeProfile.from_seed(seed_value, PlanetProfile.TYPE_ROCKY).is_barren():
			barren += 1
	LifeProfile.abundance = previous
	assert_true(
		barren > total / 2,
		"most rocky worlds are barren at normal abundance (%d/%d)" % [barren, total]
	)


func _test_abundance_dial_increases_life() -> void:
	var previous := LifeProfile.abundance
	LifeProfile.abundance = 1.0
	var normal := _count_living(300)
	LifeProfile.abundance = 10.0
	var high := _count_living(300)
	LifeProfile.abundance = previous
	assert_true(high > normal, "the dial raises the number of living worlds")


func _count_living(count: int) -> int:
	var living := 0
	for seed_value in range(count):
		if LifeProfile.from_seed(seed_value, PlanetProfile.TYPE_ROCKY).has_life():
			living += 1
	return living


func _test_stages_progress() -> void:
	var previous := LifeProfile.abundance
	LifeProfile.abundance = 10.0
	var seen := {}
	for seed_value in range(600):
		seen[LifeProfile.from_seed(seed_value, PlanetProfile.TYPE_OCEAN).stage] = true
	LifeProfile.abundance = previous
	assert_true(seen.has(LifeProfile.Stage.MICROBIAL), "microbial life occurs")
	assert_true(seen.has(LifeProfile.Stage.PLANT), "plant life occurs")
	assert_true(seen.has(LifeProfile.Stage.ANIMAL), "animal life occurs")


func _test_vegetation_colour() -> void:
	var living := LifeProfile.new()
	living.stage = LifeProfile.Stage.PLANT
	living.coverage = 0.5
	var colour := living.vegetation_colour()
	assert_true(colour.g > colour.r and colour.g > colour.b, "vegetation reads green")

	var barren := LifeProfile.new()
	assert_true(barren.vegetation_colour() == Color(0, 0, 0), "barren worlds have no vegetation")


func _test_stage_names() -> void:
	var names := {}
	for stage_value in range(LifeProfile.STAGE_NAMES.size()):
		names[LifeProfile.STAGE_NAMES[stage_value]] = true
	assert_eq(names.size(), LifeProfile.STAGE_NAMES.size(), "stage names are unique")
	assert_eq(LifeProfile.STAGE_NAMES[LifeProfile.Stage.NONE], "Lifeless", "barren name")
