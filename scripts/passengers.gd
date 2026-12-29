class_name Passengers
## The ten passenger types (docs/voice_scripts_decisions.md): who they look like, how often they ride,
## and where their spoken lines are. PURE data + lookups; fares.gd plays the rules, RideTalk the lines.
##
## Lines live in i18n/strings.csv as PAX_<TYPE>_<PART>_<n>[_A|_B][_P2|_D][_TO_M|_TO_F] and SELF_<MOMENT>_<n>;
## voice takes in assets/audio/voice/<lang>/<key lower-case>[_m|_f].mp3 (passenger lines by the passenger's
## gender, _D and SELF_ lines by the driver's, the couple's without a suffix).

## Model looks (Models.PEOPLE): 0 M_Casual_2, 1 M_Casual_Hoodie, 2 M_Suit, 3 M_Beach, 4 M_Punk, 5 M_Worker,
## 6 F_Casual, 7 F_Formal, 8 F_Suit, 9 F_Punk, 10 F_Worker. Weight = share of offers (see pick()).
const TYPES := {
	"EXEC": {"m": [2], "f": [8], "weight": 12.0, "style": Models.STYLE_EXEC},
	"TOURIST": {"m": [0, 3], "f": [6], "weight": 11.0},
	"VIP": {"m": [2], "f": [7, 8], "weight": 0.0, "style": Models.STYLE_VIP},        # only rides that start or end in the Crown (pick()); him in the suit only (owner)
	"PARTIER": {"m": [1, 4], "f": [7, 9], "weight": 0.0, "style": Models.STYLE_PARTIER}, # only at night (pick())
	"SHADY": {"m": [1], "f": [6], "weight": 7.0, "style": Models.STYLE_HOOD},   # hoodie models, hood up, shades
	"COUPLE": {"m": [0, 1, 4], "f": [6, 7, 9], "weight": 7.0},   # two of these (couple_kind)
	"ELDER": {"m": [0], "f": [6], "weight": 9.0, "hair": [3], "style": Models.STYLE_ELDER},
	"ANDROID": {"m": [0, 4], "f": [6, 9], "weight": 6.0, "style": Models.STYLE_ANDROID},
	"STREAMER": {"m": [1, 3], "f": [6, 7], "weight": 9.0},
	"WORKER": {"m": [5], "f": [10], "weight": 11.0, "hair": [0]},
}
## The driver's models in the new-career look step (owner's picks, 2026-12-10).
const DRIVER_MODELS: Array[int] = [0, 1, 2, 3, 4, 6, 7, 8, 9]
const VIP_WEIGHT := 40.0          # a Crown ride: mostly Crown residents
const PARTIER_WEIGHT := 14.0      # at night
const NIGHT_FROM := 21.0          # hours: the partiers' night
const NIGHT_TO := 5.0
## Boarding lines said on the stairs, outside, because they make no sense once seated (owner, 2026-12-15); all
## the others play in the cab close-up that follows (Fares._cab_scene). True = the line's seated gestures
## still play in the close-up, silently (the VIP feels the seat and looks at their fingertips).
const SAID_OUTSIDE := {"PAX_VIP_BOARD_2": true}   # (the only one: owner)
## Driver replies said word for word in every language as another line: they play that line's takes (one
## "Oh boy" for all, no duplicate takes; tools/make_voices.ps1 reads this list and skips them).
const SHARED_TAKES := {
	"PAX_TOURIST_BOARD_2_B_D": "PAX_TOURIST_BOARD_1_B_D", "PAX_TOURIST_BOARD_2_C_D": "PAX_TOURIST_BOARD_1_C_D",
	"PAX_PARTIER_BOARD_1_B_D": "PAX_TOURIST_BOARD_1_B_D", "PAX_PARTIER_BOARD_1_C_D": "PAX_TOURIST_BOARD_1_C_D",
	"PAX_PARTIER_BOARD_2_B_D": "PAX_TOURIST_BOARD_1_B_D", "PAX_PARTIER_BOARD_2_C_D": "PAX_TOURIST_BOARD_1_C_D",
	"PAX_PARTIER_BOARD_3_B_D": "PAX_TOURIST_BOARD_1_B_D", "PAX_PARTIER_BOARD_3_C_D": "PAX_TOURIST_BOARD_1_C_D",
	"PAX_STREAMER_BOARD_1_B_D": "PAX_TOURIST_BOARD_1_B_D", "PAX_STREAMER_BOARD_1_C_D": "PAX_TOURIST_BOARD_1_C_D",
	"PAX_STREAMER_BOARD_2_B_D": "PAX_TOURIST_BOARD_1_B_D", "PAX_STREAMER_BOARD_2_C_D": "PAX_TOURIST_BOARD_1_C_D",
	"PAX_STREAMER_BOARD_3_B_D": "PAX_TOURIST_BOARD_1_B_D", "PAX_STREAMER_BOARD_3_C_D": "PAX_TOURIST_BOARD_1_C_D",
	"PAX_ANDROID_BOARD_2_B_D": "PAX_ANDROID_BOARD_1_B_D",
	"PAX_PARTIER_BOARD_2_E_D": "PAX_PARTIER_BOARD_1_E_D", "PAX_PARTIER_BOARD_3_E_D": "PAX_PARTIER_BOARD_1_E_D",
	"PAX_STREAMER_BOARD_2_E_D": "PAX_TOURIST_BOARD_2_E_D",
}

