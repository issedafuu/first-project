extends SceneTree

# Map, original, candidate, then either a saved session or four coordinates
# per landmark pair in map order. Legacy single-pair calls remain valid.
const P = preload("res://editor/pocherk.gd")
const Session = preload("res://editor/pocherk_session.gd")
const Portable = preload("res://editor/pocherk_portable.gd")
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
	if not source or not target:
		return {"error":"Check map and images"}
	var decoded:=Portable.unpack(record,digest,source.get_size())
	if not decoded:
		return {"error":"Check map, source angle and images"}
	if digest!=FileAccess.get_sha256(args[1]) or candidate!=FileAccess.get_sha256(args[2]):
		return {"error":"Input changed during read"}
	var map: Dictionary=decoded.map
	var source_angle: Dictionary=decoded.get("angle",{})
	var groups:=P.frames(map)
	var pairs:={}
	var records:={}
	var owner_regions:={}
	var observed_yaw = null
	if args.size()==4:
		var session:=Session.unpack(Store.read(args[3]),map,digest,candidate,target.get_size())
		if not session:
			return {"error":"Invalid session for this pair and map"}
		pairs=session.pairs
		records=session.records
		owner_regions=session.get("regions",{})
		observed_yaw=session.get("observed_yaw")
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
	# Source-angle provenance must come from the map, never from a requested
	# angle. Target yaw is available only in the user-observation session.
	var compatibility:=Portable.compatibility(source_angle.get("yaw"),observed_yaw)
	if source_angle:
		report.source_angle=source_angle
	if observed_yaw!=null:
		report.observed_yaw=observed_yaw
	if source_angle and observed_yaw!=null:
		report.angle_compatibility=compatibility
	elif source_angle:
		report.angle_compatibility="unverified: observed target angle unavailable"
	elif observed_yaw!=null:
		report.angle_compatibility="unverified: signed source angle unavailable"
	report.anchors=pairs.get(0,[]) if map.version==1 else Session.pack(map,digest,candidate,pairs,{}).anchors
	if not owner_regions.is_empty():
		report.owner_regions=Session.pack(map,digest,candidate,pairs,records,owner_regions).regions
	for i in map.guides.size():
		var line:Dictionary=map.guides[i]
		var n:=P.frame_index(line)
		var match_info:Dictionary=records.get(i,{})
		if line.kind=="Лицо" and compatibility=="incompatible":
			# Retain an explicit visibility declaration, but do not infer geometry
			# or advise a repair in an incompatible head view.
			if Session.is_visibility(match_info.get("status","")):
				match_info={"status":match_info.status,"observation":"manual"}
			else:
				match_info={"status":"incompatible_angle"}
			match_info.angle_compatibility="incompatible"
		elif Session.is_visibility(match_info.get("status","")):
			# The reviewer chose a visibility state, so no search or geometry.
			# An expected absence comes from the human, not a weak match.
			match_info.observation="manual"
			if match_info.status=="expected_missing":
				match_info.advice="Restore only if intended and visible at this angle; check wardrobe and framing."
		elif not match_info:
			match_info=P.search(source,target,groups[n].base,pairs[n],line,owner_regions.get(n,[])) if pairs.has(n) else {"status":"anchors"}
		if match_info.has("points"):
			match_info.measurement=P.diagnostic(groups[n].base,pairs[n],line.points,match_info.points,source.get_size(),target.get_size())
		match_info.name=line.name
		match_info.kind=line.kind
		match_info.anchor=groups[n].anchor
		report.results.append(match_info)
	return report
