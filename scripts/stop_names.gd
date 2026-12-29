class_name StopNames
extends RefCounted
## Names and street addresses for pickup / drop-off stops and food stalls. All names are made up.
## Names and addresses are stored as data ({set, i} / {owner, shop} / {tf, ts}) and turned into
## text when shown, in the current language, so switching language (menu Settings) updates them.
##
## Street grid: north-south streets are numbered Avenues (North/South of the city centre),
## east-west streets are numbered Streets (West/East). House numbers count along the street,
## 100 per block, like a real grid city.

# Each name set: English, Ukrainian, Russian (same order).
const SETS := {
	"smog": [
		["Old Wu's Dumplings", "Rustline Pawn", "Smog Hollow Motel", "Lower Deck Clinic", "Grit & Gin",
		"The Filter Exchange", "The Blind Owl", "Night Market 9", "Dockside Repairs", "Lanternfish Karaoke",
		"Synth Scrapyard", "Ma Bao's Laundry", "Deep Shaft Gym", "The Murk Lounge", "Copper Kettle Diner",
		"Last Breath Bar", "Gutterlight Tattoo", "Bottom Floor Bingo", "Sump Street Shelter",
		"Fogwalker Hostel", "Rat King Arcade", "Second Lung Pharmacy"],
		["Вареники старого Ву", "Ломбард «Іржава лінія»", "Мотель «Смогова западина»", "Клініка «Нижня палуба»",
		"Бар «Пісок і джин»", "Обмін фільтрів", "Бар «Сліпа сова»", "Нічний ринок 9", "Ремонт «Біля доку»",
		"Караоке «Риба-ліхтар»", "Звалище синтів", "Пральня матінки Бао", "Спортзал «Глибока шахта»",
		"Лаунж «Морок»", "Закусочна «Мідний чайник»", "Бар «Останній подих»", "Тату-салон «Світло з канави»",
		"Бінго «Нижній поверх»", "Притулок на Відстійній", "Хостел «Туманохід»", "Аркада «Щурячий король»",
		"Аптека «Друга легеня»"],
		["Пельмени старого Ву", "Ломбард «Ржавая линия»", "Мотель «Смоговая низина»", "Клиника «Нижняя палуба»",
		"Бар «Песок и джин»", "Обмен фильтров", "Бар «Слепая сова»", "Ночной рынок 9", "Ремонт «У дока»",
		"Караоке «Рыба-фонарь»", "Свалка синтов", "Прачечная мамаши Бао", "Спортзал «Глубокая шахта»",
		"Лаунж «Мрак»", "Закусочная «Медный чайник»", "Бар «Последний вздох»", "Тату-салон «Свет из канавы»",
		"Бинго «Нижний этаж»", "Приют на Отстойной", "Хостел «Туманоход»", "Аркада «Крысиный король»",
		"Аптека «Второе лёгкое»"],
	],
	"lanes": [
		["Mama Linh's Noodles", "Jade Tea House", "Farewell Driver Hub", "Velvet Room", "Orbit Optics",
		"Neon Moth Cinema", "Quanta Data Center", "Midline General Hospital", "Pixel Palace Arcade",
		"Lucky 600 Casino", "Capsule Inn", "Turbo Burgers", "Iron Tiger Dojo", "BioLattice Clinic",
		"Cloud Nine Spa", "Echo Records", "Chrome Garage", "The Paper Lantern", "Hanging Gardens Mall",
		"Blue Hour Jazz Club", "Kilowatt Coffee", "Transit Tower Offices", "Pinwheel Daycare", "Saint Volt Chapel"],
		["Локшина мами Лінь", "Чайна «Нефрит»", "Хаб водіїв Farewell", "Клуб «Оксамитова кімната»", "Оптика «Орбіта»",
		"Кінотеатр «Неоновий метелик»", "Дата-центр «Кванта»", "Центральна лікарня «Мідлайн»",
		"Аркада «Піксельний палац»", "Казино «Щасливі 600»", "Капсульний готель", "Турбо-бургери",
		"Додзьо «Залізний тигр»", "Клініка BioLattice", "Спа «Сьоме небо»", "Музичний магазин «Луна»",
		"Гараж «Хром»", "Ресторан «Паперовий ліхтарик»", "ТЦ «Висячі сади»", "Джаз-клуб «Синя година»",
		"Кав'ярня «Кіловат»", "Офіси «Транзит-тауер»", "Дитсадок «Вітрячок»", "Каплиця святого Вольта"],
		["Лапша мамы Линь", "Чайная «Нефрит»", "Хаб водителей Farewell", "Клуб «Бархатная комната»", "Оптика «Орбита»",
		"Кинотеатр «Неоновый мотылёк»", "Дата-центр «Кванта»", "Центральная больница «Мидлайн»",
		"Аркада «Пиксельный дворец»", "Казино «Счастливые 600»", "Капсульный отель", "Турбо-бургеры",
		"Додзё «Железный тигр»", "Клиника BioLattice", "Спа «Седьмое небо»", "Музыкальный магазин «Эхо»",
		"Гараж «Хром»", "Ресторан «Бумажный фонарик»", "ТЦ «Висячие сады»", "Джаз-клуб «Синий час»",
		"Кофейня «Киловатт»", "Офисы «Транзит-тауэр»", "Детсад «Вертушка»", "Часовня святого Вольта"],
	],
	"crown": [
		["Aurora Sky Lounge", "Crown Pavilion Hotel", "Heliotrope Gallery", "The Zenith Club",
		"Silver Spire Residences", "Opaline Opera House", "Altitude Bistro", "Penthouse 600", "BioLattice HQ",
		"The Gilded Cage", "Stratos Yacht Club", "Halo Observatory", "Maison Nimbus", "The Last Floor"],
		["Небесний лаунж «Аврора»", "Готель «Павільйон Корони»", "Галерея «Геліотроп»", "Клуб «Зеніт»",
		"Резиденції «Срібний шпиль»", "Опера «Опалін»", "Бістро «Висота»", "Пентхаус 600",
		"Штаб-квартира BioLattice", "Клуб «Позолочена клітка»", "Яхт-клуб «Стратос»", "Обсерваторія «Ореол»",
		"Будинок «Німбус»", "Ресторан «Останній поверх»"],
		["Небесный лаунж «Аврора»", "Отель «Павильон Короны»", "Галерея «Гелиотроп»", "Клуб «Зенит»",
		"Резиденции «Серебряный шпиль»", "Опера «Опалин»", "Бистро «Высота»", "Пентхаус 600",
		"Штаб-квартира BioLattice", "Клуб «Позолоченная клетка»", "Яхт-клуб «Стратос»", "Обсерватория «Ореол»",
		"Дом «Нимбус»", "Ресторан «Последний этаж»"],
	],
	# Houses in the coastal suburbs (south of the city edge).
	"suburb": [
		["Villa Marisol", "Seabreeze House", "Casa Lumen", "The Okafor Residence", "Palm Court Villa",
		"Driftwood Lodge", "The Lindqvist House", "Saltwind Cottage", "Villa Coralina", "The Glass House",
		"Bluewater Retreat", "Sunset Terrace", "The Haddad Residence", "Clean Air Estate"],
		["Вілла «Марісоль»", "Будинок «Морський бриз»", "Каса «Люмен»", "Резиденція Окафорів", "Вілла «Пальмовий двір»",
		"Котедж «Плавник»", "Будинок Ліндквістів", "Котедж «Солоний вітер»", "Вілла «Кораліна»", "Скляний будинок",
		"Притулок «Блакитна вода»", "Тераса «Захід сонця»", "Резиденція Хаддадів", "Маєток «Чисте повітря»"],
		["Вилла «Марисоль»", "Дом «Морской бриз»", "Каса «Люмен»", "Резиденция Окафоров", "Вилла «Пальмовый двор»",
		"Коттедж «Плавник»", "Дом Линдквистов", "Коттедж «Солёный ветер»", "Вилла «Коралина»", "Стеклянный дом",
		"Убежище «Голубая вода»", "Терраса «Закат»", "Резиденция Хаддадов", "Поместье «Чистый воздух»"],
	],
	"food": [
		["Mama Linh's Noodles", "Old Wu's Dumplings", "Kebab Kiosk 9", "Sky Ramen", "Hot Pot Hover",
		"The Floating Wok", "Night Owl Noodles", "Dumpling Drift", "Soup & Smog", "Bao Bar", "Cloud Curry",
		"Lucky Skewers", "Borscht Noodles"],
		["Локшина мами Лінь", "Вареники старого Ву", "Кебаб-кіоск 9", "Небесний рамен", "Хого на льоту",
		"Летючий вок", "Локшина «Нічна сова»", "Вареники в дрейфі", "Суп і смог", "Бао-бар", "Каррі в хмарах",
		"Щасливі шашлички", "Локшина «Боржч»"],
		["Лапша мамы Линь", "Пельмени старого Ву", "Кебаб-киоск 9", "Небесный рамен", "Хого на лету",
		"Летающий вок", "Лапша «Ночная сова»", "Пельмени в дрейфе", "Суп и смог", "Бао-бар", "Карри в облаках",
		"Счастливые шашлычки", "Лапша «Боржч»"],
	],
}

