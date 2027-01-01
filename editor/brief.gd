extends "res://editor/identity.gd"

# Reference selection is deterministic and never removes a reference explicitly
# chosen by the author. A view hint only changes which reference is read first.
# Keep the original localized labels in the old manifest's file/view pairs.
# Text only. A drawing technique never supplies a face or an approved reference.
const GRAPHITE_ID := "ne-po-puti-graphite-v1"
const GRAPHITE_NAME := "Не по пути · Графит на тёплой бумаге"
const GRAPHITE_PROMPT := """Чёрно-белая манга на тёплой бумаге цвета слоновой кости. Оставь светлые участки открытыми. Силуэт и одежду собирай в большие почти чёрные пятна. Тени строй сухим графитом, направленной и перекрёстной штриховкой с просветами бумаги. В волосах оставляй тонкие светлые росчерки. Лицо рисуй экономно, тонким прерывистым контуром. Самые точные тёмные акценты оставь векам и взгляду. Сохрани индивидуальные пропорции и видимые метки по паспорту. Не превращай зерно бумаги в отметины кожи. Без глянца, цветных бликов, растровой сетки, рамок и надписей."""

const FACE_VIEWS = ["Лицо","Анфас","Три четверти","Профиль"]
const MultiViewGuide = preload("res://editor/multiview.gd")
const MultiViewCalibration = preload("res://editor/multiview_calibration.gd")
const LandmarkPatch = preload("res://editor/mark_patch.gd")

static func requested_view(direction: String) -> String:
	var hint := direction.to_lower()
	# Match the explicit face angle before close-up, body or emotion cues.
	for pair in [
		["Три четверти",["три четверти","3/4","¾","three-quarter","three quarter","three quarters"]],
		["Профиль",["профил","сбоку","profile","side view"]],
		["Анфас",["анфас","front view","front-facing","фронтал"]],
		["Лицо",["крупн","глаз","close-up","closeup","face close"]],
		["В полный рост",["полный рост","full body","full-body"]]
	]:
		for phrase in pair[1]:
			if hint.contains(phrase):
				return pair[0]
	return ""

# Only warn on a clear disagreement: the natural-language angle hints are coarse.
# A generated projection never establishes a new approved viewpoint.
static func projection_conflicts(requested: String, yaw: float) -> bool:
	var angle := absf(yaw)
	match requested:
		"Анфас":
			return angle > 20.0
		"Три четверти":
			return angle < 15.0 or angle > 75.0
		"Профиль":
			return angle < 60.0
	return false

static func requests_expression(direction: String) -> bool:
	var hint := direction.to_lower()
	for phrase in ["улыб","груст","радост","злост","страх","удивл","эмоц","мимик","нейтрал","smil","sad","angr","fear","surpris","expression","neutral"]:
		if hint.contains(phrase):
			return true
	return false

static func rank_references(refs: Array, requested: String, emotion := false) -> Array:
	var order: Array = FACE_VIEWS.duplicate()
	if requested in FACE_VIEWS:
		order.erase(requested)
		order.push_front(requested)
	# Keep a face anchor first. If an emotion is explicitly requested, bring the
	# approved expression sheet next to it, ahead of the other angle references.
	if emotion:
		var position := 0
		for i in order.size():
			var view: String = order[i]
			if refs.any(func(ref): return ref.view == view):
				position = i+1
				break
		order.insert(position,"Эмоции")
	order.append("В полный рост")
	if not emotion:
		order.append("Эмоции")
	order.append_array(["Поза","Деталь","Эскиз"])
	var ranked := []
	for view in order:
		for ref in refs:
			if ref.view == view:
				ranked.append(ref)
	for ref in refs:
		if ref.view not in order:
			ranked.append(ref)
	return ranked

static func reference_role(view: String, primary: bool) -> String:
	if view in FACE_VIEWS:
		return "primary_face" if primary else "support_face"
	if view == "Эмоции":
		return "expression"
	if view == "В полный рост":
		return "body"
	if view == "Поза":
		return "pose"
	return "detail"

