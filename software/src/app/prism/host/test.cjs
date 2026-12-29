const {simulate,makeBall,solid,gaps,blocks,lengthM,bridges}=require('./track.js')
const assert=require('node:assert/strict')
function drive(p,keys,controller){
 for(let n=0;n<15000;n++){
  controller(p,n)
  const result=simulate(p,keys,1/120)
  if(result)return [result,p.d]
 }
}
for(const start of [0,360,720]){
 const hazards=[...gaps.map(i=>i*6+3),...blocks.filter(a=>!a[1]).map(([i])=>i*6+3)]
 const keys=new Set()
 const result=drive(makeBall(start),keys,p=>{
  const turn=bridges.find(([a,b])=>p.d>=a*6-15&&p.d<b*6)
  const target=turn?turn[2]*3.4:0
  keys.clear()
  const dx=target-p.x-p.vx*.08
  if(Math.abs(dx)>.1)keys.add(dx>0?'ArrowRight':'ArrowLeft')
  if(p.ground&&hazards.some(d=>d>p.d&&d-p.d<p.v*.38))p.buffer=.14
 })
 console.log(start,result)
 assert.equal(result[0],'win')
}
assert.equal(drive(makeBall(),new Set(),()=>{})[0],'fall')
assert.equal(drive(makeBall(80),new Set(),()=>{})[0],'hit')
assert.equal(drive(makeBall(),new Set(['ArrowLeft']),()=>{})[0],'fall')