const OWNERS := [
	["Rosa", "Ivo", "Dex", "Nadia", "Kenji", "Marta", "Bo", "Lina", "Oskar", "Priya", "Tomas", "Yuki", "Zora",
	"Gus", "Esme", "Rafa", "Vera", "Milo", "Ines", "Sol"],
	["Роза", "Іво", "Декс", "Надя", "Кендзі", "Марта", "Бо", "Ліна", "Оскар", "Прія", "Томас", "Юкі", "Зора",
	"Гас", "Есме", "Рафа", "Віра", "Міло", "Інес", "Сол"],
	["Роза", "Иво", "Декс", "Надя", "Кэндзи", "Марта", "Бо", "Лина", "Оскар", "Прия", "Томас", "Юки", "Зора",
	"Гас", "Эсме", "Рафа", "Вера", "Мило", "Инес", "Сол"],
]
const SHOPS := [
	["Bar", "Diner", "Noodles", "Barbershop", "Clinic", "Pharmacy", "Bakery", "Laundry", "Karaoke", "Motel",
	"Repairs", "Pawn", "Kebab", "Tea Room", "Bookshop"],
	["Бар", "Закусочна", "Локшинна", "Барбершоп", "Клініка", "Аптека", "Пекарня", "Пральня", "Караоке", "Мотель",
	"Майстерня", "Ломбард", "Кебабна", "Чайна", "Книгарня"],
	["Бар", "Закусочная", "Лапшичная", "Барбершоп", "Клиника", "Аптека", "Пекарня", "Прачечная", "Караоке", "Мотель",
	"Мастерская", "Ломбард", "Кебабная", "Чайная", "Книжный"],
]
const TOWER_FIRST := [
	["Heliotrope", "Meridian", "Obsidian", "Halcyon", "Cobalt", "Vesper", "Argent", "Solace", "Juniper",
	"Monolith", "Kestrel", "Lumen", "Paragon", "Tessera", "Aster"],
	["Геліотроп", "Меридіан", "Обсидіан", "Гальціон", "Кобальт", "Веспер", "Аргент", "Солас", "Джунипер",
	"Моноліт", "Кестрел", "Люмен", "Парагон", "Тессера", "Астер"],
	["Гелиотроп", "Меридиан", "Обсидиан", "Гальцион", "Кобальт", "Веспер", "Аргент", "Солас", "Джунипер",
	"Монолит", "Кестрел", "Люмен", "Парагон", "Тессера", "Астер"],
]
const TOWER_SECOND := [
	["Tower", "Spire", "Heights", "Plaza", "Block", "Needle", "Exchange"],
	["Вежа", "Шпиль", "Висоти", "Плаза", "Корпус", "Голка", "Біржа"],
	["Башня", "Шпиль", "Высоты", "Плаза", "Корпус", "Игла", "Биржа"],
]
const AIR_KEYS := ["STOP_AIR_PLATFORM", "STOP_AIR_BUOY", "STOP_AIR_SKYSTOP"]