func build(project: String, scene: String, goal: String, cast: Array, extras := [], style := 0, graphite := false, ink_plan := 0, exposure := 0) -> Dictionary:
	error = "Укажите задачу кадра и добавьте персонажа"
	if locked or recovered or not goal.strip_edges() or cast.is_empty() or not scene:
		return {}
	if style < 0 or style > data.styles.size() or (graphite and style != 0):
		error = "Выберите утверждённую версию стиля"
		return {}
	var job := {"id":uid(),"project":project,"scene":scene,"goal":goal.strip_edges(),
		"cast":cast.duplicate(true),"files":[],"reference_protocol":2}
	var lines := PackedStringArray(["Задача кадра — "+job.goal,
		"Приоритет: утверждённая внешность каждой роли → постановка и эмоция → одежда → художественный стиль.",
		"Сохрани геометрию лица: форму головы и подбородка, посадку и расстояние между глазами, нос, губы и характерные асимметрии. Не усредняй лица разных ролей, возрастов и версий.",
		"Изменяй только необходимые для задачи позу, мимику, взгляд, ракурс, свет и явно указанную одежду. Не меняй лицо вслед за одеждой, схемой постановки или образцом стиля.",
		"Каждая роль имеет отдельный номер и набор эталонов. Не переноси признаки, пропорции, возраст и одежду между номерами, даже если имена совпадают."])
	job.style = style
	if data.get("ink_active",0) and (graphite or style or extras.any(func(e): return e is Dictionary and e.get("view") == "Стиль")):
		error = "Тушь закреплена. Уберите другой стиль или смените режим на вкладке «Стиль»."
		return {}
	if graphite:
		job.style_preset = GRAPHITE_ID
		lines.append(GRAPHITE_NAME + " · " + GRAPHITE_PROMPT)
	elif style > 0:
		var design: Dictionary = data.styles[style-1]
		lines.append("Стиль проекта — "+design.text+" (штрих, цвет и фактура, не источник внешности).")
		append_file(job,lines,{"file":design.file,"view":"Стиль"},0)
	var kits := {}
	for kit in data.get("wardrobe",[]):
		kits[kit.id] = kit
	var portraits := {}
	for i in cast.size():
		error = "Выберите облик и укажите ракурс, позу и место в кадре"
		if not cast[i] is Dictionary:
			return {}
		var role: Dictionary = cast[i]
		if not role.get("key") is String or not role.get("direction") is String or not role.get("outfit") is String:
			return {}
		var look := find(role.key)
		if look.is_empty() or not role.direction.strip_edges():
			return {}
		if not Wardrobe.valid_role(role,look,kits):
			error = "Проверьте владельца комплекта, состав и видимость вещей у героя №%d" % (i+1)
			return {}
		if role.has("pocherk"):
			error = "Проверьте карту героя №%d: нужны детали этой версии, доступные в заданном ракурсе и комплекте. Выберите другую карту или снимите её." % (i+1)
			if not role.pocherk is String:
				return {}
			var entry := Pocherk.for_id(data,role.pocherk)
			if not entry or Pocherk.retired(data,entry) or not Pocherk.intact(self,entry) or not Pocherk.instruction(entry,role,i+1):
				return {}
		var who := "%d. %s · %s (версия %d)" % [i+1,look.name,look.look,look.look_revision]
		job.cast[i].merge({"character_id":look.character_id,"look_id":look.look_id,
			"look_revision":look.look_revision,"name":look.name,"look":look.look,
			"slot":i+1},true)
		lines.append("\n"+who)
		lines.append("Сохранить — "+look.keep)
		if role.has("pocherk"):
			lines.append(Pocherk.instruction(Pocherk.for_id(data,role.pocherk),role,i+1))
		for pair in [["Допускается",look.change],["Исключить",look.avoid],["Одежда и детали",role.outfit],["Постановка",role.direction]]:
			if pair[1]:
				lines.append(pair[0]+" — "+pair[1])
		error = "Выберите эталоны"
		var selected = role.get("refs",look.refs)
		if not selected is Array or (selected.is_empty() and not look.has("face")):
			return {}
		for ref in selected:
			if not ref is Dictionary or (not look.refs.has(ref) and ref != look.get("face",{}).get("crop")):
				error = "Рисунок не принадлежит выбранной версии"
				return {}
		if role.has("projection") or role.has("multiview_reference") or role.has("multiview_requested_yaw") or role.has("annotated_view") or (role.has("turn") and (not look.has("face") or not SurfaceMap.valid_pose(role.turn))):
			error = "Проверьте ракурс портрета"
			return {}
		if role.has("view_yaw") and (not Face.finite(role.view_yaw) or absf(role.view_yaw) > 90.0 or (role.has("turn") and not is_equal_approx(role.view_yaw,role.turn.yaw))):
			error = "Проверьте ракурс портрета"
			return {}
		var requested := requested_view(role.direction)
		var emotion := requests_expression(role.direction)
		var refs := rank_references(selected,requested,emotion)
		if look.has("face"):
			var head: Dictionary = look.face.crop
			if portraits.get(head.file,look.character_id) != look.character_id:
				error = "Один портрет закреплён за разными персонажами. Проверьте паспорта."
				return {}
			portraits[head.file] = look.character_id
			# The crop replaces the original face-view image, but an explicitly
			# selected source sheet (body, pose, sketch or detail) has different
			# useful context and must keep its own label and bytes.
			refs = refs.filter(func(r):
				return r.file != head.file and (r.file != look.face.ref.file or r.view not in FACE_VIEWS))
			refs.push_front(head)
			job.cast[i].face = head.file
			if role.has("turn"):
				if not intact(look.face.ref.file):
					error = "Не найден оригинал закреплённого лица"
					return {}
				var turn := SurfaceMap.compose(look.face,role.turn)
				var source := Image.load_from_file(folder.path_join(look.face.ref.file))
				var size := clampi(ceili(Face.axis(look.face.marks).length()*3.36),512,1536)
				var projection := save_image(SurfaceMap.render(source,look.face,turn,size))
				if projection.is_empty():
					return {}
				projection.view = "Деталь"
				job.cast[i].projection = projection
				job.cast[i].turn = turn
				refs.append(projection)
		# Only a measured/specified signed angle can select a lateral view. The
		# word "profile" on its own does not identify a left or right side.
		var observed: Dictionary = {}
		var yaw = role.get("view_yaw",0.0 if requested == "Анфас" else null)
		if role.has("turn"):
			yaw = role.turn.yaw
		var multiview: Dictionary = look.get("multiview",{})
		if not multiview.is_empty() and yaw != null:
			job.cast[i].multiview_requested_yaw = yaw
			observed = MultiViewGuide.nearest(multiview,yaw)
			if not observed.is_empty():
				if not multiview_view_intact(observed):
					error = "Исходник размеченного ракурса отсутствует, изменён или имеет неверный размер"
					return {}
				job.cast[i].multiview_reference = observed.duplicate(true)
				# Without a pinned portrait, a real signed face view outranks
				# generic view labels (which may describe the opposite side).
				# Keep the immutable portrait first when one exists. A non-face
				# annotated source remains a guide, not a primary face portrait.
				# Move only the observed reference; retain other selections/order.
				if refs.is_empty() or refs[0] != observed.ref:
					refs = refs.filter(func(r): return r != observed.ref)
					var position := 0 if not look.has("face") and observed.ref.view in FACE_VIEWS else mini(1,refs.size())
					refs.insert(position,observed.ref.duplicate(true))
			else:
				lines.append("Для №%d нет утверждённого размеченного изображения поблизости к повороту %.1f°; не зеркаль другой ракурс и не принимай проекцию за реальный эталон." % [i+1,yaw])
		# A caller can omit refs; persist the actual selection in the manifest.
		job.cast[i].refs = refs.duplicate(true)
		job.cast[i].requested_view = requested
		# A pinned crop retains the source angle even though its view label is "Лицо".
		# An approximate projected surface is not an independently approved angle.
		var source_view: String = look.get("face",{}).get("ref",{}).get("view","")
		job.cast[i].requested_view_available = requested.is_empty() or (source_view in FACE_VIEWS and source_view == requested) or refs.any(func(ref): return ref.view == requested)
		job.cast[i].expression_requested = emotion
		job.cast[i].expression_reference_available = refs.any(func(ref): return ref.view == "Эмоции")
		job.cast[i].primary_reference = ""
		for ref in refs:
			var primary: bool = job.cast[i].primary_reference.is_empty() and ref.view in FACE_VIEWS
			var guide: bool = ref == job.cast[i].get("projection")
			var actual: bool = not observed.is_empty() and ref == observed.ref
			var kind := reference_role(ref.view,primary)
			if guide:
				kind = "surface_projection"
			elif actual and not primary:
				kind = "multiview_actual"
			var name := append_file(job,lines,ref,i+1,kind)
			# Opposite-side images can still explain identity or silhouette,
			# but cannot be treated as evidence about visible marks in this pose.
			if yaw != null and not actual:
				for record in multiview.get("views",[]):
					var canonical_source: bool = look.has("face") and ref == look.face.crop and record.ref == look.face.ref
					if (record.ref == ref or canonical_source) and record.yaw*yaw < 0:
						lines.append("Файл %s — эталон противоположной стороны (%.1f°), только для общих черт внешности. Не используй его как образец видимых отметин заданного ракурса и не отражай его." % [name,record.yaw])
						break
			if actual:
				lines.append("Для №%d файл %s — реальный утверждённый размеченный ракурс %.1f° (заданный поворот %.1f°, знак задаёт сторону носа на экране). Размер эталона %d×%d. Координаты ниже относятся только к этому файлу, не к пикселям нового кадра." % [i+1,name,observed.yaw,yaw,observed.size[0],observed.size[1]])
				var roll: float = observed.get("roll",0.0)
				if roll != 0.0:
					var signed_roll := ("+" if roll > 0.0 else "")+str(roll)
					lines.append("Автор указал наклон исходного рисунка в плоскости экрана %s° (по часовой стрелке — плюс). Это угол исходника, не требование к новому кадру." % signed_roll)
				var labels: Array = observed.marks.keys()
				labels.sort()
				var normalized := MultiViewGuide.normalized_marks(observed)
				var calibration: Dictionary = multiview.get("calibration",{})
				var baseline := 0.0
				if not calibration.is_empty():
					baseline = MultiViewCalibration.baseline(observed,calibration)
					if baseline > 0.0:
						if roll != 0.0:
							lines.append("Для этого эталона начало — метка «%s», единица — вертикальное расстояние до метки «%s» после компенсации указанного автором наклона (%.1f px). Относительные смещения: x вправо, y вниз в выровненной плоскости исходного рисунка, в единицах этой вертикали. Это не исходные пиксели, не координаты нового кадра, не поправка перспективы или наклона в глубину и не 3D-геометрия." % [calibration.origin,calibration.scale,baseline])
						else:
							lines.append("Для этого эталона начало — метка «%s», единица — вертикальное расстояние до метки «%s» (%.1f px). Относительные смещения: x вправо, y вниз, в единицах этой вертикали, только 2D этого рисунка. Это не координаты нового кадра и не 3D-геометрия." % [calibration.origin,calibration.scale,baseline])
					else:
						if roll != 0.0:
							lines.append("В этом эталоне калибровочная вертикаль непригодна даже после компенсации указанного наклона: скрытая, неразмеченная, короткая, наклонная или перевёрнутая. Относительные смещения не вычислены; используй только проценты исходного изображения.")
						else:
							lines.append("В этом эталоне калибровочная вертикаль непригодна: скрытая, неразмеченная, короткая, наклонная или перевёрнутая. Относительные смещения не вычислены; используй только проценты исходного изображения.")
				for mark in labels:
					var point = observed.marks[mark]
					if point == null:
						lines.append("Метка «%s»: скрыта/не видна в этом утверждённом ракурсе." % mark)
					else:
						var percent: Array = normalized[mark]
						var line := "Метка «%s»: видима (%.1f, %.1f) в этом эталоне; %.3f%% ширины и %.3f%% высоты от левого верхнего угла исходного изображения." % [mark,point[0],point[1],percent[0]*100.0,percent[1]*100.0]
						if baseline > 0.0:
							if roll != 0.0:
								var offset := MultiViewCalibration.normalized_offset(observed,calibration,point)
								if offset.is_finite():
									line += " Смещение от начала: (%.4f, %.4f)." % [offset.x,offset.y]
							else:
								# Keep legacy scalar precision and prompt formatting at zero roll.
								var origin: Array = observed.marks[calibration.origin]
								line += " Смещение от начала: (%.4f, %.4f)." % [(point[0]-origin[0])/baseline,(point[1]-origin[1])/baseline]
						lines.append(line)
				lines.append("Неразмеченные признаки неизвестны, а не отсутствуют. Учитывай видимость в новом кадре; не выдумывай и не отражай скрытые детали. Для стороны поворота и расположения видимых отметин приоритет этого реального размеченного ракурса над остальными рисунками и приближённой проекцией; главный портрет остаётся источником внешности.")
			if look.has("face") and ref.file == look.face.ref.file and ref.file != look.face.crop.file:
				lines.append("Файл %s — исходный лист №%d для фигуры, причёски или деталей. Используй лишь утверждённые элементы этого героя; не копируй посторонних людей, фон, одежду вопреки заданию или лицо вместо вырезанного портрета." % [name,i+1])
			if guide:
				var turn: Dictionary = job.cast[i].turn
				lines.append("Для №%d файл %s показывает проекцию кожи. Поворот носа по экрану %.1f° %s, наклон %.1f° %s. Эта приближённая проекция задаёт расположение видимых отметин, а не новый утверждённый портрет. Сохрани веснушки, шрамы, постоянные складки и различимые в эталоне поры относительно века, переносицы и скул. Не добавляй невидимые в оригинале поры. Не дорисовывай скрытые или перекрытые детали и не отражай их на другую щёку. Игнорируй обрезку, прозрачный край и пустые области. Свет и тени перестрой по задаче, не копируй освещение проекции. В чёрно-белой манге передавай отметины штрихом или тоном утверждённого стиля, не навязывай цвет или фотореализм. Глубину и форму мимических складок адаптируй к выражению." % [i+1,name,absf(turn.yaw),"без поворота" if is_zero_approx(turn.yaw) else ("влево" if turn.yaw < 0 else "вправо"),absf(turn.pitch),"без наклона" if is_zero_approx(turn.pitch) else ("вверх" if turn.pitch < 0 else "вниз")])
				if projection_conflicts(requested,turn.yaw):
					lines.append("Внимание: заданный текстом ракурс «%s» расходится с углом проекции. Проекция не подтверждает этот ракурс; используй её только как приблизительную схему видимых деталей и уточни разногласие перед окончательной генерацией." % requested)
			if primary:
				job.cast[i].primary_reference = name
		if look.has("face"):
			var label := "исходный ракурс" if source_view in FACE_VIEWS else "исходный лист"
			lines.append("Главный портрет №%d — %s (%s: %s). Сохрани черты и возраст с этого портрета. Другие ракурсы уточняют объём, позу и выражение." % [i+1,job.cast[i].primary_reference,label,source_view])
		elif job.cast[i].primary_reference:
			lines.append("Основной эталон лица — "+job.cast[i].primary_reference+". Остальные эталоны уточняют объём лица, мимику, фигуру и детали; не заменяют его.")
		else:
			lines.append("Внимание: нет выбранного эталона лица. Сходство требует дополнительной ручной проверки; не заимствуй лицо из чужой роли или стиля.")
		if not job.cast[i].requested_view_available:
			lines.append("Внимание: нет выбранного эталона «%s»; не считай другой ракурс точной заменой." % requested)
		if emotion:
			if job.cast[i].expression_reference_available:
				lines.append("Мимику уточни по листу эмоций; неизменную форму лица бери из основного эталона.")
			else:
				lines.append("Нет выбранного листа эмоций; измени мимику, не меняя узнаваемую геометрию лица.")
		if role.has("kit"):
			lines.append("Комплект №%d «%s». Сохрани каждую вещь только у этого героя. Стороны указаны по телу владельца независимо от места в кадре. Не зеркаль их. Не меняй глаза и черты лица из-за очков, головного убора или одежды. В вопросах одежды эта опись важнее костюма на портрете. Учитывай перекрытия и границы кадра." % [i+1,role.kit.title])
			for j in role.kit.items.size():
				var file := Wardrobe.visible_file(role,j)
				var filename := ""
				if file:
					filename = append_file(job,lines,{"file":file,"view":"Деталь"},i+1,Wardrobe.TAG)
					job.files.back().piece = j+1
				lines.append(Wardrobe.instruction(i+1,role,j,filename))
	for extra in extras:
		if not extra is Dictionary or extra.get("view") not in VIEWS or not valid_file(extra.get("file")):
			error = "Проверьте дополнительную иллюстрацию"
			return {}
		append_file(job,lines,extra,0)
		if extra.has("lighting"):
			const Stage = preload("res://editor/blocking.gd")
			if not Stage.valid_light(extra.lighting) or not extra.has("figures"):
				error = "Обновите источники света на площадке"
				return {}
			job.files.back().lighting = extra.lighting.duplicate(true)
			lines.append(Stage.light_direction(extra.lighting))
		if extra.has("light_guide") and data.get("ink_active",0):
			if not valid_file(extra.light_guide) or not intact(extra.light_guide):
				error = "Обновите световую схему на площадке"
				return {}
			var guide := append_file(job,lines,{"file":extra.light_guide,"view":"Композиция"},0,"ink_light")
			lines.append(Ink.light_note(guide))
			if extra.has("eyes"):
				if not Ink.Guide.valid(extra.eyes):
					error = "Обновите ориентиры глаз на 3D-площадке"
					return {}
				job.files.back().eyes = extra.eyes.duplicate(true)
				lines.append(Ink.Guide.direction(extra.eyes))
		if extra.has("figures"):
			if not extra.figures is Array:
				error = "Проверьте метки 3D-постановки"
				return {}
			lines.append("Сохрани кадрирование, ракурс, позы и свет композиции. Цвета манекенов служат метками, не определяют внешность или одежду. Лицо бери из эталонов роли, одежду — из её задания.")
			for figure in extra.figures:
				if not figure is Dictionary or not figure.get("color") is String or not figure.get("key") is String:
					error = "Проверьте метки 3D-постановки"
					return {}
				if figure.has("fabric"):
					if not preload("res://editor/blocking.gd").valid_fabric(figure.fabric):
						error = "Обновите модель ткани на площадке"
						return {}
					lines.append(figure.color+" — "+preload("res://editor/drape.gd").note(figure.fabric))
				if not figure.key:
					lines.append(figure.color+" — фигура без привязки к портрету.")
					continue
				var slots := []
				for i in cast.size():
					if cast[i].key == figure.key:
						slots.append(i+1)
				if slots.size() != 1:
					error = "Укажите единственную роль для метки «%s» или обновите 3D-постановку" % figure.color
					return {}
				lines.append("%s — персонаж №%d." % [figure.color,slots[0]])
	if not Ink.bind_job(self,job,lines,ink_plan,exposure,extras.any(func(e): return e.get("relief",false) == true and e.has("figures"))):
		error = "Проверьте план и закреплённые образцы туши"
		return {}
	lines.append("\nПроверка результата: сравни каждое лицо и возраст с основным эталоном его номера, затем ракурс, позу, одежду и свет; в спорном случае нужен новый вариант.")
	job.prompt = "\n".join(lines)
	if not Ink.valid_job(data,job):
		error = "Образец рисовки нельзя использовать как лицо, вещь или композицию"
		return {}
	if not Wardrobe.valid_files(job):
		error = "Образец из гардероба уже привязан к вещи. Уберите его из остальных вложений и эталонов."
		return {}
	error = ""
	return job

