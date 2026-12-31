extends RefCounted

# V1 is immutable: re-exports must still reproduce the original direction.
const ID := "ink-city-v1"
const TITLE := "Тушь · Город и линия"
const TAGS := ["ink_space","ink_pen"]
const PLANS := ["Средний план","Общий план","Крупный план","Деталь"]
const DIRECTIONS := [
	"Сохрани читаемую позу и силуэт. Окантовки, швы и короткие заломы выходят из точек натяжения. Не дроби всю ткань штрихом.",
	"Прострой пространство единой перспективой. У ближней рамы и опор больше вес линии. Повторяй ритм окон, проводов и крыш тонкими разрывными линиями. К горизонту оставь больше белого. На дальней фигуре прежде всего читаются силуэт, причёска и крупные детали.",
	"Оставь лицо светлым. Усиль угол верхнего века, дай несколько нижних ресниц и читаемую радужку. Нос и губы обозначь короткими изломами. Не утолщай все линии вместе с приближением. Оставь фон тише глаз.",
	"Сохрани геометрию, крепление и сторону предмета. Силуэт важнее внутреннего шва. Блик оставь незакрашенной полоской бумаги. Не дорисовывай невидимые элементы."
]
const RULES := """Чёрная тушь на нейтральной белой бумаге. Никакой сепии, цветного света, графитной растушёвки, глянца, градиентов или регулярной сетки. Два плоских серых тона для ткани и тени. В светах оставляй чистую бумагу.
Острое перо с живым нажимом. Внешний контур увереннее внутренних штрихов. К концам линия сходит на нет. Локальные группы коротких параллельных штрихов идут по форме под челюстью и в складках. Пересечения только в глубокой тени.
Волосы собирай в цельные массы по цвету паспорта. В чёрной заливке оставляй узкие клинья белой бумаги по росту волос, острые концы прядей и отдельные выбившиеся волоски. Не меняй пробор, длину, силуэт, возраст или форму глаз ради стиля.
При смене плана сохраняй толщину пера относительно страницы, сторону света, тон материала и принадлежность каждой детали. Не добавляй в кадр текст, рамки или подписи."""
const CHECKS := ["Белая бумага, чёрная тушь и плоские тона","Вес контура и сход пера","Силуэт волос и форма бликов","Веки, нос и свет на лице","Штрих по форме и складки","Перспектива и глубина фона"]

static func valid_bank(book: Dictionary) -> bool:
	var bank = book.get("ink_editions",[])
	var active = book.get("ink_active",0)
	if not bank is Array or typeof(active) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(active) or int(active) != active or active < 0 or active > bank.size():
		return false
	for pair in bank:
		if not pair is Array or pair.size() != 2 or not pair[0] is String or not pair[1] is String or pair[0].get_basename() == pair[1].get_basename():
			return false
	return true

static func direction(version: int, plan: int, names: Array) -> String:
	return "\n".join([TITLE+" · v%d · %s" % [version,PLANS[plan]],
		"%s задаёт только тональные массы и перспективу пространства. %s задаёт только нажим пера, блики и штриховку." % names,
		"Не заимствуй людей, лица, вещи, одежду, позы, текст или композицию из этих образцов. Геометрию бери из паспортов и постановки.",
		RULES,DIRECTIONS[plan]])

static func bind_job(owner, job: Dictionary, lines: PackedStringArray, plan: int) -> bool:
	var version := int(owner.data.get("ink_active",0))
	if not version:
		return true
	if plan < 0 or plan >= PLANS.size() or job.style or job.has("style_preset"):
		return false
	var names := []
	for i in 2:
		var file: String = owner.data.ink_editions[version-1][i]
		if not owner.intact(file):
			return false
		names.append(owner.append_file(job,lines,{"file":file,"view":"Стиль"},0,TAGS[i]))
	job.style_preset = ID
	job.ink = {"version":version,"plan":plan}
	lines.append(direction(version,plan,names))
	return true

# Called after generic file validation. The two samples cannot double as faces,
# garments or pose references, even if a different extension is used.
static func valid_job(book: Dictionary, job: Dictionary) -> bool:
	if not job.has("ink"):
		return job.get("style_preset") != ID and not job.files.any(func(f): return f.get("reference_role") in TAGS)
	if job.get("style_preset") != ID or job.get("style",0) or not job.ink is Dictionary:
		return false
	for field in ["version","plan"]:
		var x = job.ink.get(field)
		if typeof(x) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(x) or x != int(x):
			return false
	var v := int(job.ink.version)
	var plan := int(job.ink.plan)
	if v <= 0 or v > book.get("ink_editions",[]).size() or plan < 0 or plan >= PLANS.size():
		return false
	var pair: Array = book.ink_editions[v-1]
	var names := ["",""]
	for ref in job.files:
		var i := TAGS.find(ref.get("reference_role"))
		if i >= 0:
			if ref.slot != 0 or ref.view != "Стиль" or names[i] or ref.file != pair[i]:
				return false
			names[i] = ref.name
		elif ref.view == "Стиль" or ref.sha256 in [pair[0].get_basename(),pair[1].get_basename()]:
			return false
	return not names.has("") and job.prompt.contains(direction(v,plan,names))
