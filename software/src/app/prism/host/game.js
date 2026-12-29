const $=id=>document.getElementById(id), T=THREE
const renderer=new T.WebGLRenderer({alpha:true,antialias:true})
document.body.prepend(renderer.domElement)
const scene=new T.Scene(),cam=new T.PerspectiveCamera(60,1,.1,230)
scene.fog=new T.FogExp2(0x424881,.0085)
function resize(){
 cam.aspect=innerWidth/innerHeight
 renderer.setPixelRatio(Math.min(1.75,devicePixelRatio))
 renderer.setSize(innerWidth,innerHeight)
 cam.updateProjectionMatrix()
}
resize();addEventListener('resize',resize)
scene.add(new T.HemisphereLight(0xf1eeff,0x7a67dd,1.65))
const sun=new T.DirectionalLight(0xfff4e8,2.1)
sun.position.set(-5,9,4);scene.add(sun)
function texture(w,h,fn){
 const c=document.createElement('canvas');c.width=w;c.height=h
 fn(c.getContext('2d'),w,h)
 const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace;t.anisotropy=4
 return t
}
const candy=texture(1024,512,(c,w,h)=>{
 const colors=['#ff195c','#ff761a','#ffdb14','#24ed9b','#00adff','#6234f7','#ff2bb7']
 for(let y=0;y<h;y++){
  const shift=Math.sin((y/h-.5)*Math.PI)*220
  for(let i=-2;i<10;i++){
   const a=i*w/7+shift,b=a+w/7,col=colors[(i+7)%7]
   const g=c.createLinearGradient(a,0,b,0)
   g.addColorStop(0,col);g.addColorStop(.92,col);g.addColorStop(.97,'#fff');g.addColorStop(1,'#fff')
   c.fillStyle=g;c.fillRect(Math.floor(a),y,Math.ceil(b-a)+1,1)
  }
 }
})
const marble=new T.Group()
const skin=new T.Mesh(new T.SphereGeometry(radius,64,48),new T.MeshPhongMaterial({map:candy,shininess:48,specular:0xffffff}))
skin.rotation.set(.25,.7,.35);marble.add(skin);scene.add(marble)
const shadowMap=texture(128,128,c=>{
 const g=c.createRadialGradient(64,64,8,64,64,64)
 g.addColorStop(0,'#050422fa');g.addColorStop(.6,'#080625a0');g.addColorStop(1,'#00000000')
 c.fillStyle=g;c.fillRect(0,0,128,128)
})
const shadow=new T.Mesh(new T.PlaneGeometry(2.5,2.5),new T.MeshBasicMaterial({map:shadowMap,transparent:true,depthWrite:false}))
shadow.rotation.x=-Math.PI/2;scene.add(shadow)
// Bake the deck, light strips and obstacle markings into instanced batches.
const flat=new T.MeshBasicMaterial(),steel=new T.MeshPhongMaterial({shininess:18,specular:0x55618c})
const cube=new T.BoxGeometry(),ring=new T.TorusGeometry(1,.058,8,48,Math.PI)
const batches=new Map(),dummy=new T.Object3D()
function part(x,y,d,w,h,l,color,angle=0,mat=flat,geo=cube){
 dummy.position.set(x,y,-d);dummy.scale.set(w,h,l);dummy.rotation.set(0,angle,0);dummy.updateMatrix()
 const key=mat.uuid+geo.uuid
 if(!batches.has(key))batches.set(key,{mat,geo,items:[]})
 batches.get(key).items.push([dummy.matrix.clone(),new T.Color(color)])
}
for(let i=-3;i<187;i++){
 const d=i*6+3,mask=road(d),section=Math.max(0,Math.floor(i/60))
 const neon=[0x51f4ff,0xff77df,0xa6ff64,0xffd877][section]
 for(let k=-1;k<=1;k++){
  if(!(mask&(1<<(k+1))))continue
  const x=k*lane,fast=k===0&&boosts.includes(i)
  part(x,-.37,d,lane-.045,.68,5.96,0x131737,0,steel)
  const blue=k===0?0x42568e:0x304479
  part(x,-.075,d,lane-.10,.15,5.87,fast?0x038d99:blue+(i%2===0?0x090909:0),0,steel)
  for(const side of [-1,1]){
   const outside=!(mask&(1<<(k+1+side)))
   part(x+side*(lane/2-.115),.009,d,outside?.17:.045,.023,5.86,outside?neon:0xa4bdef)
   if(outside){
    part(x+side*lane/2,-.32,d,.06,.12,5.9,neon)
    part(x+side*(lane/2-.38),.018,d,.07,.025,1.65,0xffffff)
   }
   if(fast)for(let a=-1;a<=1;a++)part(x+side*.63,.04,d+a*1.52,1.56,.045,.33,0xaaffef,-side*.55)
  }
  if(!fast)for(const side of [-1,1]){
   part(x+side*1.36,.014,d-2.47,.15,.02,.22,0x8ea7d9)
   part(x+side*1.36,.014,d+2.47,.15,.02,.22,0x8ea7d9)
  }
  if(!(road(d+6)&(1<<(k+1))))part(x,.03,d+2.8,lane-.2,.04,.22,0xffb92e)
  if(i===180)for(let j=0;j<4;j++)part(x+(j-1.5)*.8,.03,d-2,.8,.04,.8,j%2?0xffffff:0x090928)
 }
 if(i>=0&&i%5===0&&mask===7){
  for(const side of [-1,1]){
   part(side*5.28,.44,d,.21,1.72,.34,0x192145)
   part(side*5.28,1.2,d,.24,.54,.37,neon)
  }
 }
 if(i>0&&(i%20===0||i===4)){
  const col=i%60===0?0xffce4b:neon
  part(0,0,i*6,6.12,6.12,1,0x2a356a,0,steel,ring)
  part(0,0,i*6-.2,5.82,5.82,1,col,0,flat,ring)
  part(0,0,i*6+.2,6.45,6.45,1,col,0,flat,ring)
 }
}
for(const [i,k] of blocks){
 const x=k*lane,d=i*6+3
 part(x,.66,d,2.4,1.32,1.8,0xb61949,0,steel)
 for(const s of [-1,1]){
  part(x+s*1.17,.67,d,.12,1.37,1.86,0xff5566)
  part(x,.66,d+s*.91,2.45,.19,.025,0xffd1be)
 }
 part(x,1.34,d,2.45,.07,1.86,0xff384b)
}
for(const {mat,geo,items} of batches.values()){
 const mesh=new T.InstancedMesh(geo,mat,items.length)
 items.forEach(([m,c],i)=>{mesh.setMatrixAt(i,m);mesh.setColorAt(i,c)})
 scene.add(mesh)
}
const coins=[],gem=new T.OctahedronGeometry(.49)
const gold=new T.MeshPhongMaterial({color:0xffbc1d,emissive:0xb24c00,flatShading:true,shininess:12})
for(let i=0;i<180;i+=4){
 const k=[0,-1,1,0,1,-1][(i/4)%6]
 for(let j=0;j<3;j++){
  const d=i*6+5+j*3
  const x=solid(k*lane,d)?k*lane:solid(0,d)?0:solid(lane,d)?lane:-lane
  if(!solid(x,d)||blocks.some(([b,l])=>l*lane===x&&Math.abs(d-b*6-3)<2))continue
  const m=new T.Mesh(gem,gold);m.position.set(x,1,-d);m.scale.y=1.3
  scene.add(m);coins.push({m,d,taken:false})
 }
}
const keys=new Set(),clock=new T.Clock()
let p=makeBall(),mode='intro',elapsed=0,checkpoint=0,points=0,wait=0,flash=0,age=0,acc=0
function promptMode(value,title,button,tip=''){
 $('prompt').classList.remove('ready')
 mode=value;$('prompt').hidden=value==='run'
 $('title').textContent=title;$('go').textContent=button;$('tip').textContent=tip
 $('pause').textContent=value==='pause'?'▶':'Ⅱ'
 keys.clear()
}
// A single instanced mesh for the two confetti cannons. Reuse it on replay.
const paper=new T.InstancedMesh(new T.BoxGeometry(.105,.235,.016),
 new T.MeshBasicMaterial(),320)