func append_file(job: Dictionary, lines: PackedStringArray, ref: Dictionary, slot: int, kind := "") -> String:
	var name := "%02d_%02d.%s" % [slot,job.files.size()+1,ref.file.get_extension()]
	var item := {"file":ref.file,"view":ref.view,"name":name,"slot":slot,"sha256":ref.file.get_basename()}
	if kind:
		item.reference_role = kind
	job.files.append(item)
	# Preserve this exact format: the retry flow removes the previous candidate
	# line by matching its exported name and view.
	lines.append("%s — %s" % [name,ref.view])
	return name

func export_job(parent: String, job: Dictionary) -> String:
	# Output names always derive from local ordinals, never from imported paths.
	error = "Выберите доступную папку"
	if job.is_empty() or not DirAccess.dir_exists_absolute(parent):
		return ""
	var active := int(data.get("ink_active",0))
	if active and (not job.get("ink") is Dictionary or job.ink.get("version") != active):
		error = "У задания другой стиль. Верните его версию на вкладке «Стиль» или создайте новое задание."
		return ""
	var next := data.duplicate(true)
	next.jobs.append(job.duplicate(true))
	if not valid(next):
		error = "Проверьте новое задание"
		return ""
	for role in job.cast:
		if role.has("multiview_reference") and not multiview_view_intact(role.multiview_reference):
			error = "Исходник размеченного ракурса отсутствует, изменён или имеет неверный размер"
			return ""
	for i in job.files.size():
		var item: Dictionary = job.files[i]
		if not intact(item.file) or item.name != "%02d_%02d.%s" % [item.slot,i+1,item.file.get_extension()]:
			error = "Не найден или изменён эталон " + item.view
			return ""
	var out := parent.path_join("Frame-"+job.id.left(12))
	if DirAccess.make_dir_absolute(out) != OK:
		return ""
	var copied := []
	var ok := true
	for item in job.files:
		var path := out.path_join(item.name)
		copied.append(path)
		if DirAccess.copy_absolute(folder.path_join(item.file),path) != OK or FileAccess.get_sha256(path) != item.sha256:
			ok = false
			break
	var prompt_path := out.path_join("prompt.txt")
	if ok:
		var writer := FileAccess.open(prompt_path,FileAccess.WRITE)
		if writer:
			writer.store_string(job.prompt)
			writer.close()
		ok = writer != null and FileAccess.get_file_as_string(prompt_path) == job.prompt
	var manifest := out.path_join("manifest.json")
	error = "Не удалось записать задание"
	if ok and Storage.write(manifest,job) and save(next):
		return out
	for path in copied + [manifest,manifest+".tmp",prompt_path]:
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(out)
	return ""

