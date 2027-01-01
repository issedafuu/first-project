"""Первая постановка. Границы планов одни и те же в браузере и Godot."""
from pathlib import Path
import base64,json
BASE=Path(__file__).resolve().parent
SHEETS=['water','flat','kitchen','street']
# Кадр, центр приближения по горизонтали и вертикали, масштаб
PLANS={
'start':(0,.5,.5,1),'cloak':(0,.92,.88,1.44),'brass':(0,.31,.32,1.45),'wet':(0,.85,.7,1.08),
'spot':(1,.85,.56,1.48),'nose':(1,.42,.49,1.38),'deep':(2,.45,.55,1),'wiper':(3,.6,.54,1),'coin':(3,.83,.4,1.31),
'floor':(5,.45,.5,1),'idle':(4,.54,.5,1),'printer':(4,.8,.55,1.18),'noise':(5,.44,.54,1.13),
'mouth':(4,.18,.5,1.2),'glass':(5,.5,.5,1),'tired':(4,.16,.52,1.25),'fish':(4,.5,.6,1),'author':(5,.4,.43,1.12),'post':(4,.82,.92,1.48),'reply':(0,.36,.33,1.25),
'handles':(8,.63,.54,1),'talk':(9,.5,.51,1.05),'crew':(8,.2,.3,1.27),'festival':(9,.59,.37,1.24),'vet':(8,.57,.55,1),
'pant':(6,.5,.54,1),'kitchen':(6,.15,.35,1.32),'pie':(6,.56,.45,1.01),'bread':(6,.84,.48,1.35),'offer':(6,.6,.53,1),'calendar':(6,.14,.4,1.39),'her':(6,.86,.48,1.33),'notebook':(6,.5,.58,1),'mondays':(6,.22,.46,1.15),'snow':(7,.5,.52,1),'jump':(None,.5,.5,1),
'eggs':(10,.5,.5,1),'head':(10,.63,.09,1.21),'draft':(11,.6,.45,1),'reflect':(11,.7,.5,1.2),'fridge':(10,.02,.56,1.33),'plates':(10,.65,.56,1.04),'booking':(11,.5,.5,1),'scroll':(11,.9,.95,1.3),'letter':(3,.36,.7,1.1),'blin':(10,.7,.76,1.35),'net':(10,.5,.56,1),'reply2':(11,.5,.5,1.08),'repost':(11,.45,.34,1.29),'meet':(12,.5,.52,1),
'transfer':(5,.45,.4,1.03),'waiting':(9,.4,.35,1.13),'diver':(12,.54,.1,1.12),'arrive':(12,.27,.68,1.23),'two':(12,.52,.52,1),
'dog':(13,.5,.55,1),'onmat':(13,.8,.88,1.25),'ontile':(13,.2,.9,1.25),'dogcall':(13,.49,.5,1.42),'hands':(12,.7,.68,1.5),'behind':(13,.35,.45,1.05),'hit':(12,.3,.2,1.45),'ice':(14,.14,.42,1.38),'laugh':(14,.5,.5,1),
'pub':(15,.5,.5,1),'till':(None,.5,.5,1),'bill':(15,.43,.55,1),'thomas':(15,.17,.42,1.32),'napkins':(15,.54,.91,1.38),'linden':(12,.15,.87,1.2),'difference':(15,.88,.4,1.25),'sorry':(15,.49,.45,1.01),'taxi':(2,.4,.8,1.18),'float':(15,.53,.45,1),'ring':(5,.44,.45,1.06),'measurestone':(15,.08,.54,1.45),'felstone':(15,.98,.46,1.32),'stone':(15,.47,.45,1),'mitts':(0,.87,.85,1.2),'guard':(15,.85,.43,1.15),'empty':(0,.25,.33,1.23)}
def build(G,C,S):
    assert set(PLANS)<=set(C)
    shots={}; graph={}; key=None
    for k,node in G.items():
        i=C[k]['scene']
        if int(i)>5:break
        if k in PLANS:key=k
        shots[k]=[key,*PLANS[key],i,S[i]['title'],S[i]['when']]
        if shots[k][1] is None:
            shots[k].append(G[key]["shot"]["motion"]["camera"])
        graph[k]=node.copy()
    assert k=='roll' and 'empty' in graph
    graph['empty'].pop('choices')
    save=lambda p,x:(BASE/'demo'/p).write_text(json.dumps(x,ensure_ascii=False,separators=(',',':')),encoding='utf8')
    save('frames.json',shots);save('story.json',graph)
    return shots
def html(tpl,G,C,S):
    def pack(p):return base64.b64encode((BASE/'demo'/p).read_bytes()).decode('ascii')
    media={'plans':build(G,C,S),'art':['data:image/png;base64,'+pack('art/'+s+'.png') for s in SHEETS],
           'wide':{k:'data:image/png;base64,'+pack('art/'+n['shot']['back']) for k,n in G.items() if 'shot' in n},
           'audio':{id:'data:audio/mpeg;base64,'+pack('sound/'+id+'.mp3') for id in ['velm','pool','rain','buzz','cloth']}}
    return tpl.replace('___MEDIA___',json.dumps(media,ensure_ascii=False,separators=(',',':')))
