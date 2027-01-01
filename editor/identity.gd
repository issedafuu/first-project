extends RefCounted

# Author data is never embedded in a story node. Images are immutable, addressed
# by content. Only the catalogue is replaced, using the project's backup writer.
const Ink = preload("res://editor/ink.gd")
const Pocherk = preload("res://editor/pocherk_book.gd")
const Accessory = preload("res://editor/accessory_patch.gd")
const Wardrobe = preload("res://editor/wardrobe.gd")
const SurfaceMap = preload("res://editor/skin.gd")
const MarkPatch = preload("res://editor/mark_patch.gd")
const Face = preload("res://editor/face.gd")
const Multiview = preload("res://editor/multiview.gd")
const Storage = preload("res://storage.gd")
const VIEWS = ["Лицо","Анфас","Три четверти","Профиль","В полный рост","Эмоции","Поза","Деталь","Эскиз","Стиль","Композиция","Стык","Исправляемый кадр"]
const FIELDS = ["name","look","keep","change","avoid","notes"]
const FORMATS = ["png","jpg","jpeg","webp"]
var root: String
var folder: String
var index: String
var data := {"version":1,"looks":[],"jobs":[],"results":[],"styles":[]}
# Keep a separate committed snapshot. Public catalogue dictionaries are used by
# editor panels, so their references cannot be trusted as the write baseline.
var _committed := data.duplicate(true)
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
	_committed = book.duplicate(true)

