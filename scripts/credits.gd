class_name Credits
extends RefCounted
## PURE data for the Credits page (menu.gd _screen_credits). Every asset LICENSES.md marks "credit required"
## must be listed here: add the row when the asset goes in. Asset authors' names
## stay as they write them; the team's are CSV keys (spelled per language).

## [role key, name (key)]
const TEAM := [
	["CRED_LEAD", "CRED_NAME_LEAD"],
	["CRED_ART", "CRED_NAME_ART"],
	["CRED_DEV", "Claude (Anthropic)"],
]

## CC-BY 3.0 props: [author, [[title as published, source page, changed by us beyond its size], ...]]
const CC_BY := [
	["jeremy", [
		["Briefcase", "poly.pizza/m/8j8-b-RqJ76", false],
		["Purse", "poly.pizza/m/2dTPEuZyLyJ", true],
		["Toolbox", "poly.pizza/m/20JcnkCnbAc", false]]],
	["Poly by Google", [
		["Camera", "poly.pizza/m/0nfSsetwy0Z", false],
		["Coffee cup", "poly.pizza/m/fIuM_PW5prV", false],
		["Walking stick", "poly.pizza/m/91iXx7Bqnrq", false]]],
	["Gabriel Valdivia", [["Selfie Stick", "poly.pizza/m/afItoGCR6WR", false]]],
	["J-Toastie", [["Sunglasses", "poly.pizza/m/jfVp7cW8E5", true]]],
]

## Freesound authors (all CC0: a thank-you, not a duty), from LICENSES.md, A to Z.
const FREESOUND := [
	"Alxy", "Brett+Butter", "brunoboselli", "dhallcomposer", "Jace", "Jakegwizdak", "Jofae", "Kinoton",
	"Kostrava", "kyles", "ListenTonyBoy", "magnuswaker", "midimagician", "MirkaElina", "ninebilly",
	"Nox_Sound", "peepholecircus", "qubodup", "Resaural", "rnl", "SamsterBirdies", "sevenbsb",
	"Tim_Verberne", "TRP", "typeoo", "warrenXG", "WryFighter", "Zott820",
]
const CC_BY_URL := "creativecommons.org/licenses/by/3.0"


## The engine's own licence (MIT: its text has to come with the game), then the parts inside the engine:
## who made them, and the full text of each licence they use. Blocks of text, so no single label gets huge.
static func engine_licences() -> PackedStringArray:
	var out := PackedStringArray([Engine.get_license_text().strip_edges()])
	for c: Dictionary in Engine.get_copyright_info():
		var lines := PackedStringArray([str(c.name)])
		for part: Dictionary in c.parts:
			for who: String in part.copyright:
				lines.append("© " + who)
			lines.append(str(part.license))
		out.append("\n".join(lines))
	var texts := Engine.get_license_info()
	for id: String in texts:
		out.append(id + "\n\n" + str(texts[id]).strip_edges())
	return out
