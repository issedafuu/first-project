extends "res://editor/identity.gd"

func build(project: String, scene: String, goal: String, cast: Array, extras := [], style := 0) -> Dictionary:
	error = "Укажите задачу кадра и добавьте персонажа"
	if locked or recovered or not goal.strip_edges() or cast.is_empty() or not scene:
		return {}
	var job := {"id":uid(),"project":project,"scene":scene,"goal":goal.strip_edges(),
		"cast":cast.duplicate(true),"files":[]}
	var lines := PackedStringArray(["Задача кадра — "+job.goal,
		"Сохрани индивидуальные черты по приложенным эталонам. Не смешивай лица и одежду разных людей."])
	job.style = style
	if style > 0 and style <= data.styles.size():
		var design: Dictionary = data.styles[style-1]
		lines.append("Стиль проекта — "+design.text)
		append_file(job,lines,{"file":design.file,"view":"Стиль"},0)
	for i in cast.size():
		var role: Dictionary = cast[i]
		var look := find(role.key)
		error = "Выберите облик и укажите ракурс, позу и место в кадре"
		if look.is_empty() or not role.direction.strip_edges():
			return {}
		var who := "%d. %s · %s" % [i+1,look.name,look.look]
		job.cast[i].merge({"character_id":look.character_id,"look_id":look.look_id,
			"look_revision":look.look_revision,"name":look.name,"look":look.look},true)
		lines.append("\n"+who)
		lines.append("Сохранить — "+look.keep)
		for pair in [["Допускается",look.change],["Исключить",look.avoid],["Одежда и детали",role.outfit],["Постановка",role.direction]]:
			if pair[1]:
				lines.append(pair[0]+" — "+pair[1])
		var refs: Array = role.get("refs",look.refs)
		if refs.is_empty():
			error = "Выберите эталоны"
			return {}
		for ref in refs:
			if not look.refs.has(ref):
				error = "Рисунок не принадлежит выбранной версии"
				return {}
			append_file(job,lines,ref,i+1)
	for extra in extras:
		append_file(job,lines,extra,0)
		if extra.has("figures"):
			lines.append("Сохрани кадрирование, ракурс, позы и свет композиции. Цвета манекенов служат метками. Внешность и одежду бери из эталонов персонажей.")
			for figure in extra.figures:
				if not figure.key:
					lines.append(figure.color+" — фигура без привязки к портрету.")
					continue
				var slot := cast.find_custom(func(role): return role.key == figure.key)
				if slot < 0:
					error = "Верните облик для метки «%s» или обновите 3D-постановку" % figure.color
					return {}
				lines.append("%s — персонаж №%d." % [figure.color,slot+1])
	job.prompt = "\n".join(lines)
	error = ""
	return job

func append_file(job: Dictionary, lines: PackedStringArray, ref: Dictionary, slot: int):
	var name := "%02d_%02d.%s" % [slot,job.files.size()+1,ref.file.get_extension()]
	job.files.append({"file":ref.file,"view":ref.view,"name":name,"slot":slot,"sha256":ref.file.get_basename()})
	lines.append("%s — %s" % [name,ref.view])

func export_job(parent: String, job: Dictionary) -> String:
	# Output names always derive from local ordinals, never from imported paths.
	error = "Выберите доступную папку"
	if job.is_empty() or not DirAccess.dir_exists_absolute(parent):
		return ""
	var next := data.duplicate(true)
	next.jobs.append(job.duplicate(true))
	if not valid(next):
		error = "Проверьте новое задание"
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