# Recheck the layout at mutation time: a project directory may have changed
# since its Studio window was opened.
func safe_layout() -> bool:
	var parent := DirAccess.open(root)
	if not parent or parent.is_link("identity") or parent.file_exists("identity"):
		return false
	if not DirAccess.dir_exists_absolute(folder):
		return true
	var dir := DirAccess.open(folder)
	if not dir:
		return false
	for name in ["book.json","book.json.bak","book.json.tmp"]:
		if dir.is_link(name) or dir.dir_exists(name):
			return false
	return true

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
		if look.has("face"):
			if not Face.valid_anchor(look.face,look.refs) or not valid_file(look.face.crop.file):
				return false
			if look.face.has("skin") and not SurfaceMap.valid_map(look.face.skin,look.face):
				return false
		elif previous.has("face"):
			return false
		if not Multiview.valid(look.get("multiview",{}),look.refs):
			return false
		seen[look.look_id] = look
		links[look.look_id+"@"+str(int(look.look_revision))] = look
	if not book.get("wardrobe",[]) is Array:
		return false
	var kits := {}
	for kit in book.get("wardrobe",[]):
		if not kit is Dictionary or kit.size() != 4 or not hex(kit.get("id"),32) or kits.has(kit.id):
			return false
		if not hex(kit.get("look_id"),32) or not seen.has(kit.look_id) or not Wardrobe.valid_parts(kit.get("title"),kit.get("items")):
			return false
		for part in kit.items:
			if part.file and not valid_file(part.file):
				return false
		kits[kit.id] = kit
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
	if not Ink.valid_bank(book):
		return false
	for pair in book.get("ink_editions",[]):
		for path in pair:
			if not valid_file(path):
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
		var owners := {}
		for role in job.cast:
			if not role is Dictionary or not role.get("key") is String or not links.has(role.key):
				return false
			if not role.get("outfit") is String or not role.get("direction") is String:
				return false
			var look: Dictionary = links[role.key]
			if not Wardrobe.valid_role(role,look,kits):
				return false
			if not float_revision(role.get("look_revision"),book.looks.size()) or role.look_revision != look.look_revision or role.get("character_id") != look.character_id or role.get("look_id") != look.look_id:
				return false
			if not role.get("refs") is Array or role.refs.is_empty():
				return false
			if look.has("face"):
				if role.get("face") != look.face.crop.file or role.refs.front() != look.face.crop:
					return false
				if owners.get(role.face,look.character_id) != look.character_id:
					return false
				owners[role.face] = look.character_id
			elif role.has("face"):
				return false
			if role.has("turn") or role.has("projection"):
				if not look.has("face") or not SurfaceMap.matches_pose(look.face,role.get("turn")):
					return false
				if not role.get("projection") is Dictionary or role.projection.get("view") != "Деталь" or not valid_file(role.projection.get("file")) or role.projection not in role.refs:
					return false
			if role.has("multiview_reference") or role.has("multiview_requested_yaw"):
				var yaw = role.get("multiview_requested_yaw")
				var views: Dictionary = look.get("multiview",{})
				if not Face.finite(yaw) or absf(yaw) > 90 or views.is_empty():
					return false
				# The recorded request must match the signed angle in its role, not
				# just a valid reference selected for an unrelated angle.
				if role.has("turn") and not is_equal_approx(yaw,role.turn.yaw):
					return false
				if role.has("view_yaw") and (not Multiview.valid_yaw(role.view_yaw) or not is_equal_approx(yaw,role.view_yaw)):
					return false
				if not role.has("turn") and not role.has("view_yaw") and (not is_zero_approx(yaw) or role.get("requested_view","") != "Анфас"):
					return false
				var closest: Dictionary = Multiview.nearest(views,yaw)
				if closest.is_empty():
					if role.has("multiview_reference"):
						return false
				elif role.get("multiview_reference") != closest or closest.ref not in role.refs:
					return false
			for ref in role.refs:
				if not ref is Dictionary or (ref not in look.refs and ref != look.get("face",{}).get("crop") and ref != role.get("projection")):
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
			if item.slot and item.get("reference_role") != Wardrobe.TAG and {"file":item.file,"view":item.view} not in job.cast[int(item.slot)-1].refs:
				return false
		for i in job.cast.size():
			var role: Dictionary = job.cast[i]
			if role.has("projection") and not job.files.any(func(f): return f.slot == i+1 and f.file == role.projection.file and f.get("reference_role") == "surface_projection"):
				return false
			if role.has("multiview_reference") and not job.files.any(func(f): return f.slot == i+1 and f.file == role.multiview_reference.ref.file and f.view == role.multiview_reference.ref.view):
				return false
			if role.has("face") and not job.files.any(func(f): return f.slot == i+1 and f.file == role.face and f.view == "Лицо"):
				return false
		if not Ink.valid_job(book,job) or not Wardrobe.valid_files(job):
			return false
		jobs[job.id] = job
	var results := {}
	for item in book.results:
		if not item is Dictionary or not hex(item.get("id"),32) or not valid_file(item.get("file")):
			return false
		if not hex(item.get("job"),32) or not jobs.has(item.job) or not item.get("notes") is String:
			return false
		if results.has(item.id):
			return false
		if item.get("state") not in ["pending","accepted","rejected"] or not Face.checks_valid(item,jobs[item.job]):
			return false
		if not Ink.valid_review(item,jobs[item.job]) or not Wardrobe.checks_valid(item,jobs[item.job]):
			return false
		if (item.has("skin_patch") or item.has("mark_patch") or item.has("accessory_patch")) and not item.has("parent"):
			return false
		if item.has("parent"):
			if not item.get("keep_mouth",false) is bool or not item.parent is String or not results.has(item.parent) or results[item.parent].job != item.job:
				return false
			var slot = item.get("slot")
			if not float_revision(slot,jobs[item.job].cast.size()) or not slot:
				return false
			var role: Dictionary = jobs[item.job].cast[int(slot)-1]
			var owner: Dictionary = links[role.key]
			if item.has("accessory_patch"):
				for conflict in ["mark_patch","skin_patch","marks","size","keep_mouth"]:
					if item.has(conflict):
						return false
				if not Accessory.valid(item.accessory_patch,role):
					return false
			elif item.has("mark_patch"):
				# This is an independent local correction, not a combination of
				# earlier face/skin transfer metadata. It needs no pinned face.
				for conflict in ["skin_patch","marks","size","keep_mouth"]:
					if item.has(conflict):
						return false
				if mark_patch_view(item.mark_patch,owner).is_empty():
					return false
			else:
				if not role.has("face"):
					return false
				if item.has("skin_patch"):
					if not SurfaceMap.valid_patch(item.skin_patch,owner.face):
						return false
				elif not Face.valid_marks(item):
					return false
		results[item.id] = item
	return Pocherk.valid(book,links,jobs,results)

# The approved reference and its visible label belong to the exact look
# revision selected by the parent job (not merely a newer similar view).
static func mark_patch_view(patch, look: Dictionary) -> Dictionary:
	if not MarkPatch.valid_patch(patch) or patch.ref not in look.get("refs",[]):
		return {}
	for record in look.get("multiview",{}).get("views",[]):
		if record.ref == patch.ref and Multiview.valid_view(record) and record.marks.get(patch.label) != null:
			return record
	return {}

