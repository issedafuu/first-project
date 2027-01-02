extends RefCounted

# Metres, Y up. Camera orbits an aim point. Body angles are local to the parent joint.
const POSES = ["Стоит","Идёт","Сидит","Указывает","Скрестил руки на груди","У окна"]
const COLORS = ["Охра","Бирюзовый","Сиреневый","Кирпичный","Синий","Оливковый"]
const SETS = ["Павильон","Окно","Рабочий стол","Два стула"]
const MAX_ACTORS = 6
const HAND_RADII := Vector3(.041,.088,.036)
# One finite slab shared by the prop, support solver and contact tests.
const DESK := AABB(Vector3(-.77,.7025,.38),Vector3(1.54,.055,.68))

static func placement(a: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,deg_to_rad(a.turn)).scaled(Vector3.ONE*(a.height/1.78)),Vector3(a.x,0,a.z))

# [caption, minimum, maximum, step, default]
const VIEW = {
	"orbit":["Обход, °",-180,180,1,16],
	"elevation":["Наклон камеры, °",-90,90,1,7],
	"roll":["Крен, °",-180,180,1,0],
	"distance":["Дистанция, м",0.35,12,0.05,3.8],
	"fov":["Угол обзора, °",6,80,1,34],
	"aim_x":["Цель X",-4,4,0.01,0],
	"aim_y":["Цель Y",0,3,0.01,0.95],
	"aim_z":["Цель Z",-4,4,0.01,0],
	"azimuth":["Сторона света, °",-180,180,1,-45],
	"altitude":["Высота света, °",5,90,1,48],
	"power":["Яркость",0,1.6,0.05,1]
}
# Optional on v1 stages. The original source stays in view so existing
# camera bookmarks and single-source workspaces can open the same shots.
const LIGHT := {
	"ambient":["Свет среды",0,1,.05,1],
	"radius":["Радиус I, °",0,12,.25,0],
	"bounce":["Отражение пола",0,1,.05,0],
	"azimuth2":["Сторона II, °",-180,180,1,55],
	"altitude2":["Высота II, °",1,90,1,25],
	"power2":["Яркость II",0,1.6,.05,0],
	"radius2":["Радиус II, °",0,12,.25,0]
}
const SCENARIOS := ["Облачное окно","Ночной экран","Фары"]

static func set_light(state: Dictionary, i: int, phase := .5):
	var rig := defaults(LIGHT)
	var v: Dictionary = state.view
	match i:
		0:
			v.merge({"azimuth":162,"altitude":24,"power":1.15},true)
			rig.merge({"radius":9,"bounce":.65},true)
		1:
			v.merge({"azimuth":-8,"altitude":5,"power":.85},true)
			rig.merge({"ambient":.25,"radius":6,"bounce":.05,"azimuth2":124,"altitude2":42,"power2":.2,"radius2":2},true)
		2:
			var u := clampf(phase,0,1)
			v.merge({"azimuth":-135,"altitude":42,"power":.15},true)
			rig.merge({"ambient":.3,"radius":3,"bounce":.2,"azimuth2":roundi(lerpf(-78,78,u)),
				"altitude2":6,"power2":snappedf(.25+1.35*sin(PI*u),.05),"radius2":1},true)
		_: return
	state.light = rig

static func light_snapshot(state: Dictionary) -> Dictionary:
	var rig: Dictionary = state.get("light",defaults(LIGHT)).duplicate()
	for k in ["azimuth","altitude","power"]:
		rig[k] = state.view[k]
	return rig

static func valid_light(rig) -> bool:
	if not fields(rig,LIGHT) or rig.size()!=LIGHT.size()+3:
		return false
	for k in ["azimuth","altitude","power"]:
		if not number(rig.get(k),VIEW[k][1],VIEW[k][2]):
			return false
	return true

static func light_direction(rig: Dictionary) -> String:
	var lines := PackedStringArray(["Свет 3D-площадки · азимут от +Z к +X, высота над полом."])
	for k in ["","2"]:
		var title := "I" if k=="" else "II"
		if rig["power"+k] > 0:
			lines.append("%s · %+.1f° / %.1f° · мощность %.2f · угловой радиус %.2f°." % [
				title,rig["azimuth"+k],rig["altitude"+k],rig["power"+k],rig["radius"+k]])
		else:
			lines.append(title+" выключен.")
	lines.append("Свет среды %.0f%%. Отражение от пола %.0f%%. Перенеси тени каждого включённого источника по схеме." % [100*rig.ambient,100*rig.bounce])
	return " ".join(lines)

