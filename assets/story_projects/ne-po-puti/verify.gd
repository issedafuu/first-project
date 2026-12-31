extends SceneTree
const Storage = preload("res://storage.gd")
const Schema = preload("res://validate.gd")
const Audit = preload("res://editor/audit.gd")
const Story = preload("res://story.gd")
const Projects = preload("res://editor/projects.gd")
const Document = preload("res://editor/document.gd")

func ensure(value: bool, message: String):
	if not value:
		printerr("FAIL: ",message)
		quit(1)
		return false
	return true

func _initialize():
	var nodes: Dictionary = Storage.read("res://assets/story_projects/ne-po-puti/story.json")
	if not ensure(Document.problem(nodes) == "", Document.problem(nodes)): return
	var project = Projects.new("user://proof_ne_po_puti_" + Crypto.new().generate_random_bytes(8).hex_encode() + "")
	var id: String = project.receive(ProjectSettings.globalize_path("res://assets/story_projects/ne-po-puti/project.json"))
	if not ensure(id != "", project.error): return
	var imported: Dictionary = Storage.read(project.folder_for(id).path_join("story.json"))
	if not ensure(imported == nodes, "import mismatch"): return
	project.discard_new(project.folder_for(id),{})
	DirAccess.remove_absolute(project.root)
	var a = Audit.new(imported)
	print("AUDIT ", JSON.stringify(a.summary()))
	if not ensure(a.invalid == "" and not a.truncated and a.findings.is_empty(), str(a.findings)): return
	if not ensure(a.endings.size() == 16, "expected 16 final states"): return
	var count := 0
	var min_steps := 10000
	var max_steps := 0
	var paths := {}
	for direct in [true,false]:
		for help_lea in [true,false]:
			for spoke in [true,false]:
				for boundary in [true,false]:
					var s = Story.new(imported)
					var steps := 0
					var school_seen := false
					var office_seen := false
					var chosen := {}
					while s.status() == "active":
						var opts: Array = s.options()
						var index := 0
						if s.current in ["teacher_question","school_choice","office_choice","jim_silence"]:
							if not ensure(opts.size() == 2, "wrong choice count at "+s.current): return
							var wants_first: bool = {"teacher_question":direct,"school_choice":help_lea,"office_choice":not spoke,"jim_silence":boundary}[s.current]
							index = 0 if wants_first else 1
							chosen[s.current] = opts[index].id
						elif not ensure(opts.size() == 1, "unexpected choice at "+s.current): return
						if s.current == "adult_eyes":
							school_seen = true
							if not ensure(s.flags.get("direct") == direct and s.flags.get("help_lea") == help_lea, "lost prologue flags"): return
							var copy = Story.new(imported)
							if not ensure(copy.restore(s.snapshot()) and copy.summary()==s.summary(), "prologue restore"): return
						if s.current == "email_gate":
							office_seen = true
							if not ensure(s.flags.get("spoke") == spoke, "lost office flag"): return
						if not ensure(s.choose(index), "invalid transition"): return
						steps += 1
						if not ensure(steps < 150, "runaway path"): return
					if not ensure(s.current == "end" and school_seen and office_seen, "route did not converge"): return
					if not ensure(s.flags == {"direct":direct,"help_lea":help_lea,"spoke":spoke,"boundary":boundary}, "wrong final flags: "+str(s.flags)): return
					var restored = Story.new(imported)
					if not ensure(restored.restore(s.snapshot()) and restored.summary()==s.summary(), "final restore"): return
					paths[JSON.stringify(chosen)] = true
					min_steps=mini(min_steps,steps)
					max_steps=maxi(max_steps,steps)
					count+=1
	if not ensure(paths.size()==16, "paths not distinct"): return
	print("PASS: actual Projects.receive + schema + graph audit + ",count," routes + school/final save restoration; scene transitions ",min_steps,"..",max_steps)
	quit(0)