func submit(job_id: String, path: String) -> String:
	var ref := attach(path,"Деталь")
	if ref.is_empty():
		return ""
	var item := {"id":uid(),"job":job_id,"file":ref.file,"state":"pending","notes":""}
	var next := data.duplicate(true)
	next.results.append(item)
	return item.id if save(next) else ""

static func asset(item: Dictionary) -> String:
	return "frame-"+item.id+"."+item.file.get_extension()

func job_by_id(id: String) -> Dictionary:
	for job in data.jobs:
		if job.id == id:
			return job
	return {}

func face_input(result_id: String, slot: int) -> Dictionary:
	error = "Выберите непроверенный результат и героя с закреплённым портретом"
	for item in data.results:
		if item.id != result_id or item.state != "pending":
			continue
		var job := job_by_id(item.job)
		if slot < 1 or slot > job.cast.size():
			return {}
		var role: Dictionary = job.cast[slot-1]
		if not role.has("face"):
			return {}
		var face: Dictionary = find(role.key).face
		error = "Исходник, портрет или результат изменился. Верните точную копию."
		for file in [item.file,face.ref.file,face.crop.file]:
			if not intact(file):
				return {}
		var portrait := Image.load_from_file(folder.path_join(face.ref.file))
		var frame := Image.load_from_file(folder.path_join(item.file))
		if not Face.fits(portrait,face) or frame == null:
			return {}
		error = ""
		return {"item":item,"portrait":portrait,"face":face,"frame":frame,"role":role}
	return {}