const BODY = {
	"x":["Влево / вправо",-3,3,0.01,0],
	"z":["Ближе / дальше",-3,3,0.01,0],
	"turn":["Поворот, °",-180,180,1,0],
	"height":["Рост, м",1.3,2.1,0.01,1.78],
	"bend":["Наклон корпуса, °",-22,55,1,0],
	"head":["Поворот головы, °",-85,85,1,0],
	"nod":["Наклон головы, °",-40,50,1,0],
	"ls":["Левое плечо, °",-55,165,1,5],
	"le":["Левый локоть, °",0,145,1,12],
	"la":["Левая рука вбок, °",-40,120,1,6],
	"rs":["Правое плечо, °",-55,165,1,5],
	"re":["Правый локоть, °",0,145,1,12],
	"ra":["Правая рука вбок, °",-40,120,1,6],
	"stride":["Шаг, °",-38,38,1,0]
}

# Ratios relative to the neutral mannequin. Optional per actor in v1 saves.
# They are geometric blocking guides, never an approved visual identity.
const FACE = {
	"face_width":["Ширина лица",0.85,1.15,0.01,1.0],
	"face_length":["Длина лица",0.85,1.15,0.01,1.0],
	"jaw_width":["Ширина челюсти",0.75,1.15,0.01,1.0],
	"eye_spacing":["Расстояние между глазами",0.8,1.2,0.01,1.0],
	"nose_projection":["Выступ носа",0.8,1.25,0.01,1.0]
}

const FABRICS := ["Без ткани","Поплин","Трикотаж","Плотное сукно"]
const GARMENTS := ["Верх с рукавами","Отложной воротник","Спущенный капюшон","Полы пальто","Юбка"]
const CUT := {
	"ease":["Свобода, см",0,6,.25,2.5],
	"length":["Напуск у манжеты, см",0,9,.5,4],
	"wind":["Ветер вдоль плеч",-1,1,.05,0]
}
static func fabric_settings(material: int) -> Dictionary:
	var f := defaults(CUT)
	f.material = material
	return f

static func valid_fabric(f) -> bool:
	if not fields(f,CUT) or not option(f.get("material"),FABRICS.size()) or f.material == 0:
		return false
	if f.has("garment"):
		return f.size()==CUT.size()+2 and option(f.garment,GARMENTS.size()) and f.garment>0
	return f.size()==CUT.size()+1

static func face_value(a: Dictionary, key: String) -> float:
	return float(a.get("face",{}).get(key,FACE[key][4]))

static func skull_radii(a: Dictionary) -> Vector3:
	return Vector3(0.101*face_value(a,"face_width"),0.128*face_value(a,"face_length"),0.111)

# Shared by renderer and camera, so visible marks stay on the skull surface.
static func eye_offset(a: Dictionary, side: int) -> Vector3:
	var x := 0.041*face_value(a,"eye_spacing")
	var y := 0.005*face_value(a,"face_length")
	var r := skull_radii(a)
	var surface := r.z*sqrt(maxf(0,1.0-pow(x/r.x,2)-pow(y/r.y,2)))
	# Preserve the original neutral reference's depth (0.104 m).
	var neutral := 0.111*sqrt(1.0-pow(0.041/0.101,2)-pow(0.005/0.128,2))
	return Vector3(x*side,y,surface+0.104-neutral)

static func defaults(schema: Dictionary) -> Dictionary:
	var values := {}
	for key in schema:
		values[key] = schema[key][4]
	return values

static func actor(index: int) -> Dictionary:
	var a := defaults(BODY)
	a.merge({"color":index%COLORS.size(),"pose":0,"key":""})
	a.x = [0,0.78,-0.78,1.5,-1.5,2.25][index%MAX_ACTORS]
	return a

static func fresh() -> Dictionary:
	return {"version":1,"view":defaults(VIEW),"set_id":0,"actors":[actor(0)]}

static func pose(a: Dictionary, id: int):
	for key in BODY:
		if key not in ["x","z","turn","height"]:
			a[key] = BODY[key][4]
	a.pose = id
	match id:
		1: a.merge({"stride":24,"ls":-23,"rs":18,"le":25,"re":23,"bend":5},true)
		2: a.merge({"ls":20,"rs":20,"le":65,"re":65,"bend":8,"nod":8},true)
		3: a.merge({"rs":83,"re":8,"ra":13,"head":-18},true)
		4: a.merge({"ls":75,"rs":39,"le":110,"re":88,"la":5,"ra":4},true)
		5: a.merge({"bend":11,"head":-32,"ls":18,"le":110,"rs":-10,"re":27,"nod":-4},true)

