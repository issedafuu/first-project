"""Build the thirteen-chapter reading copy in isolation. Python 3.9+."""
import shutil
import sys
import tempfile
from pathlib import Path

draft = Path(__file__).resolve().parent
src = Path(sys.argv[1]).resolve()
out = Path(sys.argv[2]).resolve()
if out.exists():
    raise FileExistsError(out)
parts = [draft.parent/'opening07'] * 5 + [draft.parent/'opening08'] * 2 + [draft.parent/'opening09'] * 2 + [draft.parent/'opening10'] * 2 + [draft] * 2
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)/'velm'
    shutil.copytree(src, root, ignore=shutil.ignore_patterns(
        '.godot', '__pycache__', '*.html', 'opening*'))
    for i,part in enumerate(parts, 1):
        rel = f'scenes/{i:02d}.txt'
        s = (part/rel).read_text(encoding='utf8')
        if i in (5,7,9,11,13):
            assert s.endswith('\n!\n')
            s = s[:-2]
        (root/rel).write_text(s,encoding='utf8')
    sys.path.insert(0,str(root))
    import story, shots, look
    look.install(story.G)
    template = (root/'reader.html.in').read_text(encoding='utf8')
    # The chapter shortcut has its own starting point. Never fabricate earlier decisions.
    changes = [
        ('velm.underwater.6','velm.preview.11'),
        ('Пять глав с рисунками и звуком · 25 глав целиком','Главы 01–05 с рисунками и звуком · 06–13 в тексте'),
        ('Вельм 06','Вельм · 11'),
        ('Мальчик ждёт у кассы</title>','Мальчик ждёт у кассы · Главы 01–13</title>'),
        ("k==='show'?100:(Number(nr)-.5)*4","k==='rentlast'?100:(Number(nr)-.5)*100/13"),
        ("here().k==='show'?", "here().k==='rentlast'?"),
        ('<em>Конец</em>','<em>Конец тринадцатой главы</em>'),
        ("['wet','spot'", "['wet','poolwindow','spot'"),
        ('<button id="startover"', '<button id="twelve">С главы 12</button><button id="ten">С главы 10</button><button id="eight">С главы 08</button><button id="six">С главы 06</button><button id="startover"'),
        ("if(Array.isArray(saved)){", """function shortcut(k){return [{k,flags:k==='shirt'?{entry:'unknown'}:k==='bag'?{pizza:'unknown',entry:'unknown'}:{stone:'unknown'}}]}
if(['shirt','bag','snail','roll'].includes(saved?.origin) && Array.isArray(saved.steps)){
 trail=shortcut(saved.origin); saved=saved.steps
}
if(Array.isArray(saved)){"""),
        ("function checkpoint(){write('.read',trail.slice(1).map(a=>a.sec===undefined?a.by:{id:a.by,sec:a.sec}))}", """function checkpoint(){
 const steps=trail.slice(1).map(a=>a.by);
 write('.read',trail[0].k!=='start'?{origin:trail[0].k,steps}:steps)
}"""),
        ("const played=trail.length>1,", "const played=trail.length>1||trail[0].k!=='start',"),
        ("$('startover').hidden=!played;", "$('twelve').hidden=$('ten').hidden=$('eight').hidden=$('six').hidden=played;$('startover').hidden=!played;"),
        ("$('begin').onclick=draw;", "$('twelve').onclick=()=>{trail=shortcut('shirt');draw()};$('ten').onclick=()=>{trail=shortcut('bag');draw()};$('six').onclick=()=>{trail=shortcut('roll');draw()};$('eight').onclick=()=>{trail=shortcut('snail');draw()};$('begin').onclick=draw;"),
        ("$('restart').hidden=trail.length===1;", "$('restart').hidden=trail.length===1&&trail[0].k==='start';"),
    ]
    for old,new in changes:
        assert old in template,old
        template=template.replace(old,new)
    template = shots.html(template,story.G,story.C,story.S)
    data={'book':{i:[s['title'],s['when']] for i,s in story.S.items() if int(i)<=13},'cards':{}}
    for k,item in story.C.items():
        if int(item['scene'])<=13:
            choices=[] if k=='rentlast' else story.G[k]['choices']
            data['cards'][k]=[item['scene'],item['lines'],choices]
    assert all(e['to'] in data['cards'] for a in data['cards'].values() for e in a[2])
    assert [k for k,v in data['cards'].items() if not v[2]]==['rentlast']
    html = template.replace('___SCRIPT_DATA___',story.js(data).replace('</','<\\/'))
    with out.open('x',encoding='utf8',newline='\n') as f:
        f.write(html)
    print(out.name,len(data['cards']),'cards',out.stat().st_size,'bytes')