func confirm_face(id: String, slot: int, marks: Array, decision := "matched") -> bool:
	var pair := face_input(id,slot)
	if pair.is_empty():
		return false
	var proof := {"face":pair.role.face,"frame":pair.item.file,"status":decision}
	if decision == "matched":
		proof.merge(Face.record(pair.frame,marks))
		if not Face.valid_marks(proof):
			error = "Проверьте положение двух глаз и подбородка"
			return false
	var next := data.duplicate(true)
	for item in next.results:
		if item.id == id:
			item.get_or_add("checks",{})[str(slot)] = proof
			return save(next)
	return false

func imprint_face(id: String, slot: int, marks: Array, keep_mouth := false) -> String:
	var pair := face_input(id,slot)
	if pair.is_empty():
		return ""
	var target := Face.record(pair.frame,marks)
	var copy := Face.imprint(pair.portrait,pair.face,pair.frame,target,keep_mouth)
	if copy == null:
		error = "Нет изменённых пикселей. Проверьте положение меток."
		return ""
	var ref := save_image(copy)
	if ref.is_empty():
		return ""
	var item := {"id":uid(),"job":pair.item.job,"file":ref.file,"state":"pending","notes":"",
		"parent":id,"slot":slot,"marks":target.marks,"size":target.size,"keep_mouth":keep_mouth}
	var next := data.duplicate(true)
	next.results.append(item)
	return item.id if save(next) else ""

