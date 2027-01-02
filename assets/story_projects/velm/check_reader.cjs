// Проверка обработчиков собранного HTML с минимальными подменами DOM. Node 18+.
// Запускать только со своим локальным результатом сборки.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const html=fs.readFileSync(process.argv[2]||__dirname+'/Velm.html','utf8');
const media=html.split('id="media" type="application/json">')[1].split('</script>')[0];
const book=html.split('id="data" type="application/json">')[1].split('</script>')[0];
const script=html.split('<script>')[1].split('</script>')[0];
const ids=[...html.matchAll(/ id="([^"]+)"/g)].map(m=>m[1]);
assert.equal(new Set(ids).size,ids.length);
let clock=0;
function boot(memory,blocked=false){
 class E{
  constructor(tag='DIV'){this.tagName=tag;this.children=[];this.style={setProperty(){}};this.classList={toggle(){}};this.firstChild={};this.hidden=false;this.open=false;this.textContent=''}
  append(...e){this.children.push(...e)}
  replaceChildren(...e){this.children=[...e]}
  addEventListener(name,fn){this["on"+name]=fn}
  close(){this.open=false;this.onclose?.()}
  showModal(){this.open=true}
  blur(){}
  click(){if(!this.disabled&&!this.hidden)this.onclick()}
 }
 const nodes=Object.fromEntries(ids.map(i=>[i,new E()]));
 nodes.data.textContent=book;nodes.media.textContent=media;
 const doc={getElementById:i=>{assert.ok(nodes[i],i);return nodes[i]},documentElement:new E(),createElement:t=>new E(t),createTextNode:t=>t,activeElement:new E(),addEventListener:(name,f)=>doc[name]=f};
 const store={getItem:k=>{if(blocked)throw Error('disabled');return memory[k]??null},setItem:(k,v)=>{if(blocked)throw Error('disabled');memory[k]=v}};
 const context={performance:{now:()=>clock},window:{scrollTo(){},matchMedia:()=>({matches:true}),innerHeight:900},innerHeight:900,scrollY:0,document:doc,HTMLElement:E,localStorage:store};
 doc.documentElement.scrollHeight=900;
 vm.runInNewContext(script+'\nthis.test={here,options,move:go,trail,enabled:()=>allowed};',context);
 return {...context.test,nodes,hidden:flag=>{doc.hidden=flag;doc.visibilitychange()},key:key=>doc.keydown({key,preventDefault(){}})}
}
const photos=JSON.parse(media).wide;
for(const k of ['jump','till']){
 const bytes=Buffer.from(photos[k].split(',')[1],'base64');
 assert.equal(bytes.readUInt32BE(16),1672);assert.equal(bytes.readUInt32BE(20),941)
}
const seen=new Set(),paths=new Set(),decisions=new Set(),words=[];
let count=0;
function run(choices,target) {
 let mem={},r=boot(mem);
 r.nodes.begin.click();const hist=[];
 while(true){
  let key=r.here().k,n=r.nodes,opts=r.options();
  if(key==='silentwalk'){
   clock+=10000;r.hidden(true);clock+=65000;r.hidden(false);
   clock+=20000;n.prefs.click();clock+=5000;n.close.click();clock+=10000
  }
  if(key==='elapsed'){
   assert.equal(r.here().sec,40);
   assert.equal(n.words.children[1].children[1].textContent,'40 секунд.');
   r=boot(mem);n=r.nodes;n.begin.click();assert.equal(r.here().sec,40);
   n.back.click();assert.equal(r.here().k,'silentwalk');
   clock+=2000;n.next.click();assert.equal(r.here().sec,2);
   assert.equal(n.words.children[1].children[1].textContent,'2 секунды.');
  }
  if(photos[key]){
   assert.equal(n.sheet.src,photos[key]);assert.equal(n.pane.className,'wide');assert.equal(n.sheet.style.top,'0')
  }else if(!n.pane.hidden){assert.ok(!n.pane.className.includes('wide'),key)}
  seen.add(key);hist.push(key);assert.ok(n.words.children.length,key);
  if(!opts.length){assert.equal(key,'show');assert.ok(!n.end.hidden);break}
  if(key==='empty'){assert.equal(n.kicker.hidden,false);r.key(' ');assert.equal(r.here().k,key);assert.equal(n.next.textContent,'Глава 06');if(count%2===0)r.key('Enter');else n.next.click();assert.equal(r.here().k,'roll')}
  else if(opts.length===1){assert.equal(n.next.hidden,false);n.next.click()}
  else{
   assert.equal(opts.length,n.opts.children.length);
   const id=choices[key]||opts[0].id;
   const ix=opts.findIndex(e=>e.id===id);
   decisions.add(key+':'+id);
   assert.ok(ix>=0,id);n.opts.children[ix].click();
  }
  if(hist.length===107||hist.length===197){
   const cur=r.here().k;r=boot(mem);r.nodes.begin.click();assert.equal(r.here().k,cur)
  }
  assert.ok(hist.length<450)
 }
 assert.equal(hist.includes('playvoice'),hist.includes('outside')&&hist.includes('yeseyes'));
 assert.equal(hist.includes('saylive'),!hist.includes('outside')&&hist.includes('yeseyes'));
 assert.equal(hist.includes('tellsky'),hist.includes('outside')&&hist.includes('sky'));
 assert.equal(hist.includes('letfelix'),!hist.includes('outside')&&hist.includes('sky'));
 assert.equal(hist.includes('elapsed'),hist.includes('fortylong'));
 assert.equal(hist.includes('redlight'),hist.includes('still'));
 assert.ok(hist.includes('palm')!==hist.includes('lampcheck'));
 assert.ok(hist.includes('pencilcase')!==hist.includes('flipdeck'));
 if(target)assert.ok(hist.includes('cut'+target));
 const e=hist.find(k=>/^cut(drive|coat|family|phone)$/.test(k));assert.ok(e);paths.add(e);
 assert.equal(hist.includes('bath'),hist.includes('eveningida'));
 assert.equal(hist.includes('duet'),!hist.includes('tired'));
 assert.equal(hist.includes('pocket'),hist.includes('repaired'));
 assert.equal(hist.includes('borrow'),hist.includes('repaired'));
 assert.equal(hist.includes('measure'),hist.includes('trust'));
 assert.equal(hist.includes('practice'),hist.includes('yeseyes'));
 assert.equal(hist.includes('quiettake'),hist.includes('lastframe'));
 assert.equal(hist.includes('invitecoffee'),hist.includes('outside'));
 assert.equal(hist.includes('record'),hist.includes('still')||hist.includes('neighbour'));
 assert.equal(hist.includes('cutphone'),hist.includes('outside'));
 assert.equal(hist.includes('cutcoat'),hist.includes('lastframe'));
 assert.equal(hist.includes('request'),hist.includes('grand')&&!hist.includes('cutphone'));
 assert.ok(hist.includes('nextweek')!==hist.includes('nextdays'));
 assert.ok(hist.includes('held')!==hist.includes('released'));count++;
}
run({laptop:'tram',firstframe:'trim',shift:'stay',lastsat:'grandma'},'drive');
run({laptop:'tram',firstframe:'finish',lastsat:'grandma'},'coat');
run({mirror:'look',spill:'lie',stairs:'repair',laptop:'book',shift:'out'},'family');
run({mirror:'look',spill:'lie',stairs:'leave',lastsat:'grandma'},'phone');
run({mirror:'look',spill:'lie',stairs:'leave',halves:'pause',lastsat:'ida'},'phone');
run({mirror:'look',spill:'lie',stairs:'leave',onthelanding:'fromsky',forty:'secondslong',lastsat:'grandma'},'phone');
// One complete route per interactive option, including low-frequency alternatives.
const cards=JSON.parse(book).cards,got=new Set(),q=[['start',{},{}]],requests={};
for(let i=0;i<q.length;i++){
 const [k,f,p]=q[i];const h=k+JSON.stringify(f);if(got.has(h))continue;got.add(h);
 const choices=cards[k][2].filter(e=>Object.entries(e.if||{}).every(([x,y])=>f[x]===y));
 for(const e of choices){const n={...p,[k]:e.id};if(choices.length>1)requests[k+':'+e.id]=n;q.push([e.to,{...f,...e.set},n])}
}
for(const [id,p] of Object.entries(requests)){if(!decisions.has(id))run(p)}
assert.equal(decisions.size,Object.keys(requests).length);
assert.equal(seen.size,Object.keys(cards).length);
const memory={};
let r=boot(memory);r.key('Enter');for(let i=0;i<3;i++)r.key('ArrowRight');r.key('2');assert.equal(r.here().k,'nose');
r=boot(memory);r.nodes.begin.click();assert.equal(r.here().k,'nose');r.nodes.rewind.click();assert.equal(r.here().k,'wet');r.key('1');assert.equal(r.here().k,'spot');
r.key('ArrowLeft');assert.equal(r.here().k,'wet');r.nodes.prefs.click();r.nodes.palette.click();r.nodes.bigger.click();
assert.ok(r.nodes.settings.open);r.nodes.restart.click();r.nodes.yes.click();assert.equal(r.here().k,'start');
r=boot({},true);r.nodes.begin.click();for(let i=0;i<3;i++)r.nodes.next.click();assert.equal(r.here().k,'wet');assert.equal(r.enabled(),false);
console.log('PASS unit tests · cards',seen.size,'options',decisions.size,'complete routes',count,'epilogues',paths.size,'+ resume / step / undo / restart / denied storage');