paper.visible=false;paper.frustumCulled=false;scene.add(paper)
const colors=[0xffce47,0x53ffff,0xff488d,0x9b82ff,0xfaffeb,0x71ff87]
const pieces=Array.from({length:paper.count},(_,i)=>{
 paper.setColorAt(i,new T.Color(colors[i%colors.length]))
 return {side:i%2?1:-1,delay:Math.random()*.68,vx:1+Math.random()*5,
  vy:6+Math.random()*7,vz:Math.random()*7-3,spin:5+Math.random()*10}
})
const sky=document.createElement('canvas')
sky.style.pointerEvents='none'
document.querySelector('main').before(sky)
const fx=sky.getContext('2d')
let finishAge=0,finishD=0,finishSpeed=0
const bursts=[]
for(let i=0;i<12;i++){
 const side=i%2?1:-1
 bursts.push({start:.04+i*.36,x:.5+side*(.27+Math.random()*.1),y:.18+Math.random()*.24,
  color:['#ffce54','#54faff','#ff71b9','#bd96ff'][i%4],
  rays:Array.from({length:92},(_,j)=>{
   const a=j*2.4,r=.11+.15*Math.random()
   return [Math.cos(a)*r,Math.sin(a)*r,.7+Math.random()*.65]
  })})
}
function fireworks(t){
 const w=innerWidth,h=innerHeight
 if(sky.width!==w||sky.height!==h){sky.width=w;sky.height=h}
 fx.clearRect(0,0,w,h)
 fx.globalCompositeOperation='lighter'
 for(const b of bursts){
  const u=t-b.start
  if(u<0||u>1.4)continue
  const size=Math.min(h,w*.68),x=b.x*w,y=b.y*h
  const travel=a=>1-Math.exp(-3*a)
  const r=travel(u)*size,tail=travel(Math.max(0,u-.065))*size
  const halo=fx.createRadialGradient(x,y,0,x,y,size*.22)
  halo.addColorStop(0,b.color);halo.addColorStop(1,'transparent')
  fx.fillStyle=halo;fx.globalAlpha=.6*Math.exp(-u*6)
  fx.fillRect(x-size*.22,y-size*.22,size*.44,size*.44)
  fx.lineWidth=1.6;fx.strokeStyle=b.color;fx.fillStyle='#fff6c3'
  for(const [dx,dy,life] of b.rays){
   if(u>=life)continue
   fx.globalAlpha=Math.min(1,2*(life-u))
   const px=x+dx*r,py=y+dy*r+u*u*size*.13
   fx.beginPath();fx.moveTo(x+dx*tail,y+dy*tail+size*.13*Math.max(0,u-.065)**2)
   fx.lineTo(px,py);fx.stroke()
   fx.fillRect(px-1,py-1,2,2)
  }
 }
}
function celebrate(dt){
 finishAge+=dt
 const t=finishAge
 p.v=finishSpeed*Math.exp(-3.2*t)
 if(p.v<.05)p.v=0
 const old=p.d
 p.d=finishD+finishSpeed*(1-Math.exp(-3.2*t))/3.2
 marble.rotateOnWorldAxis(axis.set(-1,0,0),(p.d-old)/radius)
 if(t<4.6){
  for(const [i,c] of pieces.entries()){
   const a=t-c.delay,h=.35+c.vy*a-4.9*a*a
   dummy.position.set(p.x+c.side*(4.9-c.vx*a)+.3*Math.sin(7*a+i),h,-finishD-5+c.vz*a)
   dummy.rotation.set(a*c.spin,i+a*3,a*c.spin*.73)
   dummy.scale.setScalar(a<0||h<0?0:1)
   dummy.updateMatrix();paper.setMatrixAt(i,dummy.matrix)
  }
  paper.instanceMatrix.needsUpdate=true
 }else paper.visible=false
 if(!sky.hidden){
  fireworks(t)
  if(t>5.5)sky.hidden=true
 }
 if(t>.68&&$('prompt').hidden){
  promptMode('win','冲线成功！','再跑一局',elapsed.toFixed(2)+' 秒　 ✦ '+points)
  $('prompt').animate([{opacity:0,transform:'translateY(18px) scale(.88)'},{opacity:1,transform:'none'}],{duration:420,easing:'ease-out'})
 }
}
sky.hidden=true
function reset(){
 paper.visible=false;sky.hidden=true
 checkpoint=elapsed=points=flash=0
 for(const c of coins)c.taken=false
 p=makeBall();marble.quaternion.identity()
 promptMode('run')
}
function action(){
 if(mode==='run')p.buffer=.14
 else if(mode==='pause')promptMode('run')
 else if(mode!=='lost' && (mode!=='win'||finishAge>.68))reset()
}
function pause(){
 if(mode==='run')promptMode('pause','暂停','继续飞驰','按 R 从起点重开')
 else if(mode==='pause')action()
}
$('go').onclick=action;$('pause').onclick=pause
const map={KeyA:'ArrowLeft',KeyD:'ArrowRight',KeyW:'ArrowUp',KeyS:'ArrowDown'}
addEventListener('keydown',e=>{
 const k=map[e.code]||e.code
 if(k.startsWith('Arrow')||k==='Space')e.preventDefault()
 if(e.repeat)return
 if(k==='KeyP'||k==='Escape')pause()
 if(k==='KeyR')reset()
 if(k==='Space'||k==='Enter')action()
 keys.add(k)
})
addEventListener('keyup',e=>keys.delete(map[e.code]||e.code))
addEventListener('blur',()=>{keys.clear();if(mode==='run')pause()})
for(const button of document.querySelectorAll('[data-key]')){
 const k=button.dataset.key
 button.onpointerdown=e=>{button.setPointerCapture(e.pointerId);if(k==='Space')action();else keys.add(k)}
 button.onlostpointercapture=()=>keys.delete(k)
}
function message(s){
 $('flash').textContent=s;flash=1.3
}
const names=['01　流光起点','02　紫星回廊','03　极光终点']
const axis=new T.Vector3()
function tick(dt){
 if(mode==='lost'){
  wait-=dt
  if(wait<=0){p=makeBall(checkpoint);promptMode('run')}
  return
 }
 if(mode!=='run')return
 elapsed+=dt;flash-=dt
 const boost=p.boost
 const result=simulate(p,keys,dt)
 axis.set(-p.v,0,-p.vx)
 marble.rotateOnWorldAxis(axis.normalize(),Math.hypot(p.v,p.vx)*dt/radius)
 for(const [a,b,k] of bridges){
  if(p.d>=a*6-29 && p.d-p.v*dt<a*6-29)message(k===1?'右侧通行　→':'←　左侧通行')
 }
 if(!boost&&p.boost)message('⚡ 加速')
 for(const c of coins){
  if(!c.taken&&Math.abs(p.d-c.d)<.96&&Math.abs(p.x-c.m.position.x)<1.1&&Math.abs(p.y)<1.25){
   c.taken=true;points++
  }
 }
 if(result==='win'){
  flash=p.boost=p.vx=finishAge=0
  finishD=p.d;finishSpeed=p.v;mode='win'
  paper.visible=true;sky.hidden=false
  keys.clear()
 }else if(result){
  flash=0;wait=1;elapsed+=2
  promptMode('lost',result==='hit'?'撞上障碍':'坠入星海','返回检查点…','罚时 +2 秒')
 }else if(p.d>=checkpoint+sector&&checkpoint<2*sector&&p.ground){
  checkpoint+=sector;message('检查点已激活')
 }
}
function render(){
 const dt=Math.min(clock.getDelta(),.08)
 if(mode!=='pause')age+=dt
 acc+=dt
 while(acc>=1/120){tick(1/120);acc-=1/120}
 if(mode==='win')celebrate(dt)
 marble.position.set(p.x,radius+p.y,-p.d)
 shadow.position.set(p.x,.064,-p.d)
 shadow.visible=solid(p.x,p.d)&&p.y>=0
 shadow.material.opacity=.93/(1+p.y*.5)
 const fov=(innerWidth<innerHeight?76:60)+(p.boost>0?6:0)
 cam.fov+=(fov-cam.fov)*(1-Math.exp(-dt*5));cam.updateProjectionMatrix()
 cam.position.set(.72*p.x,4.45+Math.max(0,p.y)*.33,8.2-p.d)
 cam.rotation.set(-.205,0,-p.vx*.004,'YXZ')
 for(const {m,d,taken} of coins){
  m.visible=!taken&&d>p.d-6&&d<p.d+145
  if(m.visible){m.rotation.y=age*2.4+d;m.position.y=1+.11*Math.sin(age*3+d)}
 }
 $('time').textContent=elapsed.toFixed(2)
 $('speed').textContent=Math.round(p.v*3.6)
 $('meters').textContent=Math.min(lengthM,Math.floor(p.d))+' / '+lengthM+' M'
 $('stage').textContent=names[checkpoint/sector]
 $('bar').style.width=Math.min(100,p.d/lengthM*100)+'%'
 $('score').textContent='✦ '+String(points).padStart(2,'0')
 $('flash').hidden=flash<=0
 renderer.render(scene,cam)
 requestAnimationFrame(render)
}
render()