# Neon sign brands (CityGen signs): a made-up name + a trade, or a fixed slogan. EN / UK / RU.
# Cyrillic signs read "TRADE «NAME»", so the names are nouns that don't need to agree in gender.
const BRAND_FIRST := [
	["NEO", "ULTRA", "HYPER", "LUCKY", "GOLDEN", "RED", "ZEN", "OMNI", "SKY", "CLOUD",
	"NEON", "ATOM", "PIXEL", "NOVA", "ORBIT", "QUANTA", "VELVET", "MIDNIGHT", "IRON", "CHROME",
	"JADE", "TIGER", "PHOENIX", "SPARK", "VOLT", "ECHO", "MOON", "STAR", "DRAGON", "TURBO"],
	["НЕО", "УЛЬТРА", "ГІПЕР", "ФОРТУНА", "ЗОЛОТО", "РУБІН", "ДЗЕН", "ОМНІ", "НЕБО", "ХМАРА",
	"НЕОН", "АТОМ", "ПІКСЕЛЬ", "НОВА", "ОРБІТА", "КВАНТ", "ОКСАМИТ", "ПІВНІЧ", "ЗАЛІЗО", "ХРОМ",
	"НЕФРИТ", "ТИГР", "ФЕНІКС", "ІСКРА", "ВОЛЬТ", "ЕХО", "МІСЯЦЬ", "ЗІРКА", "ДРАКОН", "ТУРБО"],
	["НЕО", "УЛЬТРА", "ГИПЕР", "ФОРТУНА", "ЗОЛОТО", "РУБИН", "ДЗЕН", "ОМНИ", "НЕБО", "ОБЛАКО",
	"НЕОН", "АТОМ", "ПИКСЕЛЬ", "НОВА", "ОРБИТА", "КВАНТ", "БАРХАТ", "ПОЛНОЧЬ", "ЖЕЛЕЗО", "ХРОМ",
	"НЕФРИТ", "ТИГР", "ФЕНИКС", "ИСКРА", "ВОЛЬТ", "ЭХО", "ЛУНА", "ЗВЕЗДА", "ДРАКОН", "ТУРБО"],
]
const BRAND_SECOND := [
	["NOODLES", "DUMPLINGS", "PHARMA", "LOANS", "SUSHI", "KARAOKE", "CLINIC", "MOTEL",
	"PAWN", "REPAIR", "IMPLANTS", "TEA", "FILTERS", "AIR", "SYNTHS", "PARTS", "RAMEN", "BURGERS",
	"PODS", "DATA", "OPTICS", "TATTOO", "BAR", "ARCADE", "DINER", "CREDIT", "TOWING", "FITNESS"],
	["ЛОКШИНА", "ВАРЕНИКИ", "ФАРМА", "ПОЗИКИ", "СУШІ", "КАРАОКЕ", "КЛІНІКА", "МОТЕЛЬ",
	"ЛОМБАРД", "РЕМОНТ", "ІМПЛАНТИ", "ЧАЙ", "ФІЛЬТРИ", "ПОВІТРЯ", "СИНТИ", "ЗАПЧАСТИНИ", "РАМЕН", "БУРГЕРИ",
	"КАПСУЛИ", "ДАНІ", "ОПТИКА", "ТАТУ", "БАР", "АРКАДА", "ЗАКУСОЧНА", "КРЕДИТ", "ЕВАКУАТОР", "ФІТНЕС"],
	["ЛАПША", "ПЕЛЬМЕНИ", "ФАРМА", "ЗАЙМЫ", "СУШИ", "КАРАОКЕ", "КЛИНИКА", "МОТЕЛЬ",
	"ЛОМБАРД", "РЕМОНТ", "ИМПЛАНТЫ", "ЧАЙ", "ФИЛЬТРЫ", "ВОЗДУХ", "СИНТЫ", "ЗАПЧАСТИ", "РАМЕН", "БУРГЕРЫ",
	"КАПСУЛЫ", "ДАННЫЕ", "ОПТИКА", "ТАТУ", "БАР", "АРКАДА", "ЗАКУСОЧНАЯ", "КРЕДИТ", "ЭВАКУАТОР", "ФИТНЕС"],
]
# Borzhch (the odd spelling is right): the owner's bow to the Strugatsky brothers, a noodle bar; also in SETS "food".
const BRAND_FIXED := [
	["MAMA LINH'S NOODLES", "OLD WU'S DUMPLINGS", "BIOLATTICE", "FAREWELL",
	"FIVE STARS ONLY", "SMOGBUSTER", "OPEN 25 HOURS", "SYNTH-O-MATIC", "CAPSULE HOTEL", "BREATHE+",
	"FLOOR 600 CLUB", "NO PARKING", "VACANCY", "HOT RAMEN", "KARAOKE", "PAWN", "LUCKY 7", "24/7", "BORSCHT NOODLES"],
	["ЛОКШИНА МАМИ ЛІНЬ", "ВАРЕНИКИ СТАРОГО ВУ", "БІОЛАТИС", "FAREWELL",
	"ТІЛЬКИ П'ЯТЬ ЗІРОК", "СМОГОБОРЕЦЬ", "ВІДЧИНЕНО 25 ГОДИН", "СИНТ-О-МАТ", "КАПСУЛЬНИЙ ГОТЕЛЬ", "ДИХАЙ+",
	"КЛУБ 600-ГО ПОВЕРХУ", "НЕ ПАРКУВАТИСЯ", "Є МІСЦЯ", "ГАРЯЧИЙ РАМЕН", "КАРАОКЕ", "ЛОМБАРД", "ЩАСЛИВА 7", "24/7", "ЛОКШИНА «БОРЖЧ»"],
	["ЛАПША МАМЫ ЛИНЬ", "ПЕЛЬМЕНИ СТАРОГО ВУ", "БИОЛАТИС", "FAREWELL",
	"ТОЛЬКО ПЯТЬ ЗВЁЗД", "СМОГОБОРЕЦ", "ОТКРЫТО 25 ЧАСОВ", "СИНТ-О-МАТ", "КАПСУЛЬНЫЙ ОТЕЛЬ", "ДЫШИ+",
	"КЛУБ 600-ГО ЭТАЖА", "НЕ ПАРКОВАТЬСЯ", "ЕСТЬ МЕСТА", "ГОРЯЧИЙ РАМЕН", "КАРАОКЕ", "ЛОМБАРД", "СЧАСТЛИВАЯ 7", "24/7", "ЛАПША «БОРЖЧ»"],
]


