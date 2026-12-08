class_name Plural
## Number + noun in the current language: "21 поверх", "3 поверхи", "5 поверхів", "1 floor".
## The word forms live in i18n/strings.csv under WORD_* keys, separated by "|":
## en "one|other", uk/ru "one|few|many" (1, 21, 101 / 2-4, 22-24 / 0, 5-20, 25...).
## Usage: tr("NAV_UP") % Plural.n(floors, "WORD_FLOORS")


static func n(count: int, word_key: String) -> String:
	return "%d %s" % [count, word(count, word_key)]


static func word(count: int, word_key: String) -> String:
	var forms := TranslationServer.translate(word_key).split("|")
	return forms[clampi(index(count, TranslationServer.get_locale()), 0, forms.size() - 1)]


## A translated text with a man's and a woman's form, "Паливний скнара|Паливна скнара": the one for
## the driver (Models.is_female(look)). Text without "|" is the same for both.
static func gender(text: String, female: bool) -> String:
	var forms := text.split("|")
	return forms[1] if female and forms.size() > 1 else forms[0]


## Which form to use: 0 = one, 1 = few (or "other" in English), 2 = many.
static func index(count: int, locale: String) -> int:
	var a := absi(count)
	if locale.begins_with("uk") or locale.begins_with("ru"):
		if a % 10 == 1 and a % 100 != 11:
			return 0
		if a % 10 >= 2 and a % 10 <= 4 and (a % 100 < 12 or a % 100 > 14):
			return 1
		return 2
	return 0 if a == 1 else 1
