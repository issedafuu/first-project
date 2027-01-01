"""Вельм. Python 3.9+, только стандартная библиотека."""
from pathlib import Path
import re, json, sys
from collections import Counter, defaultdict
from hashlib import sha256
ROOT=Path(__file__).resolve().parent
TITLE="Мальчик ждёт у кассы"
NAMES=dict(zip("М Ф Ру Ре И Н В".split(),"Мартин Феликс Рут Рената Ида Нора Интервьюер".split()))
ENDINGS=dict(drive="Тут светлее",coat="Полкуртки",family="Семейное",phone="Не вешай трубку")
def js(x):return json.dumps(x,ensure_ascii=False,separators=(',',':'))
def save(p,content):
    p=ROOT/p
    p.parent.mkdir(exist_ok=True,parents=True)
    with p.open('w',encoding='utf-8',newline='\n') as f:f.write(content)
def pair(spec):
    a=spec.split('=')
    assert len(a)==2 and all(re.fullmatch(r'[a-z_]+',v) for v in a),spec
    return a
def edge(line):
    head,_,label=line[1:].partition('|')
    args=head.split()
    manual=line[0]=='?'
    assert bool(label)==manual,line
    tag=args.pop(0) if manual else 'go_'+args[0]
    e=dict(id=tag,to=args.pop(0),label=label.strip() if manual else "Далее")
    while args:
        op=args.pop(0)
        assert op in ['set','if'],line
        key,value=pair(args.pop(0))
        assert key not in e.setdefault(op,{}),line
        e[op][key]=value
    if not manual and 'if' in e:e['id']+='_'+'_'.join(e['if'].values())
    return e
def typography(line):
    if line.startswith('*'):return ('*',line[1:])
    a,b,c=line.partition('. ')
    if b and a in NAMES:return (NAMES[a],c)
    return ('',line)
def plain(lines):
    return '\n'.join((who+'. ' if who and who!='*' else '')+s for who,s in lines)
def load():
    scenes={}; cards={}; raw={}; calls=set(); finished=set()
    for path in sorted((ROOT/'scenes').glob('*.txt')):
        num=path.stem
        raw[num]=path.read_text(encoding="utf-8")
        sc={'blocks':[]}
        scenes[num]=sc
        for n,line in enumerate(raw[num].splitlines(),1):
            line=line.strip()
            if not line: continue
            if line.startswith('# '):
                i,sc['title'],sc['when']=line[2:].split(' | ')
                assert i==num
            elif line.startswith('= '):sc['summary']=line[2:]
            elif line.startswith('~ '):sc['note']=line[2:]
            elif line.startswith(':'):
                key=line[1:]
                assert key not in cards and re.fullmatch('[a-z][a-z0-9_]*',key),(path,n,key)
                card=dict(scene=num,lines=[],edges=[],kind='',row=n)
                cards[key]=card; sc['blocks'].append(key)
            elif line[0] in '>?':
                assert card['lines'] and card['kind'] in ('',line[0]),(key,line)
                card['kind']=line[0]
                e=edge(line)
                assert all(i['id']!=e['id'] for i in card['edges'])
                calls.update(e.get('if',{}));calls.update(e.get('set',{}))
                card['edges'].append(e)
            elif line=='!':
                assert not card['kind']
                card['kind']='!'
                finished.add(key)
            else:
                assert not card['kind'] and sc['blocks'],(path,n)
                card['lines'].append(typography(line))
    assert next(iter(cards))=='start' and finished=={'show'}
    keys=list(cards); idx={k:i for i,k in enumerate(keys)}
    for j,k in enumerate(keys):
        a=cards[k]
        assert a['lines'],k
        if not a['kind']:
            assert j+1<len(keys)
            a['edges']=[dict(id='next',to=keys[j+1],label='Далее')]
        for e in a['edges']:
            assert e['to'] in cards and idx[e['to']]>j,(k,e)
    return scenes,cards,raw,sorted(calls)
