extends SceneTree

# Usage: godot --headless -s tools/pocherk.gd -- map.json source.png target.png x1 y1 x2 y2
const P = preload("res://editor/pocherk.gd")

func _initialize():
	var args := OS.get_cmdline_user_args()
	var report := run(args)
	print(JSON.stringify(report))
	quit(1 if report.has("error") else 0)

static func run(args: PackedStringArray) -> Dictionary:
	if args.size()!=7:
		return {"error":"Expected map.json source.png target.png x1 y1 x2 y2"}
	for i in range(3,7):
		if not args[i].is_valid_float():
			return {"error":"Invalid anchor coordinates"}
	var anchors := [[float(args[3]),float(args[4])],[float(args[5]),float(args[6])]]
	for i in 3:
		if not FileAccess.file_exists(args[i]):
			return {"error":"Missing input file"}
	var json:=JSON.new()
	if json.parse(FileAccess.get_file_as_string(args[0]))!=OK or not json.data is Dictionary:
		return {"error":"Invalid map file"}
	var record: Dictionary=json.data
	var digest:=FileAccess.get_sha256(args[1])
	if not digest or record.get("sha256")!=digest:
		return {"error":"Map and source do not match"}
	var source:=Image.load_from_file(args[1])
	var target:=Image.load_from_file(args[2])
	if not source or not target or not P.valid(record.get("map"),source.get_size()) or not P.segment(anchors,target.get_size(),12.0):
		return {"error":"Check map, images and target anchors"}
	var map: Dictionary=record.map
	var report: Dictionary={"version":P.VERSION,"source":digest,"target":FileAccess.get_sha256(args[2]),"anchors":anchors,"results":[]}
	for line in map.guides:
		var match_info:=P.search(source,target,map.base,anchors,line)
		match_info.name=line.name
		match_info.kind=line.kind
		report.results.append(match_info)
	return report
