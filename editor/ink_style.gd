extends RefCounted

# A frozen edition. Additional editions must preserve this prompt and file order.
const ROOT := "res://art/ink_v1/"
const ID := "ink-characters-v1"
const DIGEST := "c695378cd9d54400782333345368057c8eded04ee9d7013b32870d77645bff51"
# Only an author's explicit "fix" can add any of these to a retry.
const REPAIRS := [
	"верни бумагу, тушь и две ровные серые заливки без градиентов",
	"сохрани неровный тонкий контур и сужение конца линии",
	"верни силуэт из паспорта, убери частые ленты бликов внутри тёмных волос",
	"сверь с листом трамвая, оставь щёку ровной, нос и губы обозначь кратко, сохрани форму глаз из паспорта",
	"оставь группы коротких штрихов у швов и точек натяжения",
	"сохрани камеру из задания, ослабь дальний контур и оставь просветы"
]
const PLANS := ["medium","wide","close","detail"]
const LIGHTS := ["scene","city","dark"]

static func read_style() -> Dictionary:
	var path := ROOT+"style.json"
	if FileAccess.get_sha256(path) != DIGEST:
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static var definition := read_style()

static func files() -> Array:
	var result := []
	for ref in definition.get("references",[]):
		result.append(ref.sha256+".png")
	return result

static func matches(bank: Array) -> bool:
	return bank.size() == 3 and bank == files()

static func direction(version: int, names: Array, plan: int, light: int, relief: bool) -> String:
	var lines := PackedStringArray([definition.title+" · v%d · "%version+ID])
	for i in names.size():
		lines.append(names[i]+" — "+definition.references[i].use)
	lines.append_array(PackedStringArray(definition.rules))
	lines.append(definition.plans[PLANS[plan]])
	lines.append(definition.light[LIGHTS[light]])
	if relief:
		lines.append(definition.relief)
	lines.append_array(PackedStringArray(definition.review))
	return "\n".join(lines)
