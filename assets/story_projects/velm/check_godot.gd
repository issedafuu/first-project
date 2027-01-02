extends SceneTree
# godot --headless --path <engine> --script <absolute check_godot.gd> -- <absolute studio/project.json>
const Projects = preload("res://editor/projects.gd")
const Story = preload("res://story.gd")
const Audit = preload("res://editor/audit.gd")
const Schema = preload("res://validate.gd")

func _initialize():
    var args = OS.get_cmdline_user_args()
    if args.size()!=1:
        printerr("Pass the absolute path to studio/project.json after --")
        quit(1)
        return
    var folder=OS.get_temp_dir().path_join("velm_import_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec()))
    var receiver=Projects.new(folder)
    var id=receiver.receive(args[0])
    if id.is_empty():
        printerr("RECEIVE ",receiver.error)
        quit(1)
        return
    var data=JSON.parse_string(FileAccess.get_file_as_string(receiver.folder_for(id).path_join("story.json")))
    var scan=Audit.new(data)
    if scan.invalid or scan.truncated or scan.findings.size()>0 or scan.endings.is_empty():
        printerr("AUDIT ",scan.invalid," truncated ",scan.truncated," ",scan.findings.slice(0,4))
        quit(1)
        return
    var tests=0
    var paths={}
    for s in scan.states:
        if s.id in ["cutdrive","cutfamily","cutphone","cutcoat"]:
            paths[s.id]=true
        if s.id not in ["silentwalk","elapsed","playvoice","tellsky","letfelix","saylive","twokitchens","splice","credits","gate","show","nextweek","nextdays","laptop","doorbell","cutdrive","cutfamily","cutphone","cutcoat","landing","busbychoice","stillbook","stillway","outside","ding","ceiling","request"]:
            continue
        var state=scan.replay(scan.index[scan.state_key(s.id,s.flags)])
        var session=Story.new(data)
        if not state or not session.restore(JSON.parse_string(JSON.stringify(state.snapshot()))) or session.current!=s.id or session.status()=="blocked" or (s.id=="show" and session.status()!="end"):
            printerr("RESTORE ",s.id)
            quit(1)
            return
        tests+=1
    var bundle=receiver.folder_for(id)
    for key in ["jump","till"]:
        var file="art/"+key+".png"
        assert(data[key].shot.back==key+".png")
        assert(FileAccess.get_sha256(bundle.path_join(file))==FileAccess.get_sha256(args[0].get_base_dir().path_join(file)))
        DirAccess.remove_absolute(bundle.path_join(file))
    DirAccess.remove_absolute(bundle.path_join("art"))
    for f in ["story.json","project.json"]:
        DirAccess.remove_absolute(bundle.path_join(f))
    DirAccess.remove_absolute(bundle)
    DirAccess.remove_absolute(folder)
    print("GODOT cards=",data.size()," reached=",scan.reached.size()," states=",scan.states.size()," transitions=",scan.count," restores=",tests," epilogues=",paths.size())
    if paths.size()!=4 or scan.reached.size()!=data.size():
        quit(1)
    else:
        print("PASS receive / audit / replay / restore")
        quit(0)