const PARTS := ["BOARD", "TALK1", "TALK2", "TALK3", "TALK4", "TALK5", "TALK6", "ROUGH", "GOOD", "BAD", "POLICE"]

static var _cache := {}


## A type for a new offer. `crown`: the ride starts or ends in the Crown; `hour`: the game clock; `but`: not this one.
static func pick(rng: RandomNumberGenerator, crown: bool, hour: float, but := "") -> String:
	var night := hour >= NIGHT_FROM or hour < NIGHT_TO
	var total := 0.0
	var weights := {}
	for t: String in TYPES:
		var w: float = TYPES[t].weight
		if t == "VIP":
			w = VIP_WEIGHT if crown else 0.0
		elif t == "PARTIER":
			w = PARTIER_WEIGHT if night else 0.0
		elif t == "WORKER" and night:
			w *= 1.5
		if t == but:
			continue
		weights[t] = w
		total += w
	var r := rng.randf() * total
	for t: String in weights:
		r -= float(weights[t])
		if r <= 0.0:
			return t
	return "WORKER" if but != "WORKER" else "EXEC"


## Skin tones / hair colours (Models.SKINS / HAIRS) a type may have; "skin" / "hair" in TYPES override.
## Owner's picks from export/look_picker.html (2026-12-10): every skin tone for everyone; hair: own, black,
## dark brown, blond, auburn (grey only for the elders, workers keep their own).
const SKIN_ALL := [0, 1, 2, 3, 4, 5, 6]
const HAIR_DEFAULT := [0, 1, 2, 4, 5]


## A look (Models.make_look: model + skin + hair + outfit) for a passenger of `type`: a woman's when `female`.
static func look(rng: RandomNumberGenerator, type: String, female: bool) -> int:
	var t: Dictionary = TYPES[type]
	var list: Array = t["f" if female else "m"]
	var skins: Array = t.get("skin", SKIN_ALL)
	var hairs: Array = t.get("hair", HAIR_DEFAULT)
	return Models.make_look(int(list[rng.randi() % list.size()]), int(skins[rng.randi() % skins.size()]),
		int(hairs[rng.randi() % hairs.size()]), rng.randi_range(1, 9999),   # outfit: random clothes colours
		int(t.get("style", 0)))