static func preset(id: int) -> Dictionary:
	var state := fresh()
	state.set_id = id
	var a: Dictionary = state.actors[0]
	match id:
		1:
			pose(a,5)
			a.turn = 135
			a.x = -0.25
			a.z = -0.5
			state.view.merge({"orbit":-49,"elevation":3,"distance":2.5,"aim_y":1.33,"aim_z":-0.65,"azimuth":145},true)
		2:
			pose(a,2)
			state.view.merge({"orbit":-34,"aim_y":0.86,"distance":3.2,"elevation":12},true)
		3:
			var b := actor(1)
			state.actors.append(b)
			pose(a,2)
			pose(b,2)
			a.x = -0.82
			a.turn = 71
			b.x = 0.82
			b.turn = -71
			state.view.merge({"orbit":0,"distance":3.5,"aim_y":0.78},true)
	return state

static func number(value, lower: float, upper: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= lower and value <= upper

static func option(value, total: int) -> bool:
	return number(value,0,total-1) and value == floor(value)

static func fields(values, schema: Dictionary) -> bool:
	if not values is Dictionary:
		return false
	for key in schema:
		if not number(values.get(key),schema[key][1],schema[key][2]):
			return false
	return true

static func valid(state, links: Dictionary) -> bool:
	if not state is Dictionary or state.get("version") != 1 or not fields(state.get("view"),VIEW):
		return false
	if state.has("light") and (not fields(state.light,LIGHT) or state.light.size()!=LIGHT.size()):
		return false
	if not state.get("relief",false) is bool:
		return false
	if not option(state.get("set_id"),SETS.size()) or not state.get("actors") is Array or state.actors.size() not in range(1,MAX_ACTORS+1):
		return false
	var colors := {}
	for a in state.actors:
		if not fields(a,BODY) or not option(a.get("pose"),POSES.size()) or not option(a.get("color"),COLORS.size()):
			return false
		if a.has("face") and (not fields(a.face,FACE) or a.face.size() != FACE.size()):
			return false
		if a.has("fabric") and not valid_fabric(a.fabric):
			return false
		if colors.has(int(a.color)):
			return false
		colors[int(a.color)] = true
		if not a.get("key") is String or (a.key and not links.has(a.key)):
			return false
	return true

static func head_center(a: Dictionary) -> Vector3:
	var pelvis := hip(a)
	var trunk := Basis(Vector3.RIGHT,deg_to_rad(a.bend))
	return pelvis+trunk*Vector3(0,0.714,0)

static func hip(a: Dictionary) -> Vector3:
	var y := 0.10+0.84*cos(deg_to_rad(a.stride))
	if a.pose == 2:
		y = 0.54
	return Vector3(0,y,0)

static func head_axes(a: Dictionary) -> Basis:
	return Basis(Vector3.RIGHT,deg_to_rad(a.bend))*Basis(Vector3.UP,deg_to_rad(a.head))*Basis(Vector3.RIGHT,deg_to_rad(a.nod))

# Lock both projected eye centres even across different heights and head rotations.
static func focus(state: Dictionary, index: int, eyes := false, angle := 0.0):
	var a: Dictionary = state.actors[index]
	var turn := Basis(Vector3.UP,deg_to_rad(a.turn))
	var head := turn*head_axes(a)
	var scale: float = a.height/1.78
	var center: Vector3 = Vector3(a.x,0,a.z)+turn*head_center(a)*scale
	if eyes:
		center += head*eye_offset(a,0)*scale
	# Other close-up angles are relative to the same face, not the room.
	var camera_axes := head if eyes else head*Basis(Vector3.UP,deg_to_rad(angle))
	var angles := camera_axes.get_euler(EULER_ORDER_YXZ)
	# Keep the lens on the actor's side of the office monitor.
	var span := 0.87*tan(deg_to_rad(3.5 if eyes else 13.0))
	if eyes:
		span *= face_value(a,"eye_spacing")
	state.view.merge({"aim_x":center.x,"aim_y":center.y,"aim_z":center.z,"distance":0.49*scale,
		"fov":rad_to_deg(2*atan(span/0.49)),"elevation":-rad_to_deg(angles.x),"orbit":rad_to_deg(angles.y),
		"roll":rad_to_deg(angles.z)},true)
