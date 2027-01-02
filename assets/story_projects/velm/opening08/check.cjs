// Pass the locally built HTML. Bootstrap the same simulated DOM as the full reader.
const path=require('node:path');
const src= require('node:fs').readFileSync(path.resolve(process.argv[3]||__dirname+'/..','check_reader.cjs'),'utf8');
const env=src.slice(0,src.indexOf('const photos='));
const {boot,book,media,assert}=new Function('require',env+'\nreturn {boot,book,media,assert}')(require);
const {cards,book:parts}=JSON.parse(book),seen=new Set(),decisions=new Set(),clicked=new Set();
assert.equal(Object.keys(parts).length,7);
let plans=JSON.parse(media).plans;
function paths(start){
 let n=0,lo=Infinity,hi=0;
 function walk(k,f,len){
  const [ch,lines,edges]=cards[k];assert.ok(ch<=7 && lines.length);
  assert.equal(!!plans[k],ch<=5);
  len+=lines.map(x=>x[1]).join(' ').split(/\s+/).length;
  const opts=edges.filter(e=>Object.entries(e.if||{}).every(([x,y])=>f[x]===y))
  if(!opts.length){assert.equal(k,'letterend');n++;lo=Math.min(len,lo);hi=Math.max(len,hi);return}
  if(opts.length>1)decisions.add(k);
  for(const e of opts)walk(e.to,{...f,...e.set},len);
 }
 walk(start,{},0);
 console.log(start,n,'paths',lo,hi,'words');
}
paths('start');paths('roll');
for(let x=0;x<11;x++){
 const direct=x>=3,m={'velm.opening.7.read':'["test"]'};
 let r=boot(m),hist=[];
 r.nodes[direct?'six':'begin'].click();
 assert.equal(r.here().k,direct?'roll':'start');
 if(direct){r=boot(m);r.nodes.begin.click();assert.equal(r.here().k,'roll');assert.ok(r.nodes.back.disabled)}
 while(hist.length<=Object.keys(cards).length){
   let k=r.here().k,n=r.nodes,opts=r.options();
   hist.push(k);seen.add(k);assert.ok(n.words.children.length);assert.equal(n.pane.hidden,+cards[k][0]>5);
   if(!opts.length){assert.equal(k,'letterend');assert.ok(!n.end.hidden&&n.next.hidden);r.key("Enter");assert.equal(r.here().k,k);break}
   if(opts.length>1){
    const i=direct ? (x-3)>>['doorway','without','earpiece'].indexOf(k)&1 : x%opts.length;
    clicked.add(k+':'+opts[i].id);n.opts.children[i].click();
   }else if(k==='empty'){r.key(' ');assert.equal(r.here().k,k);r.key('Enter');assert.equal(r.here().k,'roll')}
   else n.next.click();
   if(['roll','whale','earpiece','dadcar'].includes(k)){let prev=r.here().k;r=boot(m);r.nodes.begin.click();assert.equal(r.here().k,prev)}
 }
 assert.equal(hist.at(-1),'letterend');
 for(const [a,b] of [['spot','fuzz'],['nose','pink'],['scrub','erasecomment'],['ache','soft'],['stillhurts','lunch'],['skipvoice','saidlate'],['privateear','saidall']])assert.equal(hist.includes(a),hist.includes(b));
 assert.equal(m['velm.opening.7.read'],'["test"]');
 r.nodes.rewind.click();assert.equal(r.here().k,'earpiece');
 r.nodes.prefs.click();r.nodes.restart.click();r.nodes.yes.click();assert.equal(r.here().k,'start');
}
const noSave=boot({},true);noSave.nodes.six.click();assert.equal(noSave.here().k,'roll');assert.equal(noSave.enabled(),false);
assert.equal(seen.size,Object.keys(cards).length);assert.equal(clicked.size,[...decisions].reduce((n,k)=>n+cards[k][2].length,0));
console.log('PASS',seen.size,'cards',decisions.size,'choices',clicked.size,'options')
