extends RefCounted

# V1 is immutable: re-exports must still reproduce the original direction.
const Stage = preload("res://editor/blocking.gd")
const Guide = preload("res://editor/guide_marks.gd")
const Proof = preload("res://editor/ink_proof.gd")
const Probe = preload("res://editor/ink_probe.gd")
const ID := "ink-city-v1"
const TITLE := "Тушь · Город и линия"
const Style = preload("res://editor/ink_style.gd")
const TAGS := ["ink_space","ink_pen","ink_people"]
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
const CHECKS := ["Бумага, тушь и заливки","Вес контура и сход пера","Силуэт волос и блики","Веки, нос и свет на лице","Штрих по форме и складки","Перспектива фона"]

static func valid_bank(book: Dictionary) -> bool:
	var bank = book.get("ink_editions",[])
	var active = book.get("ink_active",0)
	if not bank is Array or typeof(active) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(active) or int(active) != active or active < 0 or active > bank.size():
		return false
	for pair in bank:
		if pair is Array and Style.matches(pair):
			continue
		if not pair is Array or pair.size() != 2 or not pair[0] is String or not pair[1] is String or pair[0].get_basename() == pair[1].get_basename():
			return false
	return true

const LIGHT_LABELS := ["По сцене","Белый город","Тёмная комната"]
const EXPOSURE := ["",
	"Белый город. Оставь открытую бумагу между дальними зданиями. Самое плотное пятно вблизи, глаза и силуэт читаются на просвет. При взгляде вниз покажи глубину убывающим шагом окон, без лишней линии горизонта.",
	"Тёмная комната. Объедини предметы вне света в большую чёрную массу. Оставь один ясный световой разрыв на лице или главном предмете. Проведи его через поворот ткани и комнаты от единственного источника. Следи за числом и направлением теней от переплёта. Не высветляй всё помещение ради деталей."]

const CITY := """Главный ориентир — первый образец пространства. Второй уточняет только технику штриха. Удержи контраст между воздушной глубиной и плотным ближним силуэтом. Ближний край темнее, в глубине тонкие линии и просветы, без серого тумана. В городе окна, крыши и опоры уменьшаются к общей точке схода своего ряда.
Построй свет от одного источника. У окна оставь дальний город бумагой, кожу в контровом свете собери в спокойное серое пятно. Взгляд читай по тёмному верхнему веку и крошечному просвету, не выбеливай всё лицо. Свет на скуле обрывается у поворота плоскости. Чёлка затеняет лоб, нос отбрасывает короткую тень от света, челюсть — на шею. На рукаве свет огибает объём, под складкой темнее. Рама прерывает свет и на фигуре, и на полу. Сохрани направление и точки контакта даже при смене крупности."""

const LIGHT_BREAK := """Излом света · 1. Веди взгляд через три разных плана. Вблизи — обрезанный тяжёлый край с одной деталью крепления. На среднем плане — самое точное перо у взгляда и у главного жеста. В глубине — всё более редкий тонкий контур и незаполненная бумага между группами окон. Сверяй высоту камеры и линию глаз с новой схемой, даже когда приложен стык.
Повтори один и тот же излом света на разных материалах. На скуле он поворачивает у глазницы и носа, оставляя маленький клин бумаги со стороны источника. На ткани он ломается у шва и складки, на стене продолжается с учётом плоскости. Не рисуй клин как постоянную метку лица. Разомкни линию на освещённом крае. В контакте двух форм поставь короткий плотный штрих. Дай тени под челюстью пройти по шее на воротник. С внутренней стороны согнутого локтя собирай ткань, снаружи натягивай. Чистые плоскости важнее количества штрихов. Не добавляй предметы и части тела вне кадра."""

static func light_note(name: String) -> String:
	return name+" — схема объёма. Перенеси сторону света и падающие тени на реальные формы. Не переноси геометрию манекена, ступени тона и техническую обводку."