S,C,R,V=load()
def live():
    # A branch that cannot be observed again need not multiply editor states.
    read={}
    for k in reversed(C):
        needed=set()
        for e in C[k]['edges']:
            needed.update(e.get('if',{}))
            needed.update(read[e['to']]-e.get('set',{}).keys())
        read[k]=needed
    assert not read['start'],read['start']
    return read
def graph():
    read=live(); g={}
    for k,a in C.items():
        name=S[a['scene']]['title']
        node=dict(title=a['scene']+' · '+name,text=plain(a['lines']))
        if k=='start':node['vars']={key:"string" for key in V}
        for e in a['edges']:
            item=e.copy()
            release=(read[k]|set(e.get('set',{})))-read[e['to']]
            if release:
                item['set']=dict(e.get('set',{}),**{x:'_' for x in sorted(release)})
            node.setdefault('choices',[]).append(item)
        g[k]=node
    return g
G=graph()
def enabled(node,flags):
    return [e for e in node.get('choices',[]) if all(flags.get(x)==v for x,v in e.get('if',{}).items())]
def words(k):
    return len(re.findall(r"[\w]+(?:[‑-]\w+)*",' '.join(l for _,l in C[k]['lines'])))
def probe(g=G):
    # Dynamic programming over DAG. Exact counts, not a random playthrough.
    waiting=defaultdict(Counter)
    waiting['start'][tuple()]=1
    ranges=defaultdict(dict);ranges['start'][()]=(0,0)
    states=trans=0;seen=set();total=Counter();witness={('start',()):[]};targets={};cuts=Counter()
    lows=[]; highs=[]
    for k,node in g.items():
        assert waiting[k],f'недостижимо {k}'
        for f,ways in waiting[k].items():
            states+=1
            lo,hi=ranges[k][f];lo+=words(k);hi+=words(k)
            opts=enabled(node,dict(f))
            assert (len(opts)>=2 if C[k]['kind']=='?' else len(opts)==(k!='show')),(k,f,opts)
            total[k]+=ways
            if k=='show':
                lows.append(lo);highs.append(hi)
            for e in opts:
                trans+=1; q=e['to'];seen.add((k,e['id']))
                flags=dict(f);flags.update(e.get('set',{}));ft=tuple(sorted(flags.items()))
                assert len(e['label'])<=95,(k,e)
                path=witness[k,f]+[e['id']]
                witness.setdefault((q,ft),path)
                targets.setdefault((k,e['id']),path)
                waiting[q][ft]+=ways
                a,b=ranges[q].get(ft,(lo,hi))
                ranges[q][ft]=min(a,lo),max(b,hi)
    assert all((k,e['id']) in seen for k,n in g.items() for e in n.get('choices',[]))
    for variant in ENDINGS:
        cuts[variant]=total['cut'+variant]
    assert sum(cuts.values())==total['show'] and len(cuts)==4
    stats={'scenes':len(S),'cards':len(g),'decisions':sum(a['kind']=='?' for a in C.values()),
           'options':sum(len(a['edges']) for a in C.values() if a['kind']=='?'),
           'words_all':sum(map(words,C)),'words_played':[min(lows),max(highs)],
           'states':states,'transitions':trans,'paths':total['show'],'epilogues':dict(cuts)}
    return stats,targets
def write_graph():
    import look
    look.install(G)
    # Rows for alternatives, columns for successive cards. Studio supports dragging.
    depth={'start':0}; row=Counter()
    for k,n in G.items():
        d=depth[k]; n['pos']=[d*365, row[d]*310]
        row[d]+=1
        for e in n.get('choices',[]):depth[e['to']]=max(depth.get(e['to'],0),d+1)
    save('studio/story.json',js(G)+'\n')
    save('studio/project.json',js(dict(title=TITLE, version=1))+'\n')
def atlas():
    return '\n'.join(f"{i}  {v['title']}  ·  {v['summary']}" for i,v in S.items())