func transfer_skin(id: String, slot: int, zone: String, points: Array, amount: float) -> String:
	var pair := face_input(id,slot)
	if pair.is_empty():
		return ""
	var frame: Image = pair.frame
	var patch := {"zone":zone,"quad":points.duplicate(true),"amount":amount,"size":[frame.get_width(),frame.get_height()]}
	error = "Проверьте участок кожи и четыре точки в кадре"
	if not SurfaceMap.valid_patch(patch,pair.face):
		return ""
	var image := SurfaceMap.transfer(pair.portrait,pair.face.skin.zones[zone],frame,points,amount)
	if image == null:
		error = "На этом участке нет видимого изменения"
		return ""
	var ref := save_image(image)
	if ref.is_empty():
		return ""
	var item := {"id":uid(),"job":pair.item.job,"file":ref.file,"state":"pending","notes":"",
		"parent":id,"slot":slot,"skin_patch":patch}
	var next := data.duplicate(true)
	next.results.append(item)
	return item.id if save(next) else ""

# A local correction samples only the untouched candidate. The target is
# chosen by the author, not inferred from a diagnostic or determined by an
# approved reference's pixels. The selected label and reference identify the
# immutable role under review; they never replace any source artwork.
func move_landmark(id: String, slot: int, patch: Dictionary) -> String:
	error = "Проверьте видимую метку, безопасную область кожи и три точки переноса"
	if not LandmarkPatch.valid_patch(patch):
		return ""
	var input := landmark_review_input(id,slot,patch.ref)
	if input.is_empty():
		return ""
	if input.item.state != "pending":
		error = "Исправление доступно только для варианта на проверке"
		return ""
	if input.record.marks.get(patch.label) == null:
		error = "Метка скрыта или не размечена в точном эталоне этой версии"
		return ""
	var frame: Image = input.frame
	if int(patch.size[0]) != frame.get_width() or int(patch.size[1]) != frame.get_height():
		error = "Размер фиксированной области не совпадает с исходным кандидатом"
		return ""
	var image := LandmarkPatch.render(frame,patch)
	if image == null:
		error = "Перенос не выполнен: проверьте границы, фон кожи и неперекрывающиеся участки"
		return ""
	var ref := save_image(image)
	if ref.is_empty():
		return ""
	if ref.file == input.item.file:
		error = "В исправлении нет изменённых пикселей"
		return ""
	var item := {"id":uid(),"job":input.item.job,"file":ref.file,"state":"pending","notes":"",
		"parent":id,"slot":slot,"mark_patch":patch.duplicate(true)}
	var next := data.duplicate(true)
	next.results.append(item)
	return item.id if save(next) else ""

