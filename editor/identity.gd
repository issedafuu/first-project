extends RefCounted

# Author data is never embedded in a story node. Images are immutable, addressed
# by content. Only the catalogue is replaced, using the project's backup writer.
const Storage = preload("res://storage.gd")
const VIEWS = ["Лицо","Анфас","Три четверти","Профиль","В полный рост","Эмоции","Поза","Деталь","Эскиз","Стиль","Композиция","Стык","Исправляемый кадр"]
const FIELDS = ["name","look","keep","change","avoid","notes"]
const FORMATS = ["png","jpg","jpeg","webp"]
var root: String
var folder: String
var index: String
var data := {"version":1,"looks":[],"jobs":[],"results":[],"styles":[]}
var error := ""
var revision := ""
var locked := false
var recovered := false

static func uid() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func hex(value, length: int) -> bool:
	return value is String and value.length() == length and value == value.to_lower() and value.is_valid_hex_number(false) and value[0] not in ["+","-"]

static func valid_file(value) -> bool:
	return value is String and hex(value.get_basename(),64) and value.get_extension() in FORMATS

func _init(base: String):
	root = base
	folder = root.path_join("identity")
	index = folder.path_join("book.json")
	var parent := DirAccess.open(root)
	if not parent or parent.is_link("identity"):
		locked = true
		error = "Проверьте папку проекта"
		return
	if not DirAccess.dir_exists_absolute(folder):
		return
	var dir := DirAccess.open(folder)
	if not dir:
		locked = true
		error = "Нет доступа к паспортам"
		return
	for file in ["book.json","book.json.bak","book.json.tmp"]:
		if dir.is_link(file):
			locked = true
			error = "Вместо ссылки нужен файл паспортов"
			return
	revision = stamp()
	if not revision and not FileAccess.file_exists(index+".bak"):
		return
	var book = Storage.read(index)
	if not valid(book):
		book = Storage.read(index+".bak")
		if not valid(book):
			locked = true
			error = "Паспорта повреждены. Запись отключена."
			return
		recovered = true
		error = "Открыта резервная версия. Сохраните проект как новый."
	data = book

func stamp() -> String:
	return FileAccess.get_sha256(index) if FileAccess.file_exists(index) else ""

static func valid(book) -> bool:
	if not book is Dictionary or not float_revision(book.get("version"),1) or book.version != 1:
		return false
	for key in ["looks","jobs","results","styles"]:
		if not book.get(key) is Array:
			return false
	var seen := {}
	var links := {}
	for look in book.looks:
		if not look is Dictionary or not hex(look.get("character_id"),32) or not hex(look.get("look_id"),32):
			return false
		for field in FIELDS:
			if not look.get(field) is String:
				return false
		var previous: Dictionary = seen.get(look.look_id,{})
		if not float_revision(look.get("look_revision"),book.looks.size()):
			return false
		if previous.get("character_id",look.character_id) != look.character_id or look.get("look_revision") != previous.get("look_revision",0)+1:
			return false
		if not look.get("refs") is Array or look.refs.is_empty():
			return false
		for ref in look.refs:
			if not ref is Dictionary or ref.get("view") not in VIEWS or not valid_file(ref.get("file")):
				return false
		seen[look.look_id] = look
		links[look.look_id+"@"+str(int(look.look_revision))] = look
	var stages = book.get("stages",{})
	if not stages is Dictionary:
		return false
	for scene in stages:
		if not scene is String or scene.is_empty() or not preload("res://editor/blocking.gd").valid(stages[scene],links):
			return false
	var style_count := 0
	for style in book.styles:
		style_count += 1
		if not style is Dictionary or not float_revision(style.get("revision"),book.styles.size()) or style.get("revision") != style_count or not style.get("text") is String or not valid_file(style.get("file")):
			return false
	var jobs := {}
	for job in book.jobs:
		if not job is Dictionary or not hex(job.get("id"),32) or jobs.has(job.id):
			return false
		for key in ["scene","project","goal","prompt"]:
			if not job.get(key) is String:
				return false
		if not job.get("cast") is Array or job.cast.is_empty() or not job.get("files") is Array:
			return false
		for role in job.cast:
			if not role is Dictionary or not role.get("key") is String or not links.has(role.key):
				return false
			if not role.get("outfit") is String or not role.get("direction") is String:
				return false
			var look: Dictionary = links[role.key]
			if not float_revision(role.get("look_revision"),book.looks.size()) or role.look_revision != look.look_revision or role.get("character_id") != look.character_id or role.get("look_id") != look.look_id:
				return false
			if not role.get("refs") is Array or role.refs.is_empty():
				return false
			for ref in role.refs:
				if not ref is Dictionary or ref not in look.refs:
					return false
		if job.files.is_empty() or not float_revision(job.get("style",0),style_count):
			return false
		var number := 0
		for item in job.files:
			number += 1
			if not item is Dictionary or not valid_file(item.get("file")) or item.get("view") not in VIEWS:
				return false
			if not float_revision(item.get("slot"),job.cast.size()) or item.get("sha256") != item.file.get_basename():
				return false
			if item.get("name") != "%02d_%02d.%s" % [item.slot,number,item.file.get_extension()]:
				return false
			if item.slot and {"file":item.file,"view":item.view} not in job.cast[int(item.slot)-1].refs:
				return false
		jobs[job.id] = true
	var results := {}
	for item in book.results:
		if not item is Dictionary or not hex(item.get("id"),32) or not valid_file(item.get("file")):
			return false
		if not hex(item.get("job"),32) or not jobs.has(item.job) or not item.get("notes") is String:
			return false
		if results.has(item.id):
			return false
		results[item.id] = true
		if item.get("state") not in ["pending","accepted","rejected"]:
			return false
	return true