def write_index():
    save('INDEX.md','# Сцены · авторский указатель со спойлерами\n\n'+'\n\n'.join(
        f"[{i} · {s['title']}](scenes/{i}.txt)  \n{s['summary']}" for i,s in S.items())+'\n')
    rec=defaultdict(list)
    for k,a in C.items():
        for e in a['edges']:
            for op in ('set','if'):
                for x,y in e.get(op,{}).items():
                    rec[x].append(f"{a['scene']} {k} → {e['to']} · {op} {x}={y}")
    save('FLAGS.md','# Переменные и отложенные последствия\n\n'+'\n'.join(
        '## '+v+'\n\n'+'\n'.join('- '+x for x in rec[v])+'\n' for v in V))
def focus(query):
    if query.isdigit():query=query.zfill(2)
    if query in C: query=C[query]['scene']
    if query in V:
        for k,a in C.items():
            for e in a['edges']:
                if query in e.get('if',{}) or query in e.get('set',{}):print(a['scene'],k,js(e))
        return
    if query not in S:
        for i,s in R.items():
            a=''
            for l in s.splitlines():
                if l[:1]==':':a=l[1:]
                if query.casefold() in l.casefold():print(i,a,l[:155])
        return
    s=S[query]
    for i in range(max(int(query)-1,1),min(len(S),int(query)+1)+1):
        a=S[str(i).zfill(2)]
        print(f"{i:02} · {a['title']} — {a['summary']}")
    print('Постановка.',s['note'])
    for k in s['blocks']:
        c=C[k]
        for e in c['edges']:
            dest=C[e['to']]['scene']
            if dest!=query or c['kind']=='?' or 'if' in e:
                print(f"{k} → {dest}/{e['to']}",e['label'] if c['kind']=='?' else '',e.get('if',''),e.get('set',''))
    print('Прочитать только эту сцену: scenes/'+query+'.txt')
def html(out):
    data={'book':{i:[a['title'],a['when']] for i,a in S.items()},
        'cards':{k:[C[k]['scene'],C[k]['lines'],n.get('choices',[])] for k,n in G.items()}}
    tpl=(ROOT/'reader.html.in').read_text(encoding='utf-8')
    assert tpl.count('___SCRIPT_DATA___')==1
    import shots
    tpl=shots.html(tpl,G,C,S)
    save(out,tpl.replace('___SCRIPT_DATA___',js(data).replace('</','<\\/')))
def fingerprint():
    return {str(p.relative_to(ROOT)).replace(chr(92),'/'):sha256(p.read_bytes()).hexdigest()[:16]
            for p in (sorted((ROOT/'scenes').glob('*.txt'))+[ROOT/'story.py',ROOT/'reader.html.in',ROOT/'shots.py',ROOT/'look.py',ROOT/'style/v1/manifest.json',ROOT/'studio/story.json']) if p.exists()}
def diff():
    old=ROOT/'baseline.json'
    if not old.exists():return 'Пока нет контрольной сборки.'
    ref=json.loads(old.read_text(encoding="utf-8"));current=fingerprint()
    changes=[k for k in sorted(set(ref)|set(current)) if ref.get(k)!=current.get(k)]
    return ('После сборки изменены '+', '.join(changes)) if changes else 'Сценарий совпадает с контрольной сборкой.'
def run():
    arg=sys.argv[1:] or ['brief']
    if arg[0]=='brief': print((ROOT/'START.md').read_text(encoding='utf-8'));print(diff())
    elif arg[0]=='list':print(atlas())
    elif arg[0]=='show':print(R[arg[1].zfill(2)])
    elif arg[0] in ('build','check'):
        import look
        look.verified()
        a,_=probe();print(js(a))
        assert a['states']<4096 and a['transitions']<32768
        if arg[0]=='build':
            b=ROOT/'baseline.json'
            if b.exists() and 'studio/story.json' in diff() and '--overwrite' not in arg:
                raise SystemExit('Изменён проект Studio. Сохраните копию и перенесите изменения в главы перед сборкой с --overwrite.')
            out=next((x for x in arg[1:] if x!='--overwrite'),'Velm.html')
            write_graph();write_index();html(out)
            save('baseline.json',js(fingerprint())+'\n')
    else:focus(' '.join(arg))
if __name__=='__main__':run()
