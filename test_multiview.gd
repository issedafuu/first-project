extends SceneTree

const M = preload("res://editor/multiview.gd")

class ReviewBook:
	var data := {"version":1,"views":[]}
	var damaged := []
	func find(key):
		return {"multiview":data} if key=="hero@2" else {}
	func multiview_view_intact(view):
		return view.yaw not in damaged

func _initialize():
	var refs := [
		{"file":"a".repeat(64)+".png","view":"Анфас"},
		{"file":"b".repeat(64)+".png","view":"Три четверти"},
		{"file":"c".repeat(64)+".png","view":"Три четверти"}
	]
	var marks := {"Родинка":[20,25.0],"Шрам":null}
	var data := {"version":1,"views":[
		{"ref":refs[0],"yaw":0,"size":[100,50],"marks":marks},
		{"ref":refs[1],"yaw":-45,"size":[200,100],"marks":{"Родинка":[40,50],"Шрам":null}},
		{"ref":refs[2],"yaw":45.0,"size":[200,100],"marks":{"Родинка":null}}
	]}
	var book := ReviewBook.new()
	for yaw in [-85,-35,0,10,35,85]:
		var entry: Dictionary = data.views[0].duplicate(true)
		entry.yaw = yaw
		entry.ref.file = str(yaw)+".png"
		book.data.views.append(entry)
	for yaw in [-85,-35,0,10,35,85]:
		assert(M.review_view(book,"hero@2",yaw).view.yaw == yaw)
	assert(M.review_view(book,"hero@1",35).view.is_empty())
	assert(M.review_view(book,"hero@2",null).view.is_empty())
	assert(M.review_view(book,"hero@2",-50).view.yaw == -35)
	assert(M.review_view(book,"hero@2",-50.1).view.is_empty())
	assert(M.review_view(book,"hero@2",5).view.yaw == 10)
	book.damaged = [10]
	assert(M.review_view(book,"hero@2",10).view.yaw == 0)
	book.damaged = [0]
	assert(M.review_view(book,"hero@2",-1).view.is_empty())
	assert(M.review_view(book,"hero@2",-1).note.contains("изменён"))
	assert(book.data.views.size()==6 and M.review_reason(-1,1).contains("разные стороны"))
	assert(M.valid({},refs))
	assert(M.valid(data,refs))
	assert(M.valid(JSON.parse_string(JSON.stringify(data)),refs))
	assert(M.nearest(data,-72).yaw == -45)
	assert(M.nearest(data,72).yaw == 45)
	assert(M.nearest(data,75).yaw == 45)
	assert(M.nearest(data,76).is_empty())
	assert(M.nearest(data,-90).is_empty())
	assert(M.nearest(data,0).yaw == 0)
	assert(M.nearest(data,20).yaw == 0)
	assert(M.nearest(data,-20).yaw == 0)
	assert(M.nearest(data,-22.5).yaw == -45)
	assert(M.nearest(data,30).yaw == 45)
	var one_side := data.duplicate(true)
	one_side.views.remove_at(0)
	one_side.views.remove_at(1)
	assert(M.nearest(one_side,1).is_empty())
	assert(M.nearest(one_side,-5).is_empty())
	assert(M.nearest(one_side,INF).is_empty())
	var result := M.nearest(data,40)
	result.marks["Родинка"] = [5,5]
	assert(data.views[2].marks["Родинка"] == null)
	assert(not result.marks.has("Шрам"))
	assert(data.views[0].marks.has("Шрам"))
	assert(M.normalized_marks(data.views[0]) == M.normalized_marks(data.views[1]))
	assert(M.normalized_marks(data.views[1])["Родинка"] == [0.2,0.5])
	# Roll is an optional, explicit property of the exact source view. It
	# does not alter source coordinates or the signed-yaw selection. Legacy
	# records stay unmodified and explicit zero survives serialization.
	for angle in [-30, -12.5, 0, 0.0, 12.5, 30]:
		var rolled := data.duplicate(true)
		rolled.views[1].roll = angle
		assert(M.valid_roll(angle) and M.valid(rolled,refs))
		assert(M.valid(JSON.parse_string(JSON.stringify(rolled)),refs))
		var nearest := M.nearest(rolled,-45)
		assert(nearest == rolled.views[1] and nearest.has("roll"))
		assert(M.normalized_marks(nearest) == M.normalized_marks(data.views[1]))
		nearest.roll = 1.0
		assert(rolled.views[1].roll == angle)
		assert(not rolled.views[0].has("roll"))
		assert(M.nearest(rolled,45) == data.views[2])
	for bad_roll in [true,false,null,"0",NAN,INF,-INF,-30.01,30.01]:
		var rolled := data.duplicate(true)
		rolled.views[1].roll = bad_roll
		assert(not M.valid_roll(bad_roll) and not M.valid(rolled,refs))
		assert(M.nearest(rolled,0).is_empty())
	var extra := data.duplicate(true)
	extra.views[0].tilt = 0
	assert(not M.valid(extra,refs))
	extra.views[0].roll = 0
	assert(not M.valid(extra,refs))
	# Unknown fields cannot replace mandatory keys even at the correct size.
	for field in ["yaw","ref","size","marks"]:
		var broken_roll := data.duplicate(true)
		broken_roll.views[0].roll = 5
		broken_roll.views[0].erase(field)
		broken_roll.views[0].tilt = 5
		assert(not M.valid(broken_roll,refs))
	var empty := data.duplicate(true)
	empty.views[0].marks = {}
	assert(M.valid(empty,refs))
	assert(not M.valid({"version":1,"views":[]},refs))
	for field in ["yaw","ref","size","marks"]:
		var broken := data.duplicate(true)
		broken.views[0].erase(field)
		assert(not M.valid(broken,refs))
		assert(M.nearest(broken,0).is_empty())
	var duplicate_yaw := data.duplicate(true)
	duplicate_yaw.views[2].yaw = -45.0
	assert(not M.valid(duplicate_yaw,refs))
	assert(M.nearest(duplicate_yaw,0).is_empty())
	var duplicate_file := data.duplicate(true)
	duplicate_file.views[2].ref = refs[1]
	assert(not M.valid(duplicate_file,refs))
	var wrong_ref := data.duplicate(true)
	wrong_ref.views[0].ref.view = "Фронт"
	assert(not M.valid(wrong_ref,refs))
	for bad_yaw in [true,NAN,INF,-91,91]:
		var broken := data.duplicate(true)
		broken.views[0].yaw = bad_yaw
		assert(not M.valid(broken,refs))
	for bad_size in [[0,100],[100,1.5],[100,65537],[100,INF]]:
		var broken := data.duplicate(true)
		broken.views[0].size = bad_size
		assert(not M.valid(broken,refs))
	for bad_mark in [[-1,5],[100,10],[0,50],[0,NAN],[0],false,"hidden"]:
		var broken := data.duplicate(true)
		broken.views[0].marks["Родинка"] = bad_mark
		assert(not M.valid(broken,refs))
	var invalid_label := data.duplicate(true)
	invalid_label.views[0].marks["  "] = null
	assert(not M.valid(invalid_label,refs))
	for label in ["x".repeat(81)," Родинка","Родинка ","Родинка"+String.chr(10)+"Шрам","Родинка"+String.chr(13)+"Шрам","Родинка"+String.chr(9)+"Шрам","Родинка"+String.chr(127),"Родинка"+String.chr(0x2028)+"Шрам"]:
		invalid_label.views[0].marks = {label:null}
		assert(not M.valid(invalid_label,refs))
	assert(M.valid_label("Родинка на щеке"))
	var too_many := data.duplicate(true)
	for i in 9:
		too_many.views.append(data.views[0])
	assert(not M.valid(too_many,refs))
	print("PASS multiview references")
	quit()
