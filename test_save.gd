extends SceneTree

const Story = preload("res://story.gd")
const Demo = preload("res://demo.json")
const Schema = preload("res://validate.gd")
const Storage = preload("res://storage.gd")

func _initialize():
	call_deferred("run")

func run():
	var stage = preload("res://main.tscn").instantiate()
	stage.slot = "user://test-%s.save" % Time.get_ticks_usec()
	root.add_child(stage)
	stage.quick_load()
	assert(stage.story.current == "start")
	for i in 2:
		stage.restart()
		stage.advance(i)
		stage.advance(0)
		var snap = stage.story.snapshot()
		assert(snap.node == "train" and snap.history.size() == 2)
		stage.quick_save()
		stage.restart()
		assert(stage.story.history.is_empty())
		stage.quick_load()
		assert(stage.story.snapshot() == snap)
		assert(stage.story.options().size() == 1)
		stage.advance(0)
		assert(stage.story.current == ["left","right"][i])
		var before = stage.story.snapshot()
		for value in [null, [], {}, {"version":2}, {"history":[1]}, "x"]:
			assert(not stage.story.restore(value))
		for pair in [["version",2],["version","1"],["flags",{"kept":1}],["flags",{}],["node","start"],["history",[]]]:
			var bad = snap.duplicate(true)
			bad[pair[0]] = pair[1]
			assert(not stage.story.restore(bad))
		snap.history[0].choice = "deleted"
		assert(not stage.story.restore(snap))
		assert(stage.story.snapshot() == before)
		assert(stage.story.restore(JSON.parse_string(JSON.stringify(before))))
		assert(stage.story.status() == "end")
	assert(Storage.write(stage.slot, {"version":999}))
	stage.quick_load()
	assert(stage.story.current == "train" and not stage.story.flags.kept)
	assert(stage.notice.text.contains("копия"))
	for suffix in ["", ".bak"]:
		assert(DirAccess.remove_absolute(stage.slot + suffix) == OK)
	var data = Demo.data.duplicate(true)
	data.start.choices[0].set.kept = "true"
	assert(Schema.check(data).contains("wrong type"))
	data.start.choices[0].set = {"unknown":true}
	assert(Schema.check(data).contains("unknown"))
	data.start.vars.merge({"score":"number", "place":"string"})
	data.start.choices[0].set = {"kept":true,"score":1.25,"place":"Вокзал"}
	assert(Schema.check(data) == "")
	var session = Story.new(data)
	assert(session.choose_id("go_pocket"))
	var saved = JSON.parse_string(JSON.stringify(session.snapshot()))
	assert(session.restore(saved))
	assert(session.flags.place == "Вокзал" and session.flags.score == 1.25)
	data.start.choices.reverse()
	assert(session.restore(saved))
	data.start.choices[1].to = "bench"
	assert(not session.restore(saved))
	stage.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS save replay and types")
	quit()
