"""Run inside the opening07 draft. Argument 1 is the Velm 06 project, argument 2 is a new HTML output path."""
import json,shutil,sys,tempfile
from pathlib import Path
src=Path(sys.argv[1]).resolve()
out=Path(sys.argv[2]).resolve()
draft=Path(__file__).parent.resolve()
assert not out.exists()
with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)/'velm'
    shutil.copytree(src,root,ignore=shutil.ignore_patterns('.godot','__pycache__','*.html','opening07'))
    for i in range(1,6):
        rel=f'scenes/{i:02d}.txt'
        s=(draft/rel).read_text(encoding='utf8')
        if i==5:
            assert s.endswith('\n!\n')
            s=s[:-2]
        (root/rel).write_text(s,encoding='utf8')
    sys.path.insert(0,str(root))
    import story,shots,look
    look.install(story.G)
    template=(root/'reader.html.in').read_text(encoding='utf8')
    for a,b in [
        ('velm.underwater.6','velm.opening.7'),
        ('Пять глав с рисунками и звуком · 25 глав целиком','Первые пять глав · рисунки и звук'),
        ('Вельм 06','Вельм · 07'),
        ('Мальчик ждёт у кассы</title>','Мальчик ждёт у кассы · Первые пять глав</title>'),
        ("k==='show'?100:(Number(nr)-.5)*4","k==='empty'?100:(Number(nr)-.5)*20"),
        ("here().k==='show'?", "here().k==='empty'?"),
        ("else if(here().k==='empty'&&e.key==='Enter')go(0);",""),
        ("k==='empty'?'Глава 06':",""),
        ("$('kicker').hidden=k!=='empty'", "$('kicker').hidden=true"),
        ('Конец иллюстрированной части. Для продолжения в текстовом режиме нажмите «Глава 06» или Enter.', ''),
        ('<em>Конец</em>','<em>Конец пятой главы</em>'),
        ("['wet','spot'", "['wet','poolwindow','spot'")]:
        assert a in template,a
        template=template.replace(a,b)
    template=shots.html(template,story.G,story.C,story.S)
    frames=json.loads((root/'demo/frames.json').read_text(encoding='utf8'))
    nodes=json.loads((root/'demo/story.json').read_text(encoding='utf8'))
    data={'book':{i:[s['title'],s['when']] for i,s in story.S.items() if int(i)<=5},
          'cards':{k:[story.C[k]['scene'],story.C[k]['lines'],node.get('choices',[])] for k,node in nodes.items()}}
    assert set(nodes)==set(frames)
    assert [k for k,v in data['cards'].items() if not v[2]]==['empty']
    out.write_text(template.replace('___SCRIPT_DATA___',story.js(data).replace('</','<\\/')),encoding='utf8')
    if len(sys.argv)>3:shutil.copytree(root/'demo',sys.argv[3])
    print(len(nodes),len(data['book']),out.stat().st_size)