## Brand data for a neon sign: (0, slogan, 0) or (1, name, trade). Thread-safe (CityGen).
static func brand(rng: RandomNumberGenerator) -> Vector3i:
	if rng.randf() < 0.3:
		return Vector3i(0, rng.randi() % BRAND_FIXED[0].size(), 0)
	return Vector3i(1, rng.randi() % BRAND_FIRST[0].size(), rng.randi() % BRAND_SECOND[0].size())


## Sign text for brand data, in the current language.
static func brand_text(bd: Vector3i) -> String:
	var l := _lang()
	if bd.x == 0:
		return BRAND_FIXED[l][bd.y]
	var first: String = BRAND_FIRST[l][bd.y]
	var second: String = BRAND_SECOND[l][bd.z]
	return first + " " + second if l == 0 else second + " «" + first + "»"


## 0 = English, 1 = Ukrainian, 2 = Russian.
static func _lang() -> int:
	var loc := TranslationServer.get_locale()
	if loc.begins_with("uk"):
		return 1
	if loc.begins_with("ru"):
		return 2
	return 0


## Name data for a business on a wall pad, matching the layer.
static func place(rng: RandomNumberGenerator, y: float) -> Dictionary:
	if rng.randf() < 0.3:
		return {"owner": rng.randi() % OWNERS[0].size(), "shop": rng.randi() % SHOPS[0].size()}
	var set_name := "lanes"
	if y < World.SMOG_TOP:
		set_name = "smog"
	elif y >= World.CROWN_BOTTOM:
		set_name = "crown"
	return {"set": set_name, "i": rng.randi() % (SETS[set_name][0] as Array).size()}


