// Exercise decisions and replay in the actual reader code, with check_reader.cjs's minimal DOM.
const path=require('node:path');
const src=require('node:fs').readFileSync(path.resolve(process.argv[3]||__dirname+'/..','check_reader.cjs'),'utf8');
const env=src.slice(0,src.indexOf('const photos='));
const {boot,book,media,assert}=new Function('require',env+'\nreturn {boot,book,media,assert}')(require);
const {cards,book:parts}=JSON.parse(book),plans=JSON.parse(media).plans;
const seen=new Set(),decisions=new Set(),clicked=new Set(),directSeen=new Set();
assert.equal(Object.keys(parts).length,11);
const legal=(edges,f)=>edges.filter(e=>Object.entries(e.if||{}).every(([x,y])=>f[x]===y));
const initial={start:{},roll:{stone:'unknown'},snail:{stone:'unknown'},bag:{entry:'unknown',pizza:'unknown'}};
function paths(start){
 const memo=new Map();
 function walk(k,f){
  const key=k+JSON.stringify(f);
  if(memo.has(key))return memo.get(key);
  const [ch,lines,edges]=cards[k];assert.ok(ch<=11&&lines.length);
  assert.equal(!!plans[k],ch<=5,k);
  const len=lines.map(x=>x[1]).join(' ').split(/\s+/).length;
  const opts=legal(edges,f);
  if(!opts.length){
   assert.equal(k,'anotherwoof');assert.ok(start==='bag'?f.entry==='unknown':['open','door'].includes(f.entry));
   return [1,len,len]
  }
  if(opts.length>1){decisions.add(k);assert.ok(opts.every(e=>e.label!=='Далее'))}
  const children=opts.map(e=>walk(e.to,{...f,...e.set}));
  const row=[children.reduce((n,x)=>n+x[0],0),len+Math.min(...children.map(x=>x[1])),len+Math.max(...children.map(x=>x[2]))];
  memo.set(key,row);return row
 }
 const [n,lo,hi]=walk(start,initial[start]);
 console.log(start,n,'paths',lo,hi,'words');return n
}
assert.equal(paths('start'),49152*8);
assert.equal(paths('roll'),128*8);
assert.equal(paths('snail'),16*8);
assert.equal(paths('bag'),8);
function run(origin,route,seed){
 const m={'velm.preview.9.read':'["prior"]'};
 let r=boot(m),hist=[];
 r.nodes[{start:'begin',roll:'six',snail:'eight',bag:'ten'}[origin]].click();
 assert.equal(r.here().k,origin);
 function resume(){
   const state=JSON.stringify(r.here());
   r=boot(m);assert.ok(r.nodes.ten.hidden&&r.nodes.eight.hidden&&r.nodes.six.hidden);
   r.nodes.begin.click();assert.equal(JSON.stringify(r.here()),state)
 }
 if(origin!=='start'){resume();assert.ok(r.nodes.back.disabled)}
 while(hist.length<=Object.keys(cards).length){
   let k=r.here().k,n=r.nodes,opts=r.options();
   hist.push(k);seen.add(k);assert.ok(n.words.children.length);assert.equal(n.pane.hidden,+cards[k][0]>5);
   if(!opts.length){
     assert.equal(k,'anotherwoof');assert.ok(!n.end.hidden&&n.next.hidden);
     assert.equal(n.progress.style.width,'100%');r.key("Enter");assert.equal(r.here().k,k);break
   }
   if(opts.length>1){
    const i=route[k]??seed%opts.length;
    clicked.add(k+':'+opts[i].id);n.opts.children[i].click();
   }else if(k==='empty'){r.key(' ');assert.equal(r.here().k,k);r.key('Enter');assert.equal(r.here().k,'roll')}
   else n.next.click();
   if(['mineral','mirror','letterend','spill','sandals','boy','unwanted'].includes(k))resume()
 }
 assert.equal(hist.at(-1),'anotherwoof');const has=k=>hist.includes(k);
 for(const [a,b] of [['spot','fuzz'],['nose','pink'],['scrub','erasecomment'],['ache','soft'],['stillhurts','lunch'],['skipvoice','saidlate'],['privateear','saidall'],['tankfriend','aquarium'],['measurestone','tank'],['felstone','tankfriend'],['tell','toldhow'],['walk','walkhow'],['gaze','spill'],['deflect','nosignal'],['bite','snailsalt'],['velcro','cucumber'],['signal','barcough'],['nosignal','barseat'],['sitpizza','sat'],['wrappizza','packed'],['playhorse','soundmart'],['helpfel','soundfel'],['dialmum','missed'],['afterair','fatherbus'],['checkzoo','nobig'],['clinic','privacy']])assert.equal(has(a),has(b),a);
 assert.equal(has('tanknew'),origin==='roll'||origin==='snail');
 assert.equal(has('signal'),origin!=='bag'&&!has('deflect'));
 assert.equal(r.here().flags.entry,origin==='bag'?'unknown':has('deflect')?'door':'open');
 if(origin==='bag')directSeen.add(hist.join(','));
 assert.equal(m['velm.preview.9.read'],'["prior"]');
 resume();r.nodes.rewind.click();assert.equal(r.here().k,'unwanted');
 r.nodes.opts.children[has('clinic')?0:1].click();assert.equal(r.here().k,has('clinic')?'checkzoo':'clinic');
 r.nodes.back.click();assert.equal(r.here().k,'unwanted');
 r.nodes.prefs.click();r.nodes.restart.click();r.nodes.yes.click();assert.equal(r.here().k,'start');
}
for(let i=0;i<3;i++)run('start',{mirror:i},i);
for(let i=0;i<2;i++)run('roll',{mirror:i},i);
for(let audition=0;audition<2;audition++)for(let busclock=0;busclock<2;busclock++)
 for(const [mirror,spill] of [[0,0],[1,0],[2,0],[2,1]])run('snail',{audition,busclock,mirror,spill},audition);
for(let i=0;i<8;i++)run('bag',{sandals:i&1,boy:i>>1&1,unwanted:i>>2},0);
const blocked=boot({},true);blocked.nodes.ten.click();assert.equal(blocked.here().k,'bag');assert.equal(blocked.enabled(),false);
assert.equal(directSeen.size,8);
assert.equal(seen.size,Object.keys(cards).length);
assert.equal(clicked.size,[...decisions].reduce((n,k)=>n+cards[k][2].length,0));
console.log('PASS',seen.size,'cards',decisions.size,'choices',clicked.size,'options')