static func staged_lamps(job: Dictionary) -> bool:
	return job.files.any(func(f): return f.has("lighting"))

static func direction(version: int, plan: int, names: Array, city := false, exposure := 0, staged := false) -> String:
	var detail: String = DIRECTIONS[plan]
	if city:
		detail = detail.trim_prefix("Оставь лицо светлым. ")+ "\n"+CITY
		if exposure:
			detail += "\n"+EXPOSURE[exposure]
		if staged:
			detail = detail.replace("Построй свет от одного источника.","Построй свет по источникам площадки.").replace("от единственного источника","от основного света схемы")
	return "\n".join([TITLE+" · v%d · %s" % [version,PLANS[plan]],
		"%s задаёт только тональные массы и перспективу пространства. %s задаёт только нажим пера, блики и штриховку." % names,
		"Не заимствуй людей, лица, вещи, одежду, позы, текст или композицию из этих образцов. Геометрию бери из паспортов и постановки.",
		RULES,detail])

static func bind_job(owner, job: Dictionary, lines: PackedStringArray, plan: int, exposure := 0, relief := false) -> bool:
	var version := int(owner.data.get("ink_active",0))
	if not version:
		return true
	if exposure < 0 or exposure >= EXPOSURE.size() or plan < 0 or plan >= PLANS.size() or job.style or job.has("style_preset"):
		return false
	var names := []
	var edition: Array = owner.data.ink_editions[version-1]
	for i in edition.size():
		var file: String = edition[i]
		if not owner.intact(file):
			return false
		names.append(owner.append_file(job,lines,{"file":file,"view":"Стиль"},0,TAGS[i]))
	if Style.matches(edition):
		job.style_preset = Style.ID
		job.ink = {"version":version,"plan":plan,"exposure":exposure,"relief":relief}
		lines.append(Style.direction(version,names,plan,exposure,relief))
		return true
	job.style_preset = ID
	job.ink = {"version":version,"plan":plan,"city":true,"exposure":exposure}
	lines.append(direction(version,plan,names,true,exposure,staged_lamps(job)))
	if relief:
		job.ink.relief = true
		lines.append(LIGHT_BREAK)
	return true