## Tower name data, the same for a given cell every time.
static func tower(cell: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell) ^ 4242
	return {"tf": rng.randi() % TOWER_FIRST[0].size(), "ts": rng.randi() % TOWER_SECOND[0].size()}


## Text for name data, in the current language.
static func name_text(nd: Dictionary) -> String:
	var l := _lang()
	if nd.has("set"):
		return SETS[nd.set][l][int(nd.i)]
	if nd.has("owner"):
		var owner: String = OWNERS[l][int(nd.owner)]
		var shop: String = SHOPS[l][int(nd.shop)]
		return owner + "'s " + shop if l == 0 else shop + " «" + owner + "»"
	if nd.has("key"):   # a fixed name a passenger says (fares.gd LINE_STOP_NAMES)
		return str(TranslationServer.translate(nd.key))
	if nd.has("tf"):
		var first: String = TOWER_FIRST[l][int(nd.tf)]
		var second: String = TOWER_SECOND[l][int(nd.ts)]
		return first + " " + second if l == 0 else second + " «" + first + "»"
	return ""


## Address data for a point on the street grid. `on_avenue`: the point faces a north-south street.
static func address(pos: Vector3, on_avenue: bool) -> Dictionary:
	if on_avenue:
		var i := floori(pos.x / World.BLOCK)
		return {"type": "ave", "ord": absi(i) + 1, "neg": pos.z < 0.0, "num": _house(pos.z, pos.x)}
	var j := floori(pos.z / World.BLOCK)
	return {"type": "st", "ord": absi(j) + 1, "neg": pos.x < 0.0, "num": _house(pos.x, pos.z)}


