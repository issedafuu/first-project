extends SceneTree
const Block = preload("res://editor/blocking.gd")
const Story = preload("res://story.gd")
class SetUp extends "res://editor/blocking_render.gd":
    func figure(a:Dictionary):
        local.origin.y+=a.get("lift",0.0)
        local.origin.z+=a.get("behind",0.0)
        super.figure(a)
    func setting(id:int):
        surface=Surface.OBJECT
        if id==3:
            box(Vector3(0,.736,-.10),Vector3(.88,.045,.85),Color("895f47"))
            box(Vector3(0,.30,-.10),Vector3(.13,.6,.18),Color("664532"))
            for s in [-1,1]:
                box(Vector3(.19*s,.838,-.078),Vector3(.071,.155,.07),Color("c4b897"))
            box(Vector3(.0,.83,-.27),Vector3(.115,.145,.05),Color("fcf4da"))
            box(Vector3(0,1.43,-.89),Vector3(6,3,.08),Color("292a38"))
            box(Vector3(0,1.35,-.84),Vector3(2.42,1.05,.05),Color("59677b"))
            for v in [-1,0,1]:
                box(Vector3(v*.9,1.35,-.79),Vector3(.037,1.05,.06),Color("261c11"))
        else:
            box(Vector3(0,-2.62,-3.0),Vector3(20,.1,17),Color("f7fbff"))
            box(Vector3(0,.63,-.43),Vector3(4,.06,.24),Color("ebe6d1"))
            for s in [-1.17,.08,1.56]:
                box(Vector3(s,1.55,-.48),Vector3(.04,1.65,.08),Color("bcad96"))
            box(Vector3(0,.30,-.44),Vector3(4,.60,.10),Color("544939"))
            for s in [-2.4,-1.2,.0,1.2,2.4]:
                box(Vector3(s,-1,-6.5),Vector3(.08,3.8,.05),Color("3e3a32"))

func output(key:String,state:Dictionary):
    assert(Block.valid(state,{}))
    var render=SetUp.new()
    var art=render.render(state,832)
    var path=OS.get_cmdline_user_args()[0].path_join(key)
    assert(art.save_png(path+".png")==OK)
    var h=FileAccess.open(path+".json",FileAccess.WRITE)
    h.store_string(JSON.stringify(state,"  "))
    print(key,"   ",state.view,"   size ",art.get_size())
func _initialize():
    var source=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[1]))
    var book=Story.new(source)
    for n in 110:
        if book.current in ["jump","till"]:print("story: ",book.current,"  ",source[book.current].text.left(76))
        if not book.choose(0):break
    var bar=Block.preset(3)
    bar.view.merge({"orbit":-6,"distance":2.37,"elevation":1,"aim_y":.964,"aim_z":.04,"fov":25.0,"azimuth":-25,"altitude":63},true)
    bar.actors[0].merge({"x":-.641,"turn":76,"bend":17,"head":-8,"nod":-8,"ls":44,"le":145,"la":-12,"rs":59,"re":49},true)
    bar.actors[1].merge({"x":.65,"turn":-68,"bend":11,"head":-5,"nod":-12,"ls":27,"le":32,"la":-4,"rs":52,"re":63},true)
    output("till",bar)
    var win=Block.fresh()
    win.set_id=1
    win.view.merge({"orbit":0,"distance":1.68,"elevation":31,"aim_y":1.16,"aim_z":-.15,"fov":39.0,"azimuth":156,"altitude":25},true)
    win.actors[0].merge({"x":-.46,"z":0,"height":1.32,"turn":119,"nod":21,"head":-4,"rs":129,"re":12,"ra":14,"lift":.13},true)
    var father=Block.actor(1)
    father.merge({"x":1.55,"z":-3,"behind":-2.95,"turn":-19,"nod":-32,"ls":139,"le":12,"la":-28,"lift":-2.56,"stride":9},true)
    win.actors.append(father)
    output("jump",win)
    quit()