static func float_revision(value, maximum: int) -> bool:
	return (value is float or value is int) and value >= 0 and value <= maximum and value == floor(value)

func add_kit(code: String, title: String, items: Array) -> Dictionary:
	var look := find(code)
	error = "Укажите название комплекта, отдельные названия и постоянные особенности вещей"
	if look.is_empty() or not Wardrobe.valid_parts(title,items):
		return {}
	for part in items:
		if not part.file:
			continue
		if not intact(part.file):
			error = "Отсутствует рисунок предмета «%s»" % part.name
			return {}
		for other in data.looks:
			if other.get("face",{}).get("crop",{}).get("file") == part.file or other.refs.any(func(ref): return ref.file == part.file and ref.view != "Деталь"):
				error = "Возьмите отдельный фрагмент вещи без лица и фигуры"
				return {}
	for kit in data.get("wardrobe",[]):
		if kit.look_id == look.look_id and kit.title == title and kit.items == items:
			error = ""
			return kit.duplicate(true)
	var kit := {"id":uid(),"look_id":look.look_id,"title":title,"items":items.duplicate(true)}
	var next := data.duplicate(true)
	next.get_or_add("wardrobe",[]).append(kit)
	return kit if save(next) else {}

func set_ink(version: int) -> bool:
	var bank: Array = data.get("ink_editions",[])
	if version < 0 or version > bank.size():
		error = "Нет такой версии туши"
		return false
	var next := data.duplicate(true)
	next.ink_active = version
	return save(next)

func pin_character_ink() -> bool:
	var paths := []
	if Ink.Style.definition.is_empty():
		error = "Не удалось проверить правила почерка"
		return false
	for ref in Ink.Style.definition.references:
		var path: String = Ink.Style.ROOT+ref.file
		if FileAccess.get_sha256(path) != ref.sha256:
			error = "Восстановите образец "+ref.file
			return false
		paths.append(path)
	return _pin_edition(paths)

func pin_ink(space_path: String, pen_path: String) -> bool:
	return _pin_edition([space_path,pen_path])

func _pin_edition(paths: Array) -> bool:
	var pair := []
	for path in paths:
		var ref := attach(path,"Стиль")
		if ref.is_empty():
			return false
		pair.append(ref.file)
	if pair.size() == 3 and not Ink.Style.matches(pair):
		error = "Изменён образец почерка"
		return false
	if pair[0].get_basename() == pair[1].get_basename():
		error = "Нужны два разных образца для пространства и пера"
		return false
	var next := data.duplicate(true)
	var bank: Array = next.get_or_add("ink_editions",[])
	if pair not in bank:
		bank.append(pair)
	next.ink_active = bank.find(pair)+1
	return save(next)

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

# Passports, style revisions and generation jobs are historical records.
# Editing an approved look means appending another revision, not rewriting the
# one a previous frame used. Only per-role checks may change before the final decision.
static func preserves_history(previous: Dictionary, next: Dictionary) -> bool:
	var old_ink: Array = previous.get("ink_editions",[])
	if next.get("ink_editions",[]).slice(0,old_ink.size()) != old_ink:
		return false
	var old_maps: Array = previous.get("pocherk",[])
	if next.get("pocherk",[]).slice(0,old_maps.size()) != old_maps:
		return false
	var old_kits: Array = previous.get("wardrobe",[])
	if next.get("wardrobe",[]).slice(0,old_kits.size()) != old_kits:
		return false
	for section in ["looks","styles","jobs"]:
		if next[section].size() < previous[section].size():
			return false
		for i in previous[section].size():
			if next[section][i] != previous[section][i]:
				return false
	if next.results.size() < previous.results.size():
		return false
	for i in previous.results.size():
		var old: Dictionary = previous.results[i]
		var item: Dictionary = next.results[i]
		if old == item:
			continue
		if old.state != "pending":
			return false
		var decided := old.duplicate(true)
		if item.state == "pending":
			for field in ["checks","wardrobe_checks","ink_check"]:
				if item.has(field):
					decided[field] = item[field]
			if item != decided:
				return false
			continue
		decided.state = item.state
		decided.notes = item.notes
		if item != decided:
			return false
	for i in range(previous.results.size(),next.results.size()):
		if next.results[i].has("ink_check") or next.results[i].has("wardrobe_checks") or next.results[i].state != "pending" or next.results[i].notes != "":
			return false
	return true

