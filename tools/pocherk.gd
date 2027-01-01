extends SceneTree

# Map, original, candidate, then either a saved session or four coordinates
# per landmark pair in map order. Legacy single-pair calls remain valid.
const P = preload("res://editor/pocherk.gd")
const Session = preload("res://editor/pocherk_session.gd")
const Store = preload("res://storage.gd")

func _initialize():
	var args := OS.get_cmdline_user_args()
	var report := run(args)
	print(JSON.stringify(report))
	quit(1 if report.has("error") else 0)

static func run(args: PackedStringArray) -> Dictionary:
	if args.size()<4:
		return {"error":"Expected map.json source.png target.png (check.json | x1 y1 x2 y2 ...)"}
	for i in 3:
		if not FileAccess.file_exists(args[i]):
			return {"error":"Missing input file"}
	var record = Store.read(args[0])
	if not record is Dictionary:
		return {"error":"Invalid map file"}
	var digest:=FileAccess.get_sha256(args[1])
	var candidate:=FileAccess.get_sha256(args[2])
	if not digest or record.get("sha256")!=digest:
		return {"error":"Map and source do not match"}
	var source:=Image.load_from_file(args[1])
	var target:=Image.load_from_file(args[2])
	if not source or not target or not P.valid(record.get("map"),source.get_size()):
		return {"error":"Check map and images"}
	if digest!=FileAccess.get_sha256(args[1]) or candidate!=FileAccess.get_sha256(args[2]):
		return {"error":"Input changed during read"}
	var map: Dictionary=record.map
	var groups:=P.frames(map)
	var pairs:={}
	var records:={}
	var owner_regions:={}
	if args.size()==4:
		var session:=Session.unpack(Store.read(args[3]),map,digest,candidate,target.get_size())
		if not session:
			return {"error":"Invalid session for this pair and map"}
		pairs=session.pairs
		records=session.records
		owner_regions=session.get("regions",{})
	else:
		if args.size()!=3+4*groups.size():
			return {"error":"Expected four coordinates per reference pair"}
		for i in range(3,args.size()):
			if not args[i].is_valid_float():
				return {"error":"Invalid anchor coordinates"}
		for n in groups.size():
			var j:=3+4*n
			var points:=[[float(args[j]),float(args[j+1])],[float(args[j+2]),float(args[j+3])]]
			if not P.segment(points,target.get_size(),12.0):
				return {"error":"Check target anchors"}
			pairs[n]=points
	var report: Dictionary={"version":map.version,"source":digest,"target":candidate,"results":[]}
	report.anchors=pairs.get(0,[]) if map.version==1 else Session.pack(map,digest,candidate,pairs,{}).anchors
	if not owner_regions.is_empty():
		report.owner_regions=Session.pack(map,digest,candidate,pairs,records,owner_regions).regions
	for i in map.guides.size():
		var line:Dictionary=map.guides[i]
		var n:=P.frame_index(line)
		var match_info:Dictionary=records.get(i,{})
		if match_info.get("status")=="manual":
			match_info.measurement=P.compare(groups[n].base,pairs[n],line.points,match_info.points)
		elif not match_info:
			match_info=P.search(source,target,groups[n].base,pairs[n],line,owner_regions.get(n,[])) if pairs.has(n) else {"status":"anchors"}
		match_info.name=line.name
		match_info.kind=line.kind
		match_info.anchor=groups[n].anchor
		report.results.append(match_info)
	return report
