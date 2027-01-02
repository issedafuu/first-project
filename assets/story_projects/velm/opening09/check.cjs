// Test the assembled local HTML using the simulated DOM of the Velm reader.
const path=require('node:path');
const src=require('node:fs').readFileSync(path.resolve(process.argv[3]||__dirname+'/..','check_reader.cjs'),'utf8');
const env=src.slice(0,src.indexOf('const photos='));
const {boot,book,media,assert}=new Function('require',env+'\nreturn {boot,book,media,assert}')(require);
const {cards,book:parts}=JSON.parse(book),plans=JSON.parse(media).plans;
const seen=new Set(),decisions=new Set(),clicked=new Set(),directSeen=new Set();
assert.equal(Object.keys(parts).length,9);
const legal=(edges,f)=>edges.filter(e=>Object.entries(e.if||{}).every(([x,y])=>f[x]===y));
function paths(start){
 let n=0,lo=Infinity,hi=0;
 function walk(k,f,len){
  const [ch,lines,edges]=cards[k];assert.ok(ch<=9 && lines.length);
  assert.equal(!!plans[k],ch<=5);
  len+=lines.map(x=>x[1]).join(' ').split(/\s+/).length;
  const opts=legal(edges,f);
  if(!opts.length){assert.equal(k,'sameida');assert.ok(['open','door'].includes(f.entry));n++;lo=Math.min(len,lo);hi=Math.max(len,hi);return}
  if(opts.length>1)decisions.add(k);
  for(const e of opts)walk(e.to,{...f,...e.set},len);
 }
 walk(start,start==='start'?{}:{stone:'unknown'},0);
 console.log(start,n,'paths',lo,hi,'words');
 return n
}
assert.equal(paths('start'),3072*16);
assert.equal(paths('roll'),8*16);
assert.equal(paths('snail'),16);
function run(origin,route,seed){
 const m={'velm.preview.8.read':'["prior"]'};
 let r=boot(m),hist=[];
 r.nodes[{start:'begin',roll:'six',snail:'eight'}[origin]].click();
 assert.equal(r.here().k,origin);
 function resume(){
   const k=r.here().k;
   r=boot(m);assert.ok(r.nodes.eight.hidden&&r.nodes.six.hidden);
   r.nodes.begin.click();assert.equal(r.here().k,k)
 }
 if(origin!=='start'){resume();assert.ok(r.nodes.back.disabled)}
 while(hist.length<=Object.keys(cards).length){
   let k=r.here().k,n=r.nodes,opts=r.options();
   hist.push(k);seen.add(k);assert.ok(n.words.children.length);assert.equal(n.pane.hidden,+cards[k][0]>5);
   if(!opts.length){assert.equal(k,'sameida');assert.ok(!n.end.hidden&&n.next.hidden);r.key("Enter");assert.equal(r.here().k,k);break}
   if(opts.length>1){
    const i=route[k]??seed%opts.length;
    clicked.add(k+':'+opts[i].id);n.opts.children[i].click();
   }else if(k==='empty'){r.key(' ');assert.equal(r.here().k,k);r.key('Enter');assert.equal(r.here().k,'roll')}
   else n.next.click();
   if(['mineral','mirror','letterend','spill'].includes(k))resume()
 }
 assert.equal(hist.at(-1),'sameida');const has=k=>hist.includes(k);
 for(const [a,b] of [['spot','fuzz'],['nose','pink'],['scrub','erasecomment'],['ache','soft'],['stillhurts','lunch'],['skipvoice','saidlate'],['privateear','saidall'],['tankfriend','aquarium'],['measurestone','tank'],['felstone','tankfriend'],['tell','toldhow'],['walk','walkhow'],['gaze','spill'],['deflect','nosignal'],['bite','snailsalt'],['velcro','cucumber']])assert.equal(has(a),has(b),a);
 assert.equal(has('tanknew'),origin!=='start');
 assert.equal(has('signal'),!has('deflect'));
 assert.equal(r.here().flags.entry,has('deflect')?'door':'open');
 assert.equal(r.here().flags.pizza,has('sitpizza')?'stay':'go');
 if(origin==='snail')directSeen.add(hist.join(','));
 assert.equal(m['velm.preview.8.read'],'["prior"]');
 r.nodes.rewind.click();assert.equal(r.here().k,has('gaze')?'spill':'mirror');
 r.nodes.back.click();assert.ok(r.here().k!==hist.at(-1));
 r.nodes.prefs.click();r.nodes.restart.click();r.nodes.yes.click();assert.equal(r.here().k,'start');
}
for(let i=0;i<3;i++)run('start',{mirror:i},i);
for(let i=0;i<2;i++)run('roll',{mirror:i},i);
for(let audition=0;audition<2;audition++)for(let busclock=0;busclock<2;busclock++)
 for(const [mirror,spill] of [[0,0],[1,0],[2,0],[2,1]])run('snail',{audition,busclock,mirror,spill},0);
const blocked=boot({},true);blocked.nodes.eight.click();assert.equal(blocked.here().k,'snail');assert.equal(blocked.enabled(),false);
assert.equal(directSeen.size,16);
assert.equal(seen.size,Object.keys(cards).length);assert.equal(clicked.size,[...decisions].reduce((n,k)=>n+cards[k][2].length,0));
console.log('PASS',seen.size,'cards',decisions.size,'choices',clicked.size,'options')