## Farewell shows the rider's first name and an initial (not their type: you find out at the pickup).
## Each name: [en, uk, ru]. Made-up everyday names, nobody famous.
const NAMES_F := [
	["Mira", "Міра", "Мира"], ["Lena", "Лена", "Лена"], ["Ada", "Ада", "Ада"], ["Nadia", "Надія", "Надя"],
	["Kira", "Кіра", "Кира"], ["Sofia", "Софія", "София"], ["Yara", "Яра", "Яра"], ["Zoya", "Зоя", "Зоя"],
	["Ines", "Інес", "Инес"], ["Talia", "Талія", "Талия"], ["Rosa", "Роза", "Роза"], ["Vera", "Віра", "Вера"],
	["Lina", "Ліна", "Лина"], ["Maya", "Мая", "Майя"], ["Olena", "Олена", "Алёна"], ["Nina", "Ніна", "Нина"],
	["Eva", "Єва", "Ева"], ["Dana", "Дана", "Дана"], ["Ira", "Іра", "Ира"], ["Hana", "Хана", "Хана"],
	["Marta", "Марта", "Марта"], ["Oksana", "Оксана", "Оксана"], ["Leila", "Лейла", "Лейла"], ["Tess", "Тесс", "Тесс"],
]
const NAMES_M := [
	["Leo", "Лео", "Лео"], ["Max", "Макс", "Макс"], ["Taras", "Тарас", "Тарас"], ["Ivan", "Іван", "Иван"],
	["Oscar", "Оскар", "Оскар"], ["Dmytro", "Дмитро", "Дмитрий"], ["Kai", "Кай", "Кай"], ["Marco", "Марко", "Марко"],
	["Felix", "Фелікс", "Феликс"], ["Yuri", "Юрій", "Юрий"], ["Omar", "Омар", "Омар"], ["Bogdan", "Богдан", "Богдан"],
	["Theo", "Тео", "Тео"], ["Mykola", "Микола", "Николай"], ["Andre", "Андре", "Андре"], ["Ruslan", "Руслан", "Руслан"],
	["Sami", "Самі", "Сами"], ["Victor", "Віктор", "Виктор"], ["Pavlo", "Павло", "Павел"], ["Ezra", "Езра", "Эзра"],
	["Artem", "Артем", "Артём"], ["Nico", "Ніко", "Нико"], ["Hugo", "Юго", "Юго"], ["Stepan", "Степан", "Степан"],
]
const INITIALS := [   # surname initials, [latin, cyrillic]
	["K", "К"], ["M", "М"], ["S", "С"], ["T", "Т"], ["B", "Б"], ["D", "Д"], ["L", "Л"], ["N", "Н"],
	["O", "О"], ["P", "П"], ["R", "Р"], ["V", "В"], ["Z", "З"], ["A", "А"], ["F", "Ф"], ["Y", "Я"],
]


## A random rider name: {f, i, s} (woman's name, name index, initial index); shown by name_text().
static func random_name(rng: RandomNumberGenerator, female: bool) -> Dictionary:
	var names := NAMES_F if female else NAMES_M
	return {"f": female, "i": rng.randi() % names.size(), "s": rng.randi() % INITIALS.size()}


## "Mira K." / "Міра К." in the current language.
static func name_text(n: Dictionary) -> String:
	if n.is_empty():
		return ""
	var lang := 0
	var loc := TranslationServer.get_locale()
	if loc.begins_with("uk"):
		lang = 1
	elif loc.begins_with("ru"):
		lang = 2
	var names := NAMES_F if bool(n.f) else NAMES_M
	var first: Array = names[int(n.i) % names.size()]
	var initial: Array = INITIALS[int(n.s) % INITIALS.size()]
	return "%s %s." % [first[lang], initial[0 if lang == 0 else 1]]


## Whether the key exists in the translation table (every key is in all three languages).
static func has_key(key: String) -> bool:
	return TranslationServer.translate(key) != key


## The beats of one part of a type: BOARD/ROUGH/GOOD/BAD/POLICE = one beat per variant (n), a beat being its
## lines in order (_A, _B...); TALK1/TALK2 = one beat, the whole conversation in order. Both _TO_M and
## _TO_F keys are listed: lines() keeps the one for the driver.
static func beats(type: String, part: String) -> Array:
	var id := type + "_" + part
	if _cache.has(id):
		return _cache[id]
	var out: Array = []
	var talk := part.begins_with("TALK")
	var conversation: Array = []
	for n in range(1, 13):
		var keys: Array = []
		var prefix := "PAX_%s_%s_%d" % [type, part, n]
		for letter in ["", "_A", "_B", "_C", "_E"]:
			for who in ["", "_P2", "_D"]:
				for to in ["", "_TO_M", "_TO_F"]:
					var k: String = prefix + letter + who + to
					if has_key(k):
						keys.append(k)
		if keys.is_empty():
			if n > 1:
				break
			continue
		if talk:
			conversation.append_array(keys)
		else:
			out.append(keys)
	if talk and not conversation.is_empty():
		out.append(conversation)
	_cache[id] = out
	return out


