## The select screen's roster (data/roster.json, docs/RELEASE_PLAN.md).
extends TestCase

func test_release_roster_uses_stand_ins_in_order() -> void:
	var ids := CharacterDB.selectable_ids()
	check(ids.size() >= 3, "at least the three playable fighters: %s" % str(ids))
	check(ids.size() <= 6, "never more than the six launch fighters: %s" % str(ids))
	for id: String in ids:
		check(CharacterDB.get_character(id) != null, "%s must load" % id)
	# hamza (shadow) first, ali (ryokan) second, bashir (titan) third, until they get their own JSONs
	var expected: Array = []
	for pair: Array in [["hamza", "shadow"], ["ali", "ryokan"], ["bashir", "titan"]]:
		expected.append(pair[0] if CharacterDB.get_character(pair[0]) != null else pair[1])
	eq(ids.slice(0, 3), expected)

func test_all_fighters_lists_every_character() -> void:
	eq(CharacterDB.selectable_ids(true), CharacterDB.ids())
