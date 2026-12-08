## Adaptive CPU: skill blends difficulty levels; MatchSim eases the CPU after the human loses a round.
extends TestCase

func test_skill_blends_levels() -> void:
	eq(AIController.cfg_for_skill(0.0), AIController.DIFFICULTIES["EASY"])
	eq(AIController.cfg_for_skill(-1.0), AIController.DIFFICULTIES["BEGINNER"])
	eq(AIController.cfg_for_skill(3.0), AIController.DIFFICULTIES["BRUTAL"])
	var half := AIController.cfg_for_skill(0.5)
	check(half["block_chance"] > 0.3 and half["block_chance"] < 0.6, "0.5 should sit between EASY and MEDIUM")
	check(half["reaction_frames"] is int, "frame counts stay integers")

func test_named_difficulty_sets_skill() -> void:
	eq(AIController.new(ch("ryokan"), "HARD", 1).skill, 2.0)
	eq(AIController.new(ch("ryokan"), "BEGINNER", 1).skill, -1.0)
	eq(AIController.new(ch("ryokan"), 0.75, 1).skill, 0.75)

func _round_over(m: MatchSim, winner: int, human_health_frac := 0.3) -> void:
	m.phase = MatchSim.Phase.FIGHT
	m.f1.health = int(m.f1.max_health * human_health_frac)
	m._end_round(winner)
	m.next_round()

func test_cpu_eases_after_human_loses_a_round() -> void:
	var m := MatchSim.new(ch("hamza"), ch("ali"))
	m.ai2 = AIController.new(m.f2.character, "MEDIUM", 3)
	m.adaptive_cpu = true
	_round_over(m, 2)
	eq(m.ai2.skill, 1.0 + MatchSim.ADAPT_LOSS_STEP)

func test_cpu_tightens_after_an_easy_human_win() -> void:
	var m := MatchSim.new(ch("hamza"), ch("ali"))
	m.ai2 = AIController.new(m.f2.character, "MEDIUM", 3)
	m.adaptive_cpu = true
	_round_over(m, 1, 0.9)
	eq(m.ai2.skill, 1.0 + MatchSim.ADAPT_EASY_WIN_STEP)
	var before := m.ai2.skill
	_round_over(m, 1, 0.2)            # a close win changes nothing
	eq(m.ai2.skill, before)

func test_not_adaptive_unless_asked_or_cpu_vs_cpu() -> void:
	var m := MatchSim.new(ch("hamza"), ch("ali"))
	m.ai2 = AIController.new(m.f2.character, "MEDIUM", 3)
	_round_over(m, 2)
	eq(m.ai2.skill, 1.0)
	var c := MatchSim.new(ch("hamza"), ch("ali"))
	c.ai1 = AIController.new(c.f1.character, "MEDIUM", 3)
	c.ai2 = AIController.new(c.f2.character, "MEDIUM", 4)
	c.adaptive_cpu = true
	_round_over(c, 2)
	eq(c.ai2.skill, 1.0)

func test_skill_floor_is_beginner() -> void:
	var m := MatchSim.new(ch("hamza"), ch("ali"))
	m.ai2 = AIController.new(m.f2.character, "EASY", 3)
	m.adaptive_cpu = true
	for k in 6:
		_round_over(m, 2)
	eq(m.ai2.skill, AIController.SKILL_MIN)
