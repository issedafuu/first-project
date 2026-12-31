extends Node

const Library = preload("res://sound/library.gd")
const HEADROOM = .30
# Preserve short attacks on ordinary 20+ fps updates; real hitches need catch-up.
const CUE_FRAME_GRACE := .05
var channels := {}
var outgoing := {}
var events := []
var pending := []
var missing := []
var time := 0.0
var suspended := false
var muted := false

var folder := Library.FOLDER

func _init():
	set_process(false)

func release(player: AudioStreamPlayer):
	player.stop()
	remove_child(player)
	player.queue_free()

func clear_events(advancing := false):
	# A bridge carries only an already playing sound across one story cut.
	# Nothing scheduled in the old scene may fire in the new one.
	pending.clear()
	for player in events.duplicate():
		if advancing and player.get_meta("bridge",false) and (player.playing or player.stream_paused):
			player.remove_meta("bridge")
			continue
		events.erase(player)
		release(player)

func reset():
	clear_events()
	for pool in [channels,outgoing]:
		for voice in pool.values():
			release(voice.player)
		pool.clear()
	time = 0
	missing.clear()
	set_process(false)

func create_voice(clip: String, looped: bool, offset := 0.0):
	var sample := Library.stream_for(clip,looped,folder)
	if not sample:
		if not missing.has(clip):
			missing.append(clip)
		return null
	# A fully elapsed cue is not missing: it simply no longer belongs to this frame.
	if not looped and offset >= sample.get_length():
		return null
	var player := AudioStreamPlayer.new()
	player.stream = sample
	player.volume_linear = 0
	add_child(player)
	player.play(offset)
	player.stream_paused = suspended
	return player

func ramp(voice: Dictionary, target: float, duration: float):
	voice.start = voice.gain
	voice.target = target
	voice.duration = duration
	voice.age = 0.0
	mix(voice,0)

func mix(voice: Dictionary, delta: float):
	voice.age += delta
	var t := 1.0 if voice.duration <= 0 else smoothstep(0,voice.duration,voice.age)
	var target: float = voice.target
	if target > 0 and not voice.curve.is_empty():
		target *= Library.level(voice.curve,time)
	voice.gain = lerpf(voice.start,target,t)
	voice.player.volume_linear = 0.0 if muted else voice.gain * HEADROOM

func enter(config: Dictionary, restored := false, advancing := false):
	clear_events(advancing and not restored)
	missing.clear()
	time = 0
	var fade: float = config.get("fade",.8)
	for track in Library.TRACKS:
		var target: Dictionary = config.get(track,{})
		var id: String = target.get("clip","")
		var gain: float = target.get("gain",.65)
		var curve: Array = target.get("curve",[])
		if channels.has(track) and channels[track].clip == id:
			var same = channels[track]
			if not is_equal_approx(same.target,gain) or curve or same.curve:
				same.curve = curve
				ramp(same,gain,fade)
			continue
		# Reverse an interrupted crossfade without restarting the outgoing audio.
		var reuse = null
		if outgoing.has(track) and outgoing[track].clip == id:
			reuse = outgoing[track]
			outgoing.erase(track)
		if channels.has(track):
			if outgoing.has(track):
				release(outgoing[track].player)
			outgoing[track] = channels[track]
			channels.erase(track)
			ramp(outgoing[track],0,fade)
		if id == "":
			continue
		if not reuse:
			var player = create_voice(id,true)
			if not player:
				continue
			reuse = {"clip":id,"player":player,"gain":0.0}
		reuse.curve = curve
		channels[track] = reuse
		ramp(reuse,gain,fade)
	if fade == 0:
		for voice in outgoing.values():
			release(voice.player)
		outgoing.clear()
	if not restored:
		pending = config.get("cues",[]).duplicate(true)
		for cue in pending:
			if Library.path_ok(cue.clip) and not FileAccess.file_exists(folder+cue.clip) and not missing.has(cue.clip):
				missing.append(cue.clip)
		pending.sort_custom(func(a,b): return a.at < b.at)
	set_process(true)
	_process(0.0)

func trigger(item: Dictionary, offset := 0.0):
	var player = create_voice(item.clip,false,offset)
	if not player:
		return
	if events.size() >= 8:
		release(events.pop_front())
	events.append(player)
	if item.get("bridge",false):
		player.set_meta("bridge",true)
	player.set_meta("gain",item.get("gain",.65))
	player.volume_linear = 0.0 if muted else player.get_meta("gain")*HEADROOM

func pause_all(value: bool):
	suspended = value
	for player in get_children():
		player.stream_paused = value

func silence(value: bool):
	muted = value
	for pool in [channels,outgoing]:
		for voice in pool.values():
			mix(voice,0)
	for player in events:
		player.volume_linear = 0.0 if muted else player.get_meta("gain")*HEADROOM

func _process(delta):
	if suspended:
		return
	time += delta
	for player in events.duplicate():
		if not player.playing:
			events.erase(player)
			release(player)
	while pending.size() and pending.front().at <= time:
		var cue: Dictionary = pending.pop_front()
		trigger(cue,maxf(0,time-cue.at) if delta > CUE_FRAME_GRACE else 0.0)
	for track in outgoing.keys():
		var voice = outgoing[track]
		mix(voice,delta)
		if voice.age >= voice.duration:
			release(voice.player)
			outgoing.erase(track)
	var busy := not pending.is_empty() or not outgoing.is_empty() or not events.is_empty()
	for voice in channels.values():
		if voice.age < voice.duration or (voice.curve and time-delta <= voice.curve.back().at):
			mix(voice,delta)
			busy = true
	set_process(busy)

# Start a single-node audition at a chosen point. Earlier cues stay silent.
func audition(config: Dictionary, at: float):
	reset()
	pause_all(false)
	enter(config,true)
	for voice in channels.values():
		var length: float = voice.player.stream.get_length()
		if length > 0 and at > 0:
			voice.player.seek(fmod(at,length))
	for item in config.get("cues",[]):
		if item.at >= at or is_equal_approx(item.at,at):
			pending.append(item)
	pending.sort_custom(func(a,b): return a.at < b.at)
	_process(at)
	set_process(false)
