extends RefCounted

# A kit belongs to one look (e.g. adult), across its portrait revisions.
# Every job includes the immutable kit and a separate, ordered shot state.
const LIMIT = 12
const TYPES = ["Одежда","Обувь","Аксессуар","Очки","Головной убор","Предмет"]
const SIDES = ["Без стороны","Слева у героя","Справа у героя","С обеих сторон"]
const STATES = ["Виден","Частично виден","Скрыт","Снят"]
const FIX = "\nСохрани лица и расположение героев. Исправь отмеченные детали костюма.\n"
const TAG = "wardrobe_detail"

static func text_ok(value, maximum: int, optional := false) -> bool:
	return value is String and value.length() <= maximum and value == value.strip_edges() and not value.contains("\n") and not value.contains("\r") and (optional or not value.is_empty())

static func valid_parts(title, items) -> bool:
	if not text_ok(title,64) or not items is Array or items.is_empty() or items.size() > LIMIT:
		return false
	var seen := {}
	for part in items:
		if not part is Dictionary or part.size() != 5 or not text_ok(part.get("name"),48) or not text_ok(part.get("detail"),200):
			return false
		if part.get("type") not in TYPES or part.get("side") not in SIDES or not part.get("file") is String:
			return false
		var key: String = part.name.to_lower()+"|"+part.side
		if seen.has(key):
			return false
		seen[key] = true
	return true

static func fresh_wear(kit: Dictionary) -> Array:
	var result := []
	for part in kit.items:
		result.append({"state":STATES[0],"note":""})
	return result

# Do not silently skip a more recent appearance without a kit, or guess
# between two versions of the same look in the same shot.
static func last_outfit(jobs: Array, look_id: String) -> Dictionary:
	for i in range(jobs.size()-1,-1,-1):
		var job: Dictionary = jobs[i]
		var matches: Array = job.cast.filter(func(role): return role.look_id == look_id)
		if matches.is_empty():
			continue
		if matches.size() != 1 or not matches[0].has("kit"):
			return {}
		return {"id":matches[0].kit.id,"wear":matches[0].wear.duplicate(true),"scene":job.scene,"job":job.id}
	return {}

static func valid_role(role: Dictionary, look: Dictionary, kits: Dictionary) -> bool:
	if not role.has("kit"):
		return not role.has("wear")
	var kit = role.kit
	if not kit is Dictionary or not kit.get("id") is String or kits.get(kit.id) != kit or kit.get("look_id") != look.look_id:
		return false
	if not role.get("wear") is Array or role.wear.size() != kit.items.size():
		return false
	for state in role.wear:
		if not state is Dictionary or state.size() != 2 or state.get("state") not in STATES or not text_ok(state.get("note"),140,true):
			return false
		if state.state == "Частично виден" and not state.note:
			return false
	return true

static func visible_file(role: Dictionary, i: int) -> String:
	return role.kit.items[i].file if role.wear[i].state in ["Виден","Частично виден"] else ""

static func directions(role: Dictionary, i: int) -> String:
	var part: Dictionary = role.kit.items[i]
	var state: Dictionary = role.wear[i]
	var text := "%s «%s»" % [part.type,part.name]
	if part.side != SIDES[0]:
		text += " · "+part.side
	match state.state:
		"Скрыт": text += " · на герое, полностью скрыт. Не показывай."
		"Снят": text += " · отсутствует в кадре. Не рисуй на герое или рядом."
		_: text += " · "+state.state+" · "+part.detail
	if state.note:
		text += " · "+state.note
	return text

static func instruction(slot: int, role: Dictionary, i: int, filename: String) -> String:
	var text := "№%d.%d · " % [slot,i+1]+directions(role,i)
	if filename:
		text += " · образец предмета "+filename
	return text

# Check the actual mapping in both directions. The clothing illustrations
# never enter the face-reference ranking, even when the owner has no crop.
static func valid_files(job: Dictionary) -> bool:
	if job.has("wardrobe_correction"):
		var fix = job.wardrobe_correction
		if not fix is String or not fix.begins_with(FIX) or not job.prompt.ends_with(fix):
			return false
	var files := {}
	var prompt_lines := PackedStringArray()
	var samples := {}
	for role in job.cast:
		if role.has("kit"):
			for part in role.kit.items:
				if part.file:
					samples[part.file] = true
	for ref in job.files:
		if ref.get("reference_role") != TAG:
			if ref.has("piece") or samples.has(ref.file):
				return false
			continue
		var piece = ref.get("piece")
		if ref.slot < 1 or ref.view != "Деталь" or not (piece is int or piece is float) or piece < 1 or piece > LIMIT or piece != floor(piece):
			return false
		var role: Dictionary = job.cast[int(ref.slot)-1]
		if not role.has("kit") or piece > role.kit.items.size() or visible_file(role,int(piece)-1) != ref.file:
			return false
		var key := Vector2i(ref.slot,piece)
		if files.has(key):
			return false
		files[key] = ref.name
	for n in job.cast.size():
		var role: Dictionary = job.cast[n]
		if not role.has("kit"):
			continue
		if role.get("slot") != n+1:
			return false
		if prompt_lines.is_empty():
			prompt_lines = job.prompt.split("\n")
		for i in role.kit.items.size():
			var filename: String = files.get(Vector2i(n+1,i+1),"")
			if filename.is_empty() != visible_file(role,i).is_empty() or instruction(n+1,role,i,filename) not in prompt_lines:
				return false
	return true

static func checks_valid(item: Dictionary, job: Dictionary) -> bool:
	var proofs = item.get("wardrobe_checks",{})
	if not proofs is Dictionary:
		return false
	var count := 0
	for n in job.cast.size():
		var role: Dictionary = job.cast[n]
		if not role.has("kit"):
			continue
		var key := str(n+1)
		if not proofs.has(key):
			if item.state == "accepted":
				return false
			continue
		count += 1
		var proof = proofs[key]
		if not proof is Dictionary or proof.get("frame") != item.file or proof.get("kit") != role.kit.id:
			return false
		if not proof.get("decisions") is Array or proof.decisions.size() != role.kit.items.size():
			return false
		for answer in proof.decisions:
			if answer not in ["pending","ok","issue"] or (item.state == "accepted" and answer != "ok"):
				return false
	return count == proofs.size()

static func ready(item: Dictionary, slot: int, role: Dictionary) -> bool:
	if not role.has("kit"):
		return true
	var answers: Array = item.get("wardrobe_checks",{}).get(str(slot),{}).get("decisions",[])
	return answers.size() == role.kit.items.size() and answers.count("ok") == answers.size()

static func corrections(item: Dictionary, job: Dictionary) -> String:
	var lines := PackedStringArray()
	for n in job.cast.size():
		var answers: Array = item.get("wardrobe_checks",{}).get(str(n+1),{}).get("decisions",[])
		for i in answers.size():
			if answers[i] == "issue":
				lines.append("Исправить у героя №%d · " % (n+1)+directions(job.cast[n],i))
	if lines.is_empty():
		return ""
	return FIX+"\n".join(lines)