## House number: 100 per block along the street, even on one side, odd on the other.
static func _house(along: float, across: float) -> int:
	var n := maxi(2, int(absf(along) / World.BLOCK * 100.0))
	n -= n % 2
	return n + (1 if fmod(across, World.BLOCK) < World.BLOCK / 2.0 else 0)


static func format_address(a: Dictionary) -> String:
	var n: int = a.ord
	var is_avenue: bool = a.type == "ave"
	var ordinal: String
	if _lang() == 0:
		var suffix := "th"
		if n % 100 < 11 or n % 100 > 13:
			suffix = ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][n % 10]
		ordinal = str(n) + suffix
	else:
		ordinal = str(TranslationServer.translate("ORD_AVE" if is_avenue else "ORD_ST")).format({"n": n})
	var dir_key: String
	if is_avenue:
		dir_key = "DIR_S_AVE" if not a.neg else "DIR_N_AVE"
	else:
		dir_key = "DIR_W_ST" if a.neg else "DIR_E_ST"
	var template := str(TranslationServer.translate("ADDR_AVE" if is_avenue else "ADDR_ST"))
	return template.format({"num": a.num, "dir": str(TranslationServer.translate(dir_key)), "ord": ordinal})


## Display name of a stop, in the current language.
static func display_name(stop: Dictionary) -> String:
	match stop.kind:
		"air":
			return str(TranslationServer.translate(AIR_KEYS[int(stop.air_kind)])) % int(stop.air_num)
		"roof":
			return str(TranslationServer.translate("STOP_ROOF")) % name_text(stop.name)
	return name_text(stop.name)
