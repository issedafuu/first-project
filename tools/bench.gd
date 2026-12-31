extends SceneTree

# Use a private, disposable path so a benchmark cannot touch a player's saves.
func _initialize():
	call_deferred("run")

func percentile(values: Array, p: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return snappedf(sorted[clampi(ceili(sorted.size()*p)-1,0,sorted.size()-1)]/1000.0,.001)

func run():
	var start := Time.get_ticks_usec()
	var stage = load("res://main.tscn").instantiate()
	stage.slot = "user://probe-%d.save" % Time.get_ticks_usec()
	root.add_child(stage)
	var ready := Time.get_ticks_usec()
	await process_frame
	await process_frame
	var data := {"start_ms":ready/1000.0,"create_ms":(ready-start)/1000.0,
		"first_frame_ms":Time.get_ticks_usec()/1000.0}
	var frames := []
	var cuts := []
	var cold := []
	var resources := []
	for i in 12:
		for choice in [i%2,0,0,-1]:
			var t := Time.get_ticks_usec()
			if choice < 0:
				stage.restart()
			else:
				stage.advance(choice)
			var cost := Time.get_ticks_usec()-t
			if i == 0:
				cold.append(cost/1000.0)
			else:
				cuts.append(cost)
			await process_frame
			for j in 3:
				var previous := Time.get_ticks_usec()
				await process_frame
				frames.append(Time.get_ticks_usec()-previous)
		resources.append([get_node_count(),OS.get_static_memory_usage(),Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)])
	data.cold_ms = cold
	data.cut_p50_ms = percentile(cuts,.5)
	data.cut_p95_ms = percentile(cuts,.95)
	data.frame_p50_ms = percentile(frames,.5)
	data.frame_p95_ms = percentile(frames,.95)
	data.warm = resources[3]
	data.end = resources.back()
	data.peak_bytes = OS.get_static_memory_peak_usage()
	print("BENCH ",JSON.stringify(data))
	stage.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	quit()
