class_name Plates
## Number plates for the player's taxi: mostly puns, sometimes a plain city code.
## Every new car (new game, or the leasing company's replacement after a total loss) gets a new one.
## In-world signage, so it stays in English like the neon signs.

const PUNS := [
	"FARE PLAY", "UP 4 HIRE", "HAIL YES", "SMOG DOG", "AIR HEAD", "FLOOR IT", "CLOUD 9",
	"LIFT OFF", "NOT MINE", "OWE 600", "IN DEBT", "LEASED", "TIP ME", "METER ON", "LO VIS",
	"R U LOST", "BRB SMOG", "HOVR ME", "SKY HI", "FOG OFF", "NO BRAKES", "DENT ME",
	"CAB SAV", "TAXI MAX", "FLY GUY", "LIFT ME", "GO UP", "UP N UP", "SOOT YA", "HI FARE",
	"NEW-ISH", "STILL NEW", "WAS NEW", "2 HIGH", "B4 RUSH", "FASTEN UP",
]
const LETTERS := "ABCDEFHKMNPRSTVXYZ"


static func random() -> String:
	if randf() < 0.7:
		return PUNS.pick_random()
	var code := ""
	for i in 2:
		code += LETTERS[randi() % LETTERS.length()]
	return "%s-%04d" % [code, randi() % 10000]
