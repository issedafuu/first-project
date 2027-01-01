extends SceneTree

# Input rectangles are in source pixels (x,y,width,height), "-" skips one.
const Proof = preload("res://editor/ink_proof.gd")

# Reference patches are interiors in the accepted Velm pub frame. A new picture
# supplies its own rectangles. Never sample dark hair on the blond character.
const PUB = "res://assets/story_projects/velm/demo/art/till.png"
const PUB_HASH = "c97c3bc66b84b877ec8b52a505fd821fb46eda5823e6bea7d332973ac803f55d"
const REGIONS = {
	"martin": {"hair":Rect2i(412,83,133,98),"cheek":Rect2i(553,275,37,44),"features":Rect2i(583,284,54,50)},
	"felix": {"cheek":Rect2i(1148,239,60,55),"features":Rect2i(1108,255,48,59)}
}

func compare_with_pub(role: String, stats: Dictionary) -> bool:
	if role not in REGIONS or (role=="felix" and stats.has("hair")):
		printerr("Выберите martin или felix. Для Феликса пропустите волосы знаком минус.")
		return false
	if FileAccess.get_sha256(PUB)!=PUB_HASH:
		printerr("Восстановите утверждённый till.png.")
		return false
	var image := Image.load_from_file(PUB)
	image.convert(Image.FORMAT_RGBA8)
	var data := image.get_data()
	print("Вельм · 1 · ",role," · ориентир для сходного плана и света")
	for key in stats:
		var anchor := Proof.patch_stats(data,image.get_width(),REGIONS[role][key])
		var metric: String = {"hair":"black","cheek":"spread","features":"shade"}[key]
		var diff := float(stats[key][metric])-float(anchor[metric])
		var units := " из 255" if key=="cheek" else " п. п."
		print(Proof.PATCH_LABELS[Proof.PATCHES.find(key)]," · ",Proof.patch_feedback(key,anchor)," · разница %+.1f%s" % [diff,units])
	return true

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 and (args.size() != 6 or args[4] != "--velm"):
		printerr("PNG/JPEG/WebP и три рамки x,y,w,h — тёмные волосы, щека, нос с губами. Пропуск — дефис.")
		quit(2)
		return
	var image := Image.load_from_file(args[0])
	if not image or image.is_empty():
		quit(2)
		return
	var boxes := {}
	var size := image.get_size()
	for i in 3:
		if args[i+1] == "-":
			continue
		var parts := args[i+1].split(",")
		if parts.size() != 4 or Array(parts).any(func(s): return not s.is_valid_int()):
			quit(2)
			return
		var x := float(parts[0])/size.x
		var y := float(parts[1])/size.y
		var right := (float(parts[0])+float(parts[2]))/size.x
		var bottom := (float(parts[1])+float(parts[3]))/size.y
		boxes[Proof.PATCHES[i]] = [x,y,right,bottom]
	if not boxes or not Proof.valid_regions(boxes,Proof.PATCHES):
		printerr("Проверьте границы и размер рамок.")
		quit(2)
		return
	image.convert(Image.FORMAT_RGBA8)
	var stats := Proof.patches(image,boxes)
	for key in boxes:
		print(Proof.PATCH_LABELS[Proof.PATCHES.find(key)]," — ",Proof.patch_feedback(key,stats.get(key,{})))
	for note in Proof.patch_warnings(stats):
		print(note)
	if args.size()==6:
		if not compare_with_pub(args[5],stats):
			quit(2)
			return
		print("Ручная проверка · возраст, взгляд, жест, сходство с персонажем.")
	else:
		print("Сверьте с тремя листами вручную.")
	quit(0 if stats.size() == boxes.size() else 2)