## Self-talk keys of a moment (SELF_CROWN_1...).
static func self_keys(moment: String) -> Array:
	var id := "SELF_" + moment
	if _cache.has(id):
		return _cache[id]
	var out: Array = []
	for n in range(1, 13):
		var k := "SELF_%s_%d" % [moment, n]
		if not has_key(k):
			break
		out.append(k)
	_cache[id] = out
	return out


## The lines of a beat ready to play: {key, voice, text, who}. Keeps the _TO_M / _TO_F line that fits
## the driver, and of several driver answers in a row (the couple's "pick a side") plays one at random.
## who: "pax", "pax2" (the couple's second speaker) or "driver". `couple`: "mf" (he is P1, she is P2),
## "mm" or "ff"; `partner_same`: the rider's partner is the same sex as them (line()).
static func lines(keys: Array, pax_female: bool, driver_female: bool, couple := "mf",
		partner_same := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var said := -1   # the last of the driver answers in a row already dealt with
	for i in keys.size():
		var k: String = keys[i]
		if k.ends_with("_TO_M") and driver_female or k.ends_with("_TO_F") and not driver_female:
			continue
		var base := k.trim_suffix("_TO_M").trim_suffix("_TO_F")
		if base.ends_with("_D"):
			if i <= said:
				continue
			var from := i
			said = i
			while not k.contains("_TO_") and said + 1 < keys.size() and str(keys[said + 1]).ends_with("_D"):
				said += 1
			k = keys[randi_range(from, said)]
		out.append(line(k, pax_female, driver_female, couple, partner_same))
	return out


## One line: its voice take id, its caption in the speaker's gender, and who says it.
## Couples (`couple` "mm" / "ff", docs/diversity_draft.md): the speaker whose sex differs from the usual
## man + woman pair has its own takes (<key>_mm / <key>_ff), and a line whose uk/ru words change with the
## pair has its own row <KEY>_MM / <KEY>_FF (and its own take). `partner_same`: a line about the rider's
## husband or wife has a <KEY>_SAME row for a same-sex partner (take <key>_same_m / _f).
static func line(key: String, pax_female: bool, driver_female: bool, couple := "mf",
		partner_same := false) -> Dictionary:
	var base := key.trim_suffix("_TO_M").trim_suffix("_TO_F")
	var who := "pax"
	var female := pax_female
	var text_key := key
	var voice := key.to_lower()
	if key.begins_with("SELF_") or base.ends_with("_D"):
		who = "driver"
		female = driver_female
		# A reply about the rider's husband or wife ("She wasn't wrong"): its <KEY>_HE row when that's a husband
		if not key.begins_with("SELF_") and has_key(key + "_HE") and pax_female != partner_same:
			text_key = key + "_HE"
			voice = text_key.to_lower()
		else:
			var take := str(SHARED_TAKES.get(key, key))
			if pax_female and has_key(take + "_SHE"):   # about the rider, a woman ("Оце набралась")
				take += "_SHE"
				text_key = take
			voice = take.to_lower()
		voice += "_f" if female else "_m"
	elif key.begins_with("PAX_COUPLE_"):
		var p2 := base.ends_with("_P2")
		who = "pax2" if p2 else "pax"
		female = couple != "mm" if p2 else couple == "ff"
		if couple != "mf":
			var own := has_key(key + "_" + couple.to_upper())
			if own:
				text_key = key + "_" + couple.to_upper()
			if own or female != p2:   # a voice of the other sex than in the usual pair, or new words
				voice += "_" + couple
	else:
		if partner_same and has_key(key + "_SAME"):
			text_key = key + "_SAME"
			voice = text_key.to_lower()
		voice += "_f" if female else "_m"
	var text := Plural.gender(TranslationServer.translate(text_key), female)
	return {"key": key, "voice": voice, "text": text, "who": who}