# Verify only new content. A lost historical file remains visible for repair
# and does not prevent an author from appending a replacement look revision.
func new_files_intact(next: Dictionary) -> bool:
	for i in range(_committed.get("pocherk",[]).size(),next.get("pocherk",[]).size()):
		var entry: Dictionary = next.pocherk[i]
		if Pocherk.retired(next,entry) or not Pocherk.intact(self,entry):
			error = "Источник карты отсутствует, отклонён или изменился"
			return false
	var files := {}
	var bank: Array = next.get("ink_editions",[])
	var active := int(next.get("ink_active",0))
	for i in bank.size():
		if i >= _committed.get("ink_editions",[]).size() or (active == i+1 and active != _committed.get("ink_active",0)):
			for file in bank[i]:
				files[file] = true
	for i in range(_committed.get("wardrobe",[]).size(),next.get("wardrobe",[]).size()):
		for part in next.wardrobe[i].items:
			if part.file:
				files[part.file] = true
	for i in range(_committed.looks.size(),next.looks.size()):
		if next.looks[i].has("face"):
			files[next.looks[i].face.crop.file] = true
		for ref in next.looks[i].refs:
			files[ref.file] = true
	for i in range(_committed.styles.size(),next.styles.size()):
		files[next.styles[i].file] = true
	for i in range(_committed.jobs.size(),next.jobs.size()):
		var job: Dictionary = next.jobs[i]
		var coverage := {}
		for item in job.files:
			files[item.file] = true
			coverage[str(int(item.slot))+"/"+item.view+"/"+item.file] = true
		for slot in job.cast.size():
			var role: Dictionary = job.cast[slot]
			if role.has("pocherk"):
				var entry := Pocherk.for_id(next,role.pocherk)
				if Pocherk.retired(next,entry) or not Pocherk.intact(self,entry):
					error = "Источник пропорций недоступен. Выберите другую карту."
					return false
			if role.has("multiview_reference") and not multiview_view_intact(role.multiview_reference):
				error = "Исходник размеченного ракурса отсутствует, изменён или имеет неверный размер"
				return false
			for ref in role.refs:
				if not coverage.has(str(slot+1)+"/"+ref.view+"/"+ref.file):
					error = "В задании пропущен эталон персонажа"
					return false
		if job.get("style",0) > 0:
			var style: Dictionary = next.styles[int(job.style)-1]
			if not coverage.has("0/Стиль/"+style.file):
				error = "В задании пропущен утверждённый стиль"
				return false
	for i in range(_committed.results.size(),next.results.size()):
		files[next.results[i].file] = true
	for file in files:
		if not intact(file):
			error = "Отсутствует или изменён новый файл паспорта "+file.left(12)
			return false
	# A matching hash proves that bytes were preserved, not that those bytes
	# actually depict the approved landmarks.  Validate only new revisions so
	# historical books remain readable and authors can append repaired looks.
	for i in range(_committed.looks.size(),next.looks.size()):
		var look: Dictionary = next.looks[i]
		if look.has("face") and not face_pixels_intact(look.face):
			error = "Закреплённый портрет не соответствует исходному эталону и меткам"
			return false
		if not multiview_images_intact(look.get("multiview",{})):
			error = "Размер рисунка многовидового эталона не совпадает с разметкой"
			return false
	# A correction must be reproducible from its exact parent, role and
	# landmarks.  An arbitrary hash-valid picture is not a derived frame.
	# Do this only for appended results; old projects and ordinary review
	# changes do not rerun past image processing.
	if not new_derivatives_intact(next):
		error = "Исправленный кадр не соответствует исходнику и меткам"
		return false
	return true

# Annotation coordinates apply to these exact bytes at their decoded size.
# Check the actual source, including historical records loaded from disk.
# Never rescale marks to conceal a mismatched image or trust a path alone.
func multiview_view_intact(view) -> bool:
	if not Multiview.valid_view(view) or not intact(view.ref.file):
		return false
	var image := Image.load_from_file(folder.path_join(view.ref.file))
	return image != null and not image.is_empty() and image.get_width() == view.size[0] and image.get_height() == view.size[1]

