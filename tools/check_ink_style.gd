extends SceneTree

# Input rectangles are in source pixels (x,y,width,height), "-" skips one.
const Proof = preload("res://editor/ink_proof.gd")

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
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
	print("Сверьте с тремя листами вручную.")
	quit(0 if stats.size() == boxes.size() else 2)
