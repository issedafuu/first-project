extends Control
const Book=preload("res://story.gd")
# Сохраняем закладку предыдущей версии. Граф и ID переходов прежние.
const SAVE="user://velm_v3.json"
const PAPER=Color("f4f0e2")
const QUIET=Color("abc1be")
const HONEY=Color("f7ce80")
const RULE=Color("304648")
const INK=Color("0c1a20")
const PANEL=Rect2(52,162,708,472)
const SHEETS=["water","flat","kitchen","street"]
var pages:Dictionary
var shots:Dictionary
var book
var images=[]
var originals={}
const ShotCamera=preload("res://visual/camera.gd")
var actors={}
var chapter:Label
var time_label:Label
var body:Label
var count_label:Label
var advance:Button
var undo:Button
var home:Button
var mute:Button
var menu=true
var quiet=false
var frame:Array=[]
var elapsed=0.0
var choices=[]
var test_mode=false
var longest=0.0
var last_key=""
var ambient=""
var fade:Tween
var _history=[]

func panel_style(c:Color)->StyleBoxFlat:
    var s=StyleBoxFlat.new()
    s.bg_color=c
    s.set_corner_radius_all(4)
    s.content_margin_left=14
    s.content_margin_right=14
    return s

func words(rect:Rect2,size_px:int,tint:Color)->Label:
    var l=Label.new()
    l.position=rect.position
    l.size=rect.size
    l.add_theme_color_override("font_color",tint)
    l.add_theme_font_size_override("font_size",size_px)
    l.add_theme_constant_override("line_spacing",6)
    l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    l.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(l)
    return l

func btn(txt:String,r:Rect2,callback:Callable)->Button:
    var b=Button.new()
    b.position=r.position
    b.size=r.size
    b.text=txt
    b.focus_mode=Control.FOCUS_NONE
    b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
    b.add_theme_stylebox_override("normal",panel_style(Color("192f35")))
    b.add_theme_stylebox_override("hover",panel_style(Color("294247")))
    b.add_theme_stylebox_override("pressed",panel_style(Color("38575a")))
    b.add_theme_color_override("font_color",HONEY)
    b.add_theme_font_size_override("font_size",20)
    b.pressed.connect(callback)
    add_child(b)
    return b

func _ready():
    test_mode="--test" in OS.get_cmdline_user_args()
    pages=JSON.parse_string(FileAccess.get_file_as_string("res://story.json"))
    shots=JSON.parse_string(FileAccess.get_file_as_string("res://frames.json"))
    assert(preload("res://validate.gd").check(pages)=="")
    book=Book.new(pages)
    if not test_mode and FileAccess.file_exists(SAVE):
        book.restore(JSON.parse_string(FileAccess.get_file_as_string(SAVE)))
    for asset in SHEETS:
        var texture=load("res://art/"+asset+".png")
        assert(texture!=null)
        images.append(texture)
    for key in shots:
        if shots[key][1]!=null:continue
        var texture=load("res://art/"+shots[key][0]+".png")
        assert(texture!=null and ShotCamera.valid(shots[key][8]))
        originals[shots[key][0]]=texture
    for id in ["velm","rain","pool","buzz","cloth"]:
        var player=AudioStreamPlayer.new()
        player.stream=load("res://sound/"+id+".mp3")
        assert(player.stream and player.stream.get_length()>0)
        player.stream.loop=id in ["rain","pool"]
        player.volume_db=-14 if id in ["rain","pool"] else (-7 if id=="velm" else -16)
        actors[id]=player
        add_child(player)
    chapter=words(Rect2(52,39,1060,65),30,PAPER)
    time_label=words(Rect2(52,675,714,88),21,QUIET)
    count_label=words(Rect2(52,809,660,46),17,QUIET)
    body=words(Rect2(821,134,568,521),24,PAPER)
    body.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
    advance=btn("Дальше  →",Rect2(1155,790,232,60),next)
    undo=btn("←  Назад",Rect2(965,790,176,60),back)
    home=btn("Обложка",Rect2(1220,36,167,47),cover)
    mute=btn("Звук  вкл",Rect2(1056,36,150,47),sound)
    for i in 3:
        var b=btn("",Rect2(820,0,568,76),choose.bind(i))
        b.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
        b.alignment=HORIZONTAL_ALIGNMENT_LEFT
        b.add_theme_font_size_override("font_size",18)
        choices.append(b)
    cover()
    if test_mode:call_deferred("test_demo")