func multiview_images_intact(views: Dictionary) -> bool:
	if views.is_empty():
		return true
	if not views.get("views") is Array or views.views.is_empty():
		return false
	for view in views.views:
		if not multiview_view_intact(view):
			return false
	return true

func new_derivatives_intact(next: Dictionary) -> bool:
	var start: int = _committed.results.size()
	var pending := false
	for i in range(start,next.results.size()):
		if next.results[i].has("parent"):
			pending = true
			break
	if not pending:
		return true
	var jobs := {}
	var looks := {}
	var results := {}
	for job in next.jobs:
		jobs[job.id] = job
	for look in next.looks:
		looks[key(look)] = look
	for i in next.results.size():
		var item: Dictionary = next.results[i]
		if i >= start and item.has("parent"):
			var parent: Dictionary = results[item.parent]
			var role: Dictionary = jobs[item.job].cast[int(item.slot)-1]
			var look: Dictionary = looks[role.key]
			if parent.state != "pending":
				return false
			if item.has("accessory_patch"):
				if item.has("checks") or not intact(parent.file) or not intact(item.file):
					return false
				var source := Image.load_from_file(folder.path_join(parent.file))
				var stored := Image.load_from_file(folder.path_join(item.file))
				if not same_pixels(Accessory.render(source,item.accessory_patch,role),stored):
					return false
			elif item.has("mark_patch"):
				# New copies never inherit a review decision. The history
				# validator still permits an author to add checks afterwards.
				if not item.get("checks",{}).is_empty() or not mark_patch_pixels_intact(item,parent,look):
					return false
			elif not derived_pixels_intact(item,parent,look.face):
				return false
		results[item.id] = item
	return true

# Replay only appended author-approved patch geometry from untouched parent
# pixels. The annotated reference certifies the visible label, not a guessed
# target position. A hash-valid arbitrary image is not a correction.
func mark_patch_pixels_intact(item: Dictionary, parent: Dictionary, look: Dictionary) -> bool:
	var patch: Dictionary = item.mark_patch
	var record := mark_patch_view(patch,look)
	if record.is_empty() or not multiview_view_intact(record) or not intact(parent.file) or not intact(item.file):
		return false
	var frame := Image.load_from_file(folder.path_join(parent.file))
	if not frame or frame.is_empty() or frame.get_width() != patch.size[0] or frame.get_height() != patch.size[1]:
		return false
	var expected := MarkPatch.render(frame,patch)
	var stored := Image.load_from_file(folder.path_join(item.file))
	return same_pixels(expected,stored) and intact(record.ref.file) and intact(parent.file) and intact(item.file)

func derived_pixels_intact(item: Dictionary, parent: Dictionary, face: Dictionary) -> bool:
	for file in [parent.file,face.ref.file,face.crop.file]:
		if not intact(file):
			return false
	var original := Image.load_from_file(folder.path_join(face.ref.file))
	var frame := Image.load_from_file(folder.path_join(parent.file))
	if not Face.fits(original,face) or not frame or frame.is_empty():
		return false
	var expected: Image
	if item.has("skin_patch"):
		var patch: Dictionary = item.skin_patch
		if frame.get_width() != patch.size[0] or frame.get_height() != patch.size[1]:
			return false
		expected = SurfaceMap.transfer(original,face.skin.zones[patch.zone],frame,patch.quad,patch.amount)
	else:
		expected = Face.imprint(original,face,frame,item,item.get("keep_mouth",false))
	var stored := Image.load_from_file(folder.path_join(item.file))
	return same_pixels(expected,stored)

func face_pixels_intact(face: Dictionary) -> bool:
	var original := Image.load_from_file(folder.path_join(face.ref.file))
	var expected := Face.crop(original,face)
	var stored := Image.load_from_file(folder.path_join(face.crop.file))
	return same_pixels(expected,stored)

static func same_pixels(expected: Image, stored: Image) -> bool:
	if not expected or not stored or expected.is_empty() or stored.is_empty() or expected.get_size() != stored.get_size():
		return false
	# Decoders may represent equal PNG pixels with different channel formats.
	expected.convert(Image.FORMAT_RGBA8)
	stored.convert(Image.FORMAT_RGBA8)
	return expected.get_data() == stored.get_data()

