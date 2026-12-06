class_name Rules
extends RefCounted
## Creative mode and the tutorial: which game systems are on. A normal career has every rule on;
## a creative career saves its own set (and can change it from the pause menu); the tutorial
## switches them on lesson by lesson. `GameState.rule(id)` is what the systems ask.
##
## Each rule: id, the menu group it sits in. Its texts are RULE_<ID> / RULE_<ID>_DESC in the CSV.

const LIST := [
	{"id": "fuel", "group": "driver"},      # off: the tank never empties
	{"id": "hunger", "group": "driver"},    # off: the driver never gets hungry
	{"id": "fatigue", "group": "driver"},   # off: never tired (sleeping still skips time)
	{"id": "rage", "group": "driver"},      # off: never furious
	{"id": "lease", "group": "money"},      # off: no daily lease (a totalled car's debt is still paid off)
	{"id": "tolls", "group": "money"},      # off: the Crown is free to fly in
	{"id": "firing", "group": "money"},     # off: no firing (strikes, rating) and no jail: the career goes on
	{"id": "goal", "group": "money"},       # off: no win at the goal, an endless career
	{"id": "police", "group": "world"},     # off: no Sky Patrol at all
	{"id": "traffic", "group": "world"},    # off: empty skies
	{"id": "damage", "group": "world"},     # off: the taxi can't be damaged
	{"id": "patience", "group": "world"},   # off: passengers wait and ride without losing patience
]
const GROUPS := ["driver", "money", "world"]
const START_MONEY := [Economy.START_MONEY, 25000, 75000]   # creative: the money a career starts with

## Presets for the creative setup screen: rules switched OFF (everything else on) and the start money.
const PRESETS := {
	"standard": {"off": [], "money": Economy.START_MONEY},
	"relaxed": {"off": ["hunger", "fatigue", "rage", "lease", "firing", "tolls"], "money": 25000},
	"sandbox": {"off": ["fuel", "hunger", "fatigue", "rage", "lease", "tolls", "firing", "goal", "police",
		"damage", "patience"], "money": 75000},
}


## Every rule on (a normal career).
static func all_on() -> Dictionary:
	var d := {}
	for r: Dictionary in LIST:
		d[r.id] = true
	return d


static func preset(name: String) -> Dictionary:
	var d := all_on()
	for id: String in PRESETS[name].off:
		d[id] = false
	return d


## The preset a set of rules matches, or "" (custom).
static func preset_of(rules: Dictionary, money: int) -> String:
	for name: String in PRESETS:
		if int(PRESETS[name].money) == money and preset(name) == normalized(rules):
			return name
	return ""


## Fills in rules a save doesn't have (added in later versions): on.
static func normalized(rules: Dictionary) -> Dictionary:
	var d := all_on()
	for id: String in d:
		if rules.has(id):
			d[id] = bool(rules[id])
	return d


## How many rules are off ("3 rules off" on the career card).
static func count_off(rules: Dictionary) -> int:
	var n := 0
	for id: String in normalized(rules):
		if not normalized(rules)[id]:
			n += 1
	return n
