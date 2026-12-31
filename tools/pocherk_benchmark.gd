extends SceneTree
# Controlled counterexamples. Synthetic stamps give exact known positions.
const P = preload("res://editor/pocherk.gd")
const FACE = [[135,66],[225,66]]
const BODY = [[115,180],[245,180]]
const PIN = [[162,239],[198,239]]
const MARK = [[138,92],[162,92]]
const PROBE = [[162,115],[198,115]]

var reverse_search:=true
var cycle_only:=false

func blank()->Image:
	var img:=Image.create_empty(360,320,false,Image.FORMAT_RGBA8)
	img.fill(Color("23262b"))
	return img

func stamp(img: Image, center: Vector2i, r:int, variant:=false):
	for y in range(-r,r+1):
		for x in range(-r,r+1):
			if x*x+y*y>r*r:
				continue
			var ink:= x>0 and y>0
			if variant and x<0 and abs(y)<r*0.32:
				ink=true
			img.set_pixelv(center+Vector2i(x,y),Color("555150") if ink else Color("f6f1e8"))

func _initialize():
	var summary:={}
	var start:=Time.get_ticks_msec()
	var flags:=OS.get_cmdline_user_args()
	var local:bool="--baseline" not in flags and "--global" not in flags
	cycle_only="--cycle-only" in flags
	reverse_search="--baseline" not in flags and "--one-way" not in flags
	# Paired positive/negative cases in each independent category.
	for i in 12:
		var head:=[[135,66-i*2],[225,66+i*2]]
		var source:=blank()
		var target:=blank()
		stamp(source,Vector2i(180,239),18)
		stamp(source,Vector2i(150,92),12)
		var d:=Vector2i((i%3-1)*3,(i%2)*2)
		var face_center:=Vector2i(P.midpoint(P.project(FACE,head,MARK)).round())+d
		var goal:=Vector2i(180,239)+d
		stamp(target,goal,18)
		stamp(target,face_center,12)
		probe(summary,"pin",source,target,BODY if local else FACE,BODY if local else head,PIN,goal)
		probe(summary,"face",source,target,FACE,head,MARK,face_center)
		var origin:=Vector2i(180,115)
		var ref:=blank()
		stamp(ref,origin,18)
		# Two similar but separate buttons in the source, only the neighbour in the target.
		var dir:=Vector2i(-1 if i%2 else 1,0)
		var neighbour:=origin+dir*(42+i)
		stamp(ref,neighbour,18,true)
		var second:=blank()
		stamp(second,neighbour,18,true)
		var orient:=[[58,100],[302,100]]
		probe(summary,"occluded_neighbour",ref,second,orient,orient,PROBE,null)
		var both:=blank()
		stamp(both,origin+d,18)
		stamp(both,neighbour,18,true)
		probe(summary,"visible_neighbour",ref,both,orient,orient,PROBE,origin+d)
		var single:=blank()
		stamp(single,origin+d,18)
		probe(summary,"twin_lost",ref,single,orient,orient,PROBE,origin+d)
		probe(summary,"missing",ref,blank(),orient,orient,PROBE,null)
	if "--challenge" in flags:
		# The original button has no neighbour. A different, visually
		# identical button enters the frame while the original is occluded.
		var ref:=blank()
		stamp(ref,Vector2i(180,115),18)
		var orient:=[[58,100],[302,100]]
		for i in 12:
			var clone:=blank()
			var point:=Vector2i(180+(24+i)*(-1 if i%2 else 1),115)
			stamp(clone,point,18)
			# Exactly the same pixels, two opposite truths. A large
			# movement costs a missed observation for a real moving item.
			probe(summary,"new_clone",ref,clone,orient,orient,PROBE,null)
			probe(summary,"true_motion",ref,clone,orient,orient,PROBE,point)
			var near:=blank()
			stamp(near,Vector2i(180+i,115),18)
			probe(summary,"near_clone",ref,near,orient,orient,PROBE,null)
	print(JSON.stringify(summary))
	print("ms ",Time.get_ticks_msec()-start)
	quit()

func probe(summary:Dictionary,key:String,a:Image,b:Image,base:Array,anchors:Array,points:Array,expected):
	var line:={"name":key,"kind":"Вещь","piece":0,"points":points}
	var out:Dictionary
	if not reverse_search:
		out=P.locate(a,b,base,anchors,points)
	elif cycle_only:
		out=P.round_trip(a,b,base,anchors,points)
	else:
		out=P.search(a,b,base,anchors,line)
	var stats:Dictionary=summary.get_or_add(key,{"hit":0,"wrong":0,"abstain":0,"clear":0})
	if not out.has("points"):
		stats["clear" if expected==null else "abstain"]+=1
	elif expected!=null and P.midpoint(out.points).distance_to(Vector2(expected))<=3.0:
		stats.hit+=1
	else:
		stats.wrong+=1