func save(next: Dictionary) -> bool:
	if locked or recovered or not safe_layout() or stamp() != revision:
		error = "Паспорта изменены или восстановлены. Откройте заново либо сохраните проект как новый."
		return false
	if not valid(next):
		error = "Проверьте структуру паспортов"
		return false
	if not preserves_history(_committed,next):
		error = "Утверждённая история неизменна. Создайте новую версию облика или новое задание."
		return false
	if not new_files_intact(next):
		return false
	# A final approval must correspond to the actual frame that the review
	# step installed in the runtime art library, not just a state string.
	for i in _committed.results.size():
		var item: Dictionary = next.results[i]
		if _committed.results[i].state == "pending" and item.state == "accepted":
			var art := DirAccess.open(root.path_join("art"))
			var name: String = "frame-"+item.id+"."+item.file.get_extension()
			if DirAccess.open(root).is_link("art") or not art or art.is_link(name) or not art.file_exists(name) or not intact(item.file) or FileAccess.get_sha256(root.path_join("art").path_join(name)) != item.file.get_basename():
				error = "Не найден утверждённый кадр в библиотеке"
				return false
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not safe_layout() or not Storage.write(index,next):
		error = "Не удалось записать паспорта"
		return false
	data = next.duplicate(true)
	_committed = data.duplicate(true)
	revision = stamp()
	error = ""
	return true

func intact(file: String) -> bool:
	if not safe_layout():
		return false
	var dir := DirAccess.open(folder)
	return valid_file(file) and dir != null and not dir.is_link(file) and dir.file_exists(file) and FileAccess.get_sha256(folder.path_join(file)) == file.get_basename()

func attach(path: String, view: String) -> Dictionary:
	error = "Нужен читаемый PNG, WebP или JPEG"
	var ext := path.get_extension().to_lower()
	if locked or recovered or ext not in FORMATS or view not in VIEWS or not FileAccess.file_exists(path):
		return {}
	if not safe_layout() or stamp() != revision:
		error = "Паспорта изменены. Откройте проект заново."
		return {}
	var image := Image.load_from_file(path)
	if not image or image.is_empty():
		return {}
	var file := FileAccess.get_sha256(path)+"."+ext
	error = "Не удалось сохранить эталон. Проверьте копию и исходный файл."
	if not valid_file(file) or DirAccess.make_dir_recursive_absolute(folder) != OK or not safe_layout():
		return {}
	var target := folder.path_join(file)
	var dir := DirAccess.open(folder)
	if not dir or dir.is_link(file):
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
	for item in _committed.looks:
		if key(item) == code:
			return item.duplicate(true)
	return {}

# Review the exact approved annotation from the committed revision used by
# this result's job. A supplemental reference need not have been exported in
# that job, but a different role, angle or revision may never substitute it.
# This lookup is intentionally cheap and does not inspect or decode files.
func _landmark_review_record(result_id: String, slot: int, selected_ref: Dictionary) -> Dictionary:
	if not hex(result_id,32) or slot < 1 or selected_ref.size() != 2 or not valid_file(selected_ref.get("file")) or selected_ref.get("view") not in VIEWS:
		return {}
	for item in _committed.results:
		if item.id != result_id:
			continue
		for job in _committed.jobs:
			if job.id != item.job:
				continue
			if slot > job.cast.size():
				return {}
			var role: Dictionary = job.cast[slot-1]
			var look := find(role.key)
			if look.is_empty() or selected_ref not in look.refs or look.get("multiview",{}).is_empty():
				return {}
			for record in look.multiview.views:
				if record.ref == selected_ref and Multiview.valid_view(record):
					# Never expose mutable dictionaries from the committed history.
					return {"item":item.duplicate(true),"role":role.duplicate(true),"record":record.duplicate(true)}
			return {}
		return {}
	return {}

func landmark_review_available(result_id: String, slot: int, selected_ref: Dictionary) -> bool:
	return not _landmark_review_record(result_id,slot,selected_ref).is_empty()

