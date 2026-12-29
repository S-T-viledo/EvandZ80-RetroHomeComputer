const assert = require('node:assert/strict')
const {grid,step,finish,bend} = require('./race.js')
const dt = 1/120
let cars = grid()
cars[0].x = -8
for(let i=1;i<=120;i++) step(cars,new Set(['KeyW','KeyD','ArrowUp','ArrowLeft']),dt,i*dt)
assert(cars[0].v>5 && cars[0].x>-8 && cars[1].x<2.55)
const speeds = cars.map(c=>c.v)
step(cars,new Set(['KeyS','ArrowDown']),dt,1+dt)
assert(cars[0].v<speeds[0] && cars[1].v<speeds[1])
cars = grid()
for(let i=1;i<=120*250 && cars.some(c=>!c.time);i++){
 const keys=new Set(['KeyW','ArrowUp'])
 for(const c of cars.slice(0,2)){
  const k=bend(c.d)
  const turn=Math.sign(k)*Math.max(0,c.v*c.v*Math.abs(k)-7)*.43-2*(c.x-(c.i?2:-2))-c.vx*.25
  if(turn>.6) keys.add(c.i?'ArrowRight':'KeyD')
  if(turn<-.6) keys.add(c.i?'ArrowLeft':'KeyA')
 }
 step(cars,keys,dt,i*dt)
}
console.log(cars.map(c=>[c.rank,c.time,c.d]))
assert(cars.every(c=>c.time>0 && c.d===finish && c.lap===2))
assert.equal(new Set(cars.map(c=>c.rank)).size,8)

// Inspect actual mountain instances against the whole circuit, including the return bend.
const fs = require('node:fs')
const source = ['race.js','world.js'].map(file=>fs.readFileSync(__dirname+'/'+file,'utf8')).join('\n')
const {scene,coneG,roadCenters}=require('node:vm').runInNewContext(
 source+'\n;({scene,coneG,roadCenters})',{
  THREE:require('./three.min.js'),
  // Sign textures do not affect geometry.
  document:{createElement:()=>({getContext:()=>new Proxy({},{get:()=>()=>{}})})}
 })
let mountains=0
for(const mesh of scene.children){
 if(mesh.geometry!==coneG)continue
 for(let i=0;i<mesh.count;i++){
  const m=mesh.instanceMatrix.array.subarray(i*16,i*16+16)
  if(m[5]<70)continue
  mountains++
  const distance=Math.hypot(m[12]-165,m[14])
  const ux=(m[12]-165)/distance,uz=m[14]/distance
  const radius=Math.hypot(ux*m[0],uz*m[10])/2
  for(const p of roadCenters){
   const separation=(m[12]-p.x)*ux+(m[14]-p.z)*uz
   assert(separation-radius>23.99)
  }
 }
}
assert.equal(mountains,100)
console.log('Mountain clearance OK:',mountains,'x',roadCenters.length)