func sound():
    quiet=not quiet
    mute.text="Звук  выкл" if quiet else "Звук  вкл"
    AudioServer.set_bus_mute(0,quiet)

func music(k):
    if test_mode:return
    var bed="pool" if k in ["wet","spot","nose","deep","wiper","coin"] else ("rain" if shots.has(k) and shots[k][5]=="04" else "")
    if bed!=ambient:
        if ambient:actors[ambient].stop()
        ambient=bed
        if bed:actors[bed].play()
    if k in ["snow","pub","cover"]:
        actors.velm.play()
    if k in ["start","eggs","empty"]:actors.velm.stop()
    if k in ["reply","draft","ring","dog"]:actors.buzz.play()
    if k in ["spot","talk","napkins","letter"]:actors.cloth.play()

func cover():
    menu=true
    for b in choices:b.hide()
    chapter.text="В Е Л Ь М     /     Н О Я Б Р Ь"
    time_label.text="Первые пять глав    ·    18+"
    count_label.text="Пробел или →   дальше       ←   назад       1–3   выбор"
    frame=["cover",0,0.5,0.5,1.0]
    elapsed=0
    body.add_theme_font_size_override("font_size",64)
    body.text="Мальчик ждёт\nу кассы"
    body.size.y=470
    body.position.y=147
    home.hide()
    undo.visible=not book.history.is_empty()
    undo.text="Сначала"
    advance.show()
    advance.text="Начать  →" if book.history.is_empty() else "Продолжить"
    music("cover")
    queue_redraw()

func paint():
    menu=false
    home.show()
    var k=book.current
    var scene=shots[k]
    if frame.is_empty() or scene[0]!=frame[0]:
        elapsed=0
    frame=scene
    var opts=book.options()
    var branching=opts.size()>1
    chapter.text=scene[5]+"     /     "+scene[6]
    time_label.text=scene[7]
    count_label.text="Конец первой части" if opts.is_empty() else ("Выберите действие" if branching else "ВЕЛЬМ     /     "+str(book.history.size()+1).pad_zeros(3))
    var textval=pages[k].text
    var font_size=23 if textval.length()>300 else 25
    body.text=textval
    var top=111
    var bottom=763-(82*opts.size() if branching else 0)
    body.position.y=top
    body.add_theme_font_size_override("font_size",font_size)
    body.size=Vector2(568,bottom-top)
    while body.get_minimum_size().y>bottom-top and font_size>16:
        font_size-=1
        body.add_theme_font_size_override("font_size",font_size)
    body.size=Vector2(568,bottom-top)
    for i in choices.size():
        var b=choices[i]
        b.visible=branching and i<opts.size()
        if b.visible:
            b.text=str(i+1)+"    "+opts[i].label
            b.position.y=bottom+82*i
            b.size=Vector2(568,76)
    advance.visible=not branching
    advance.text="На обложку" if opts.is_empty() else "Дальше  →"
    undo.visible=not book.history.is_empty()
    undo.text="←  Назад"
    if not test_mode:
        if fade:fade.kill()
        body.modulate.a=.25
        fade=create_tween()
        fade.tween_property(body,"modulate:a",1.0,.17)
        if k!=last_key:music(k)
        var file=FileAccess.open(SAVE,FileAccess.WRITE)
        if file:
            file.store_string(JSON.stringify(book.snapshot()))
            file.close()
    last_key=k
    queue_redraw()

func choose(i):
    if not menu and book.choose(i):paint()

func next():
    if menu:paint()
    elif book.status()=="end":cover()
    elif book.options().size()==1:choose(0)

func back():
    if menu:
        if not book.history.is_empty():
            var d=ConfirmationDialog.new()
            d.dialog_text="Начать заново и заменить закладку?"
            d.confirmed.connect(func():book=Book.new(pages);paint())
            d.visibility_changed.connect(func():
                if not d.visible:d.queue_free())
            add_child(d)
            d.popup_centered()
        return
    if book.history.is_empty():return
    var fresh=Book.new(pages)
    for step in book.history.slice(0,book.history.size()-1):
        fresh.choose_id(step.choice)
    book=fresh
    paint()

func _unhandled_input(e):
    if test_mode:return
    if e is InputEventKey and e.pressed and not e.echo:
        match e.keycode:
            KEY_ENTER,KEY_SPACE,KEY_RIGHT:next()
            KEY_LEFT:
                if not menu:back()
            KEY_ESCAPE:cover()
            KEY_1,KEY_2,KEY_3:
                if book.options().size()>1:choose(e.keycode-KEY_1)
            KEY_M:sound()
    if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and PANEL.has_point(e.position):
        next()

