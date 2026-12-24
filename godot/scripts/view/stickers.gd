## The sticker album: after every fight, won or lost, your opponent gives you one of their stickers (three each,
## one each for the story's last two). A repeat only counts up. Pictures: assets/stickers/<id>.svg, drawn on a round
## badge in the owner's colour. View only; SaveData keeps how many of each the player has.
class_name Stickers
extends RefCounted

const DIR := "res://assets/stickers"
const SETS := {
	"hamza": ["kite", "spool", "pigeon"],
	"ali": ["black_belt", "teapot", "mountain"],
	"bashir": ["mace", "lassi", "turban"],
	"sana": ["cricket", "helmet", "rickshaw"],
	"palwasha": ["racquet", "naan", "truck"],
	"mahnaz": ["boat", "turtle", "shell"],
	"pahar": ["trophy"],
	"jalal": ["tv"],
}
const NAMES := {
	"kite": "PATANG", "spool": "CHARKHI", "pigeon": "KABOOTAR", "black_belt": "BLACK BELT", "teapot": "CHAINAK",
	"mountain": "CHILTAN", "mace": "GURZ", "lassi": "LASSI", "turban": "PAGG", "cricket": "BAT & BALL",
	"helmet": "HELMET", "rickshaw": "RICKSHAW", "racquet": "RACQUET", "naan": "NAAN", "truck": "TRUCK ART",
	"boat": "KASHTI", "turtle": "KACHHUA", "shell": "SEEPI", "trophy": "TROPHY", "tv": "TV SHOW",
}


static func all() -> Array[String]:
	var out: Array[String] = []
	for who: String in SETS:
		for id: String in SETS[who]:
			out.append(id)
	return out


static func owner_of(sticker: String) -> String:
	for who: String in SETS:
		if (SETS[who] as Array).has(sticker):
			return who
	return ""


## What `opponent` gives next: the one of theirs you have fewest of, in order ("" for a fighter without a set).
static func next_from(opponent: String, owned: Dictionary) -> String:
	var best := ""
	for id: String in SETS.get(opponent, []):
		if best == "" or int(owned.get(id, 0)) < int(owned.get(best, 0)):
			best = id
	return best


static func texture(sticker: String) -> Texture2D:
	var path := "%s/%s.svg" % [DIR, sticker]
	return load(path) if ResourceLoader.exists(path) else null


## One badge on `ci` (its transform is left at `base`). `tex` comes from texture(), loaded before drawing.
static func draw_badge(ci: CanvasItem, sticker: String, tex: Texture2D, center: Vector2, radius: float,
		tilt := 0.0, base := Transform2D.IDENTITY) -> void:
	var c := CharacterDB.get_character(owner_of(sticker))
	var col := c.color("accent", UiKit.GOLD) if c else UiKit.GOLD
	ci.draw_set_transform_matrix(base * Transform2D(tilt, center))
	ci.draw_circle(Vector2(4, 6) * radius / 60.0, radius, Color(0, 0, 0, 0.4))
	ci.draw_circle(Vector2.ZERO, radius, Color.WHITE)
	ci.draw_circle(Vector2.ZERO, radius * 0.9, col.lightened(0.45))
	if tex:
		var s := radius * 1.36
		ci.draw_texture_rect(tex, Rect2(-s / 2.0, -s / 2.0, s, s), false)
	ci.draw_set_transform_matrix(base)


## An empty place in the album: a dashed ring.
static func draw_empty(ci: CanvasItem, center: Vector2, radius: float) -> void:
	ci.draw_circle(center, radius, Color(0, 0, 0, 0.3))
	for i in 14:
		var a := i * TAU / 14.0
		ci.draw_arc(center, radius - 2.0, a, a + TAU / 28.0, 6, Color(1, 1, 1, 0.45), 3.0)