func resize_accessory(id: String, slot: int, patch: Dictionary) -> String:
	error = "Проверьте размер, границы рисунка, непрозрачность и видимость вещи"
	for parent in data.results:
		if parent.id != id or parent.state != "pending" or not intact(parent.file):
			continue
		var job := job_by_id(parent.job)
		if slot < 1 or slot > job.cast.size():
			return ""
		var role: Dictionary = job.cast[slot-1]
		var frame := Image.load_from_file(folder.path_join(parent.file))
		var image := Accessory.render(frame,patch,role)
		if not image or not kit_intact(role):
			return ""
		var ref := save_image(image)
		if ref.is_empty():
			return ""
		var item := {"id":uid(),"job":parent.job,"file":ref.file,"state":"pending","notes":"",
			"parent":id,"slot":slot,"accessory_patch":patch.duplicate(true)}
		var next := data.duplicate(true)
		next.results.append(item)
		return item.id if save(next) else ""
	return ""

func kit_intact(role: Dictionary) -> bool:
	for i in role.kit.items.size():
		var file := Wardrobe.visible_file(role,i)
		if file and not intact(file):
			return false
	return true

func confirm_kit(id: String, slot: int, decisions: Array) -> bool:
	var next := data.duplicate(true)
	error = "Выберите непроверенный вариант и роль с комплектом"
	for item in next.results:
		if item.id != id or item.state != "pending":
			continue
		var job := job_by_id(item.job)
		if slot < 1 or slot > job.cast.size():
			return false
		var role: Dictionary = job.cast[slot-1]
		if not role.has("kit"):
			return false
		if not intact(item.file) or not kit_intact(role):
			error = "Изменён кадр или образец вещи. Верните исходники."
			return false
		item.get_or_add("wardrobe_checks",{})[str(slot)] = {"frame":item.file,"kit":role.kit.id,"decisions":decisions.duplicate()}
		return save(next)
	return false

