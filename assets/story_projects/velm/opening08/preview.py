"""Build the seven-chapter reading copy in isolation. Python 3.9+."""
import shutil
import sys
import tempfile
from pathlib import Path

draft = Path(__file__).resolve().parent
src = Path(sys.argv[1]).resolve()
out = Path(sys.argv[2]).resolve()
if out.exists():
    raise FileExistsError(out)
opening = draft.parent / 'opening07'
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)/'velm'
    shutil.copytree(src, root, ignore=shutil.ignore_patterns(
        '.godot', '__pycache__', '*.html', 'opening07', 'opening08'))
    for i in range(1,8):
        rel = f'scenes/{i:02d}.txt'
        s = ((opening if i <= 5 else draft)/rel).read_text(encoding='utf8')
        if i in (5,7):
            assert s.endswith('\n!\n')
            s = s[:-2]
        (root/rel).write_text(s,encoding='utf8')
    sys.path.insert(0,str(root))
    import story, shots, look
    look.install(story.G)
    template = (root/'reader.html.in').read_text(encoding='utf8')
    # The chapter shortcut has its own starting point. Never fabricate earlier decisions.
    changes = [
        ('velm.underwater.6','velm.preview.8'),
        ('Пять глав с рисунками и звуком · 25 глав целиком','Главы 01–05 с рисунками и звуком · 06–07 в тексте'),
        ('Вельм 06','Вельм · 08'),
        ('Мальчик ждёт у кассы</title>','Мальчик ждёт у кассы · Главы 01–07</title>'),
        ("k==='show'?100:(Number(nr)-.5)*4","k==='letterend'?100:(Number(nr)-.5)*100/7"),
        ("here().k==='show'?", "here().k==='letterend'?"),
        ('<em>Конец</em>','<em>Конец седьмой главы</em>'),
        ("['wet','spot'", "['wet','poolwindow','spot'"),
        ('<button id="startover"', '<button id="six">С главы 06</button><button id="startover"'),
        ("if(Array.isArray(saved)){", """if(saved?.origin==='roll' && Array.isArray(saved.steps)){
 trail=[{k:'roll',flags:{}}]; saved=saved.steps
}
if(Array.isArray(saved)){"""),
        ("function checkpoint(){write('.read',trail.slice(1).map(a=>a.sec===undefined?a.by:{id:a.by,sec:a.sec}))}", """function checkpoint(){
 const steps=trail.slice(1).map(a=>a.by);
 write('.read',trail[0].k==='roll'?{origin:'roll',steps}:steps)
}"""),
        ("const played=trail.length>1,", "const played=trail.length>1||trail[0].k==='roll',"),
        ("$('startover').hidden=!played;", "$('six').hidden=played;$('startover').hidden=!played;"),
        ("$('begin').onclick=draw;", "$('six').onclick=()=>{trail=[{k:'roll',flags:{}}];draw()};$('begin').onclick=draw;"),
    ]
    for old,new in changes:
        assert old in template,old
        template=template.replace(old,new)
    template = shots.html(template,story.G,story.C,story.S)
    data={'book':{i:[s['title'],s['when']] for i,s in story.S.items() if int(i)<=7},'cards':{}}
    for k,item in story.C.items():
        if int(item['scene'])<=7:
            choices=[] if k=='letterend' else story.G[k]['choices']
            data['cards'][k]=[item['scene'],item['lines'],choices]
    assert all(e['to'] in data['cards'] for a in data['cards'].values() for e in a[2])
    assert [k for k,v in data['cards'].items() if not v[2]]==['letterend']
    html = template.replace('___SCRIPT_DATA___',story.js(data).replace('</','<\\/'))
    with out.open('x',encoding='utf8',newline='\n') as f:
        f.write(html)
    print(out.name,len(data['cards']),'cards',out.stat().st_size,'bytes')
