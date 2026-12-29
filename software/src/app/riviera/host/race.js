/* Shared simulation. All distances in metres, forward is local -Z. */
const T=typeof module==='object'?require('./three.min.js'):THREE
const V=T.Vector3, clamp=T.MathUtils.clamp, tau=Math.PI*2
const route=[
 [0,9,0],[0,9,-70],[14,12,-144],[75,23,-202],[166,32,-212],
 [238,39,-265],[308,44,-252],[348,42,-194],[319,36,-134],[238,30,-109],
 [207,23,-55],[263,17,0],[355,11,25],[407,8,88],[386,6,158],
 [305,7,191],[213,10,163],[137,13,198],[73,15,258],[-9,15,247],
 [-65,12,183],[-58,10,111],[-14,9,64]
].map(v=>new V(...v))
const curve=new T.CatmullRomCurve3(route,true)
curve.arcLengthDivisions=5000
const lengthM=curve.getLength(), laps=2, finish=lengthM*laps, width=7.5
const wrap=d=>((d%lengthM)+lengthM)%lengthM
function sample(d){
 const t=wrap(d)/lengthM, p=curve.getPointAt(t), f=curve.getTangentAt(t)
 const r=new V(-f.z,0,f.x).normalize()
 const h=curve.getTangentAt(wrap(d+6)/lengthM).sub(curve.getTangentAt(wrap(d-6)/lengthM)).dot(r)/12
 const up=r.clone().cross(f)
 r.applyAxisAngle(f,clamp(h*4,-.115,.115))
 up.copy(r).cross(f)
 const q=new T.Quaternion().setFromRotationMatrix(new T.Matrix4().makeBasis(r,up,f.clone().negate()))
 return {p,r,f,up,h,q,at:(x,y=0,z=0)=>p.clone().addScaledVector(r,x).addScaledVector(up,y).addScaledVector(f,z)}
}
const bends=Array.from({length:Math.ceil(lengthM)},(_,i)=>sample(i).h)
const bend=d=>bends[Math.floor(wrap(d))]
const paints=[0xf62730,0x1261ed,0xffae05,0x19c59a,0xb448e9,0xffedda,0xf3591e,0x283249]
function grid(){
 return paints.map((color,i)=>{
  const row=i<2?0:Math.ceil((i-1)/2)
  return {i,color,d:row*8.8,x:(i%2?1:-1)*(row%2?3.7:2.55),v:0,vx:0,steer:0,
   time:0,impact:0,braking:false,rank:1,lap:1}
 })
}
function drive(c,throttle,brake,turn,dt){
 const k=bend(c.d), grass=Math.abs(c.x)>width-.7
 c.braking=brake
 const power=throttle?13.8:0
 const drag=1.4+.00435*c.v*c.v+(grass?Math.min(17,c.v*.83):0)
 c.v=clamp(c.v+(power-drag-(brake?28:0))*dt,0,55)
 c.steer+=(turn-c.steer)*(1-Math.exp(-10*dt))
 // Steering assist follows the road tangent. Grip runs out on tight bends.
 const drift=Math.sign(k)*Math.max(0,c.v*c.v*Math.abs(k)-7)*.43
 const desired=c.steer*Math.min(c.v*.64,11.8)-drift
 c.vx+=(desired-c.vx)*(1-Math.exp(-(grass?4:7)*dt))
 c.x+=c.vx*dt
 c.d+=c.v*dt*(1-.038*Math.abs(c.steer))/clamp(1-k*c.x,.78,1.22)
}
function cpu(c,cars,dt){
 let lane=(c.i%2?1:-1)*3.15+Math.sin(c.d*.016+c.i)*.95
 let top=36+(c.i%4)*2.7
 for(let a=0;a<=55;a+=5){
  const k=bend(c.d+a)
  top=Math.min(top,Math.sqrt(13/(Math.abs(k)+.0001)+34*a))
 }
 for(const other of cars){
  if(c===other||other.time)continue
  const gap=other.d-c.d
  if(gap>0&&gap<20&&Math.abs(c.x-other.x)<2.45){
   lane=other.x>0?-3.8:3.8
   if(gap<8)top=Math.min(top,other.v)
  }
 }
 const turn=clamp((lane-c.x)*.26-c.vx*.035+bend(c.d)*6,-1,1)
 drive(c,c.v<top,c.v>top+2,turn,dt)
}
function step(cars,keys,dt,clock){
 const bindings=[['KeyW','KeyS','KeyA','KeyD'],['ArrowUp','ArrowDown','ArrowLeft','ArrowRight']]
 for(const c of cars){
  c.impact=Math.max(0,c.impact-dt)
  if(c.time)continue
  if(c.i<2){
   const [a,b,l,r]=bindings[c.i]
   drive(c,keys.has(a),keys.has(b),+keys.has(r)-keys.has(l),dt)
  }else cpu(c,cars,dt)
  if(c.d>=finish){c.time=clock;c.d=finish;c.v=c.vx=0}
  c.lap=Math.min(laps,1+Math.floor(c.d/lengthM))
 }
 // Resolve overlap on the shorter axis. Cars on different laps can meet.
 for(let i=0;i<cars.length;i++)for(let j=i+1;j<cars.length;j++){
  const a=cars[i],b=cars[j]
  if(a.time||b.time)continue
  const dz=wrap(b.d-a.d+lengthM/2)-lengthM/2,dx=b.x-a.x
  const sx=2.12-Math.abs(dx),sz=4.29-Math.abs(dz)
  if(sx<=0||sz<=0)continue
  if(sx<sz){
   const dir=dx>=0?1:-1
   const force=Math.max(0,(a.vx-b.vx)*dir)*.65
   a.x-=dir*sx*.5;b.x+=dir*sx*.5
   a.vx-=dir*force;b.vx+=dir*force
   if(force>2)a.impact=b.impact=.22
  }else{
   const [rear,front]=dz>0?[a,b]:[b,a]
   const force=Math.max(0,rear.v-front.v)
   rear.d=Math.max(0,rear.d-sz*.66);front.d+=sz*.34
   rear.v-=force*.7;front.v+=force*.36
   if(force>3)a.impact=b.impact=.22
  }
 }
 for(const c of cars){
  if(Math.abs(c.x)>8.04){
   if(Math.abs(c.vx)>2){c.v*=.84;c.impact=.24}
   c.x=clamp(c.x,-8.04,8.04);c.vx=-Math.sign(c.x)*1.6
  }
 }
 const order=[...cars].sort((a,b)=>a.time&&b.time?a.time-b.time:a.time?-1:b.time?1:b.d-a.d||a.i-b.i)
 order.forEach((c,i)=>c.rank=i+1)
}
if(typeof module==='object')module.exports={grid,step,sample,lengthM,finish,bend}