func ink_intact(job: Dictionary, item: Dictionary) -> bool:
	if not job.has("ink") or not intact(item.file):
		return false
	for file in data.ink_editions[int(job.ink.version)-1]:
		if not intact(file):
			return false
	return true

func confirm_ink(id: String, marks: Array, probes := {}, guide_probes := {}, regions := {}, patches := {}) -> bool:
	error = "Укажите решение для каждого пункта"
	if not Ink.Proof.valid_regions(regions) or not Ink.Proof.valid_regions(patches,Ink.Proof.PATCHES):
		error = "Проверьте границы выбранных участков"
		return false
	if not Ink.valid_marks(marks) or not Ink.Probe.valid(probes) or not Ink.Probe.valid(guide_probes):
		return false
	var next := data.duplicate(true)
	error = "Сначала выберите кадр на проверке"
	for item in next.results:
		if item.id != id or item.state != "pending":
			continue
		var job := job_by_id(item.job)
		if not ink_intact(job,item):
			error = "Нет точной копии кадра или образцов туши"
			return false
		item.ink_check = {"candidate":id,"frame":item.file,"job":job.id,"version":job.ink.version,"marks":marks.duplicate(),"probes":probes.duplicate(true),"guide_probes":guide_probes.duplicate(true)}
		if regions:
			item.ink_check.regions = regions.duplicate(true)
		if patches:
			item.ink_check.patches = patches.duplicate(true)
		return save(next)
	return false

func review(id: String, accepted: bool, notes: String) -> bool:
	var next := data.duplicate(true)
	error = "Выберите непроверенный вариант"
	for item in next.results:
		if item.id != id or item.state != "pending":
			continue
		item.notes = notes.strip_edges()
		item.state = "accepted" if accepted else "rejected"
		if not accepted:
			return save(next)
		var job := job_by_id(item.job)
		if job.has("ink") and (not Ink.ready(item,job) or not ink_intact(job,item)):
			error = "Сверьте рисунок с образцами туши и устраните замечания"
			return false
		for i in job.cast.size():
			var role: Dictionary = job.cast[i]
			if role.has("kit") and (not Wardrobe.ready(item,i+1,role) or not kit_intact(role)):
				error = "Проверьте комплект и образцы героя №%d" % (i+1)
				return false
			if not role.has("face"):
				continue
			if not item.get("checks",{}).has(str(i+1)):
				error = "Сначала сверьте лицо №%d · %s · %s" % [i+1,role.name,role.look]
				return false
			if not intact(role.face) or not intact(find(role.key).face.ref.file):
				error = "Эталон лица отсутствует или изменён"
				return false
		var art := root.path_join("art")
		var dest := art.path_join(asset(item))
		error = "Не удалось перенести рисунок в библиотеку"
		if not intact(item.file) or DirAccess.open(root).is_link("art") or DirAccess.make_dir_recursive_absolute(art) != OK:
			return false
		if FileAccess.file_exists(dest) or DirAccess.open(art).is_link(asset(item)):
			return false
		if DirAccess.copy_absolute(folder.path_join(item.file),dest) == OK and FileAccess.get_sha256(dest) == item.file.get_basename() and save(next):
			return true
		DirAccess.remove_absolute(dest)
		return false
	return false