func _process(dt):
    elapsed+=dt
    if elapsed<10 or ambient!="":queue_redraw()

func source_rect(row:Array, dimensions:Vector2, seconds:float)->Rect2:
    var pose=ShotCamera.sample(row[8],seconds)
    var visible_size=dimensions/pose.x
    var origin=(dimensions-visible_size)*.5-visible_size*Vector2(pose.y,pose.z)*.5
    return Rect2(origin,visible_size)

func _draw():
    draw_rect(Rect2(0,0,1440,880),INK)
    draw_line(Vector2(52,103),Vector2(1387,103),RULE)
    draw_line(Vector2(52,774),Vector2(1387,774),RULE)
    if frame.is_empty():return
    if frame[1]==null:
        var still:Texture2D=originals[frame[0]]
        var dims=still.get_size()
        var dest_size=dims*minf(PANEL.size.x/dims.x,PANEL.size.y/dims.y)
        var dest=Rect2(PANEL.get_center()-dest_size*.5,dest_size)
        draw_texture_rect_region(still,dest,source_rect(frame,dims,elapsed))
    else:
        var id=int(frame[1])
        var tex=images[id>>2]
        var cell=tex.get_size()*.5
        var anchor=Vector2(id%2,id/2)*cell
        var scale_v:float=frame[4]*(1.0+.043*smoothstep(0,10,elapsed))
        var dim=(cell-Vector2(18,12))/scale_v
        var origin=anchor+Vector2(9,6)+(cell-Vector2(18,12)-dim)*Vector2(frame[2],frame[3])
        draw_texture_rect_region(tex,PANEL,Rect2(origin,dim))
    if ambient=="pool":
        for i in 15:
            var u=fmod(i*.191+elapsed*(.085+.006*(i%4)),1)
            var pt=Vector2(480+35*sin(5*u+i)+i*4,621-448*u)
            draw_arc(pt,2+i%4,0,5.25,18,Color(1,1,1,.65*sin(u*PI)),1.4,true)
    elif ambient=="rain":
        for i in 76:
            var pt=Vector2(60+(i*197)%686,167+fmod(i*167+elapsed*(225+32*(i%3)),445))
            draw_line(pt,pt+Vector2(-3,12),Color(1,1,1,.45),1.2,true)
    if elapsed<.45:
        draw_rect(PANEL,Color(INK, (.98 if frame[0] in ["hit","coin","empty"] else .36)*(1.0-elapsed/.45)))
    draw_line(Vector2(52,774),Vector2(52+1335*(0 if menu else float(frame[5])/5.0),774),HONEY,2)

func test_demo():
    for key in ["jump","till"]:
        assert(originals.has(key))
        var dims=originals[key].get_size()
        assert(dims==Vector2(1672,941))
        for tick in range(91):
            var rect=source_rect(shots[key],dims,tick/12.0)
            assert(Rect2(Vector2.ZERO,dims).grow(.01).encloses(rect))
            if tick<=12:assert(rect.size.is_equal_approx(dims))
            if tick==90:assert(rect.size.x<dims.x)
    print("Approved illustrations PASS · 182 camera samples")
    var seen={}
    var queue=[Book.new(pages)]
    var max_h=0
    while queue.size()>0:
        book=queue.pop_front()
        var k=book.current
        var sig=k+JSON.stringify(book.flags)
        if seen.has(sig):continue
        seen[sig]=true
        paint()
        var opts=book.options()
        if body.size.y+body.position.y>764-(82*opts.size() if opts.size()>1 else 0):
            printerr("text overflow ",k)
            get_tree().quit(2)
            return
        for b in choices:
            if b.visible:max_h=max(max_h,b.size.y)
        if opts.is_empty() and k!="empty":
            printerr("bad end ",k)
            get_tree().quit(2)
            return
        for i in opts.size():
            var s=Book.new(pages)
            if not s.restore(book.snapshot()) or not s.choose(i):
                get_tree().quit(3)
                return
            queue.append(s)
    if max_h>82:
        printerr("choice too tall ",max_h)
        get_tree().quit(4)
        return
    print("DEMO PASS cards=",pages.size()," states=",seen.size()," max choice height=",max_h)
    get_tree().quit()