static func float_revision(value, maximum: int) -> bool:
	return (value is float or value is int) and value >= 0 and value <= maximum and value == floor(value)

func add_style(text: String, path: String) -> bool:
	if not text.strip_edges():
		error = "Опишите стиль проекта"
		return false
	var ref := attach(path,"Стиль")
	if ref.is_empty():
		return false
	var next := data.duplicate(true)
	next.styles.append({"file":ref.file,"text":text.strip_edges(),"revision":next.styles.size()+1})
	return save(next)

func save(next: Dictionary) -> bool:
	if locked or recovered or stamp() != revision:
		error = "Паспорта изменены или восстановлены. Откройте заново либо сохраните проект как новый."
		return false
	if not valid(next) or DirAccess.make_dir_recursive_absolute(folder) != OK or not Storage.write(index,next):
		error = "Не удалось записать паспорта"
		return false
	data = next
	revision = stamp()
	error = ""
	return true

func intact(file: String) -> bool:
	var dir := DirAccess.open(folder)
	return valid_file(file) and dir != null and not dir.is_link(file) and dir.file_exists(file) and FileAccess.get_sha256(folder.path_join(file)) == file.get_basename()

func attach(path: String, view: String) -> Dictionary:
	error = "Нужен читаемый PNG, WebP или JPEG"
	var ext := path.get_extension().to_lower()
	if locked or recovered or ext not in FORMATS or view not in VIEWS or not FileAccess.file_exists(path):
		return {}
	var image := Image.load_from_file(path)
	if not image or image.is_empty():
		return {}
	var file := FileAccess.get_sha256(path)+"."+ext
	error = "Не удалось сохранить эталон. Проверьте копию и исходный файл."
	if not valid_file(file) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return {}
	var target := folder.path_join(file)
	if DirAccess.open(folder).is_link(file):
		return {}
	if not FileAccess.file_exists(target) and DirAccess.copy_absolute(path,target) != OK:
		return {}
	if not intact(file):
		return {}
	error = ""
	return {"view":view,"file":file}

static func key(look: Dictionary) -> String:
	return look.look_id+"@"+str(int(look.look_revision))

func find(code: String) -> Dictionary:
	for item in data.looks:
		if key(item) == code:
			return item
	return {}

func approve(fields: Dictionary, refs: Array, person := "", look_id := "") -> Dictionary:
	error = "Укажите имя, облик, неизменные черты и добавьте хотя бы один рисунок"
	if locked or recovered or refs.is_empty():
		return {}
	var look := {}
	for field in FIELDS:
		look[field] = fields.get(field,"").strip_edges()
	if not look.name or not look.look or not look.keep:
		return {}
	for ref in refs:
		if not intact(ref.file):
			error = "Отсутствует или изменён эталон " + ref.view
			return {}
	look.character_id = person if person else uid()
	look.look_id = look_id if look_id else uid()
	look.look_revision = 1
	for previous in data.looks:
		if previous.look_id == look.look_id:
			look.look_revision += 1
	look.refs = refs.duplicate(true)
	var next := data.duplicate(true)
	next.looks.append(look)
	return look if save(next) else {}

# Only known images and the currently validated index cross the author boundary.
func transfer(target: String) -> String:
	if locked:
		return error
	if data.looks.is_empty() and data.styles.is_empty() and data.get("stages",{}).is_empty():
		return ""
	var dest := target.path_join("identity")
	var files := {}
	for look in data.looks:
		for ref in look.refs:
			files[ref.file] = true
	for style in data.styles:
		files[style.file] = true
	for job in data.jobs:
		for item in job.files:
			files[item.file] = true
	for item in data.results:
		files[item.file] = true
	for file in files:
		if not intact(file):
			return "Отсутствует или изменён файл паспорта " + file.left(12)
	if DirAccess.make_dir_absolute(dest) != OK:
		return "Не удалось создать папку паспортов"
	if files.is_empty() and Storage.write(dest.path_join("book.json"),data):
		return ""
	var copied := []
	var accepted := []
	for item in data.results:
		if item.state == "accepted":
			var art := target.path_join("art")
			var frame := art.path_join("frame-"+item.id+"."+item.file.get_extension())
			if FileAccess.file_exists(frame) and FileAccess.get_sha256(frame) != item.file.get_basename():
				for path in accepted:
					DirAccess.remove_absolute(path)
				DirAccess.remove_absolute(dest)
				return "Содержимое принятого кадра изменилось"
			if not FileAccess.file_exists(frame):
				if DirAccess.make_dir_recursive_absolute(art) != OK or DirAccess.copy_absolute(folder.path_join(item.file),frame) != OK:
					DirAccess.remove_absolute(frame)
					for path in accepted:
						DirAccess.remove_absolute(path)
					DirAccess.remove_absolute(dest)
					return "Не удалось перенести принятый кадр"
				accepted.append(frame)
	for file in files:
		copied.append(file)
		var path := dest.path_join(file)
		if DirAccess.copy_absolute(folder.path_join(file),path) != OK or FileAccess.get_sha256(path) != file.get_basename():
			break
		if copied.size() == files.size() and Storage.write(dest.path_join("book.json"),data):
			return ""
	for path in accepted:
		DirAccess.remove_absolute(path)
	for name in copied + ["book.json.tmp","book.json"]:
		DirAccess.remove_absolute(dest.path_join(name))
	DirAccess.remove_absolute(dest)
	return "Не удалось скопировать паспорта"