# Called after generic file validation. Style samples cannot double as faces,
# garments or pose references, even if a different extension is used.
static func valid_job(book: Dictionary, job: Dictionary) -> bool:
	var lamps := 0
	for file in job.files:
		if file.has("lighting"):
			lamps += 1
			if file.get("slot")!=0 or file.get("view")!="Композиция" or not Stage.valid_light(file.lighting) or not job.prompt.contains(Stage.light_direction(file.lighting)):
				return false
	if lamps>1 or lamps!=job.prompt.count("Свет 3D-площадки · азимут от +Z к +X"):
		return false
	if job.has("ink_correction") and (not job.has("ink") or not job.ink_correction is String or not job.get("wardrobe_correction","") is String or not job.ink_correction.begins_with(FIX) or not job.prompt.ends_with(job.ink_correction+job.get("wardrobe_correction",""))):
		return false
	if not job.has("ink"):
		return job.get("style_preset") not in [ID,Style.ID] and not job.files.any(func(f): return f.has("eyes") or f.get("reference_role") in TAGS)
	if job.get("style",0) or not job.ink is Dictionary:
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
	var anchored := Style.matches(pair)
	if job.get("style_preset") != (Style.ID if anchored else ID):
		return false
	var names := ["","",""] if anchored else ["",""]
	var hashes := pair.map(func(path): return path.get_basename())
	var seen := 0
	var has_marks := false
	for ref in job.files:
		if ref.has("eyes"):
			if has_marks or ref.get("reference_role") != "ink_light" or not Guide.valid(ref.eyes) or not job.prompt.contains(Guide.direction(ref.eyes)):
				return false
			has_marks = true
		if ref.get("reference_role") == "ink_light" and (ref.slot != 0 or ref.view != "Композиция" or not job.prompt.contains(light_note(ref.name))):
			return false
		var i := TAGS.find(ref.get("reference_role"))
		if i >= 0:
			if i >= pair.size() or (anchored and i != seen) or ref.slot != 0 or ref.view != "Стиль" or names[i] or ref.file != pair[i]:
				return false
			names[i] = ref.name
			seen += 1
		elif ref.view == "Стиль" or ref.sha256 in hashes:
			return false
	if has_marks != job.prompt.contains(Guide.TITLE) or (has_marks and not job.ink.get("relief",false)):
		return false
	if anchored:
		var light = job.ink.get("exposure")
		if typeof(light) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(light) or int(light) != light or light < 0 or light >= LIGHT_LABELS.size():
			return false
		if names.has("") or not job.ink.get("relief") is bool or job.ink.has("city"):
			return false
		if job.prompt.contains(LIGHT_BREAK) or job.prompt.contains(CITY) or job.prompt.count(Style.ID) != 1:
			return false
		if job.ink.relief != job.prompt.contains(Style.definition.relief):
			return false
		return job.prompt.contains(Style.direction(v,names,plan,int(light),job.ink.relief))
	if not job.ink.get("relief",false) is bool or job.ink.get("relief",false) != job.prompt.contains(LIGHT_BREAK):
		return false
	var exposure = job.ink.get("exposure",0)
	var city = job.ink.get("city",false)
	if not city is bool or typeof(exposure) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(exposure) or exposure != int(exposure) or exposure < 0 or exposure >= EXPOSURE.size() or (exposure and not city):
		return false
	if names.has("") or not job.prompt.contains(direction(v,plan,names,city,int(exposure),staged_lamps(job))):
		return false
	for i in range(1,EXPOSURE.size()):
		if i != exposure and job.prompt.contains("\n"+EXPOSURE[i]):
			return false
	return true

const VALUES := ["","ok","fix","hidden"]
const FIX := "\nИсправить рисовку по тем же двум образцам, сохранив лица, позы и постановку — "

static func valid_marks(marks) -> bool:
	if not marks is Array or marks.size() != CHECKS.size():
		return false
	for i in marks.size():
		if marks[i] not in ["ok","fix","hidden"] or (i < 2 and marks[i] == "hidden"):
			return false
	return true

static func valid_review(item: Dictionary, job: Dictionary) -> bool:
	if not item.has("ink_check"):
		return not job.has("ink") or item.state != "accepted"
	var proof = item.ink_check
	if not proof is Dictionary or not Probe.valid(proof.get("guide_probes",{})):
		return false
	if not Probe.valid(proof.get("probes",{})) or not Proof.valid_regions(proof.get("regions",{})):
		return false
	if proof.has("patches") and (job.get("style_preset") != Style.ID or not Proof.valid_regions(proof.patches,Proof.PATCHES)):
		return false
	var placement := Probe.ALIGN.any(func(key): return proof.get("probes",{}).has(key))
	if (placement or proof.get("guide_probes",{})) and not job.files.any(func(f): return f.get("reference_role") == "ink_light"):
		return false
	return job.has("ink") and proof.get("candidate") == item.id \
		and proof.get("frame") == item.file and proof.get("job") == job.id \
		and proof.get("version") == job.ink.version and valid_marks(proof.get("marks")) \
		and (item.state != "accepted" or "fix" not in proof.marks)

static func ready(item: Dictionary, job: Dictionary) -> bool:
	return not job.has("ink") or (item.has("ink_check") and valid_review(item,job) and "fix" not in item.ink_check.marks)

static func corrections(item: Dictionary, anchored := false) -> String:
	var marks: Array = item.get("ink_check",{}).get("marks",[])
	var fields := PackedStringArray()
	for i in marks.size():
		if marks[i] == "fix":
			fields.append(CHECKS[i]+(" — "+Style.REPAIRS[i] if anchored else ""))
	return "" if fields.is_empty() else FIX+", ".join(fields)+"."
