extends SceneTree

func _initialize():
	var args := OS.get_cmdline_user_args()
	var data = preload("res://demo.json").data
	if args.size():
		data = preload("res://storage.gd").read(args[0])
	if not data is Dictionary:
		printerr("Cannot open a story dictionary")
		quit(1)
		return
	var audit = preload("res://editor/audit.gd").new(data)
	print(JSON.stringify(audit.summary()))
	for i in mini(audit.findings.size(),20):
		var item = audit.findings[i].duplicate()
		if item.state >= 0:
			item.route = audit.route(item.state).slice(0,40)
		print(JSON.stringify(item))
	if audit.truncated:
		quit(2)
	elif audit.invalid != "" or audit.findings.size():
		quit(1)
	else:
		quit()