# Geometry diagnostics are not face confirmation and cannot amend the book,
# review decision, source annotations, or candidate. Decoding is delayed until
# the diagnostic is requested; the button can use the structural check above.
func landmark_review_input(result_id: String, slot: int, selected_ref: Dictionary) -> Dictionary:
	error = "Выберите результат и размеченный ракурс точной версии облика этого героя"
	var input := _landmark_review_record(result_id,slot,selected_ref)
	if input.is_empty():
		return {}
	error = "Размеченный эталон отсутствует, изменён или имеет неверный размер"
	var record: Dictionary = input.record
	if not multiview_view_intact(record):
		return {}
	var reference := Image.load_from_file(folder.path_join(record.ref.file))
	if not reference or reference.is_empty() or reference.get_width() != record.size[0] or reference.get_height() != record.size[1] or not intact(record.ref.file):
		return {}
	error = "Кандидат отсутствует, изменён или не читается. Верните точный рисунок."
	var file: String = input.item.file
	if not intact(file):
		return {}
	var frame := Image.load_from_file(folder.path_join(file))
	if not frame or frame.is_empty() or not intact(file):
		return {}
	input.reference = reference
	input.frame = frame
	error = ""
	return input

func save_image(image: Image) -> Dictionary:
	var path := "user://portrait-"+uid()+".png"
	if image == null or image.save_png(path) != OK:
		error = "Не удалось записать изображение"
		return {}
	var ref := attach(path,"Лицо")
	DirAccess.remove_absolute(path)
	return ref

# null means preserve the latest approved annotations on a same-look edit.
# An explicitly empty dictionary means the author intentionally cleared them.
func approve(fields: Dictionary, refs: Array, person := "", look_id := "", face := {}, multiview = null) -> Dictionary:
	error = "Укажите имя, облик, неизменные черты и добавьте хотя бы один рисунок"
	if locked or recovered or refs.is_empty():
		return {}
	var look := {}
	for field in FIELDS:
		var value = fields.get(field,"")
		if not value is String:
			return {}
		look[field] = value.strip_edges()
	if not look.name or not look.look or not look.keep:
		return {}
	for ref in refs:
		if not ref is Dictionary or ref.get("view") not in VIEWS or not valid_file(ref.get("file")):
			return {}
		if not intact(ref.file):
			error = "Отсутствует или изменён эталон " + ref.view
			return {}
	look.character_id = person if person else uid()
	look.look_id = look_id if look_id else uid()
	look.look_revision = 1
	var inherited := {}
	for previous in data.looks:
		if previous.look_id == look.look_id:
			if previous.has("face") and face.is_empty():
				error = "Для новой версии этого облика закрепите лицо"
				return {}
			look.look_revision += 1
			inherited = previous.get("multiview",{})
	var annotated = inherited if multiview == null else multiview
	if not Multiview.valid(annotated,refs):
		error = "Проверьте многовидовой эталон и ссылки на выбранные рисунки"
		return {}
	if not annotated.is_empty():
		look.multiview = annotated.duplicate(true)
	if not face.is_empty():
		error = "Отметьте оба глаза и подбородок на выбранном эталоне"
		if not Face.valid_marks(face) or face.get("ref") not in refs:
			return {}
		var portrait := Image.load_from_file(folder.path_join(face.ref.file))
		var cropped := Face.crop(portrait,face)
		if cropped == null:
			return {}
		var head := save_image(cropped)
		if head.is_empty():
			return {}
		look.face = Face.record(portrait,face.marks)
		look.face.ref = face.ref.duplicate()
		look.face.crop = head
		if face.has("skin"):
			if not SurfaceMap.valid_map(face.skin,look.face):
				error = "Проверьте карту кожи и границы участков"
				return {}
			look.face.skin = face.skin.duplicate(true)
	look.refs = refs.duplicate(true)
	var next := data.duplicate(true)
	next.looks.append(look)
	return look.duplicate(true) if save(next) else {}

# Only known images and the currently validated index cross the author boundary.
func transfer(target: String) -> String:
	if locked:
		return error
	if not safe_layout() or stamp() != revision or data != _committed:
		return "Паспорта изменены. Откройте проект заново."
	if data.looks.is_empty() and data.styles.is_empty() and data.get("stages",{}).is_empty() and data.get("ink_editions",[]).is_empty():
		return ""
	var dest := target.path_join("identity")
	var files := {}
	for look in data.looks:
		if look.has("face"):
			files[look.face.crop.file] = true
		for ref in look.refs:
			files[ref.file] = true
	for kit in data.get("wardrobe",[]):
		for part in kit.items:
			if part.file:
				files[part.file] = true
	for pair in data.get("ink_editions",[]):
		for file in pair:
			files[file] = true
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
