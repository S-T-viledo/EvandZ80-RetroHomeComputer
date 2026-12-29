const scene=new T.Scene()
scene.fog=new T.FogExp2(0xc2e6fc,.0052)
scene.add(new T.HemisphereLight(0xfff9ec,0x97b1d1,1.84))
const sunlight=new T.DirectionalLight(0xffefd3,2.18)
sunlight.position.set(-54,87,45);scene.add(sunlight)
const boxG=new T.BoxGeometry(), coneG=new T.ConeGeometry(.5,1,7),rockG=new T.DodecahedronGeometry(.5,0)
const trunkG=new T.CylinderGeometry(.36,.5,1,7)
const matte=new T.MeshLambertMaterial(), flat=new T.MeshBasicMaterial()
const stamp=new T.Object3D(),batches=new Map()
let seed=52781,chunk=0
function rnd(){seed=seed*16807%2147483647;return seed/2147483647}
function pick(arr){return arr[Math.floor(rnd()*arr.length)]}
function put(pos,w,h,d,color,geo=boxG,rotation=null,mat=matte){
 stamp.position.copy(pos);stamp.scale.set(w,h,d)
 stamp.quaternion.identity()
 if(rotation)stamp.quaternion.copy(rotation)
 stamp.updateMatrix()
 const key=chunk+geo.uuid+mat.uuid
 if(!batches.has(key))batches.set(key,{geo,mat,items:[]})
 batches.get(key).items.push([stamp.matrix.clone(),new T.Color(color)])
}
function local(s,x,y,z,w,h,d,c,geo=boxG,mat=matte){
 put(s.at(x,y,z),w,h,d,c,geo,s.q,mat)
}
function texture(w,h,paint){
 const c=document.createElement('canvas');c.width=w;c.height=h
 paint(c.getContext('2d'),w,h)
 const tex=new T.CanvasTexture(c);tex.colorSpace=T.SRGBColorSpace;tex.anisotropy=4
 return tex
}
function sign(s,x,y,z,w,h,label,bg='#102741',fg='#ffffff'){
 const tex=texture(1024,128,c=>{
  c.fillStyle=bg;c.fillRect(0,0,1024,128)
  c.fillStyle=fg;c.font='italic 1000 88px Arial';c.textAlign='center'
  c.fillText(label,512,96,955)
 })
 const mesh=new T.Mesh(new T.PlaneGeometry(w,h),new T.MeshBasicMaterial({map:tex,side:T.DoubleSide}))
 mesh.position.copy(s.at(x,y,z));mesh.quaternion.copy(s.q);scene.add(mesh)
}
const onBridge=d=>d>=1330&&d<1590
const roadCenters=[]
function terrain(){
 const pts=[],colors=[],indices=[]
 const segments=940
 let prev
 function row(i){
  const d=i/segments*lengthM,s=sample(d)
  roadCenters.push(s.p)
  const coast=d<200||d>lengthM-150
  const city=d<163||d>lengthM-110||(d>860&&d<1170)
  const at=(x,h)=>s.at(x,h),profile=[]
  const rise=(side,t)=>city?-.2:Math.sin(d*.041+side)*t*.25+Math.sin(d*.016)*t*.28
  for(const side of [-1,1]){
   const beach=coast&&side<0
   const points=[[0,0],[7.5,0],[8.35,.02],[9.4,-.04],[14,-.15],[22,beach?-9:rise(side,12)],[36,beach?-18:rise(side,22)],[52,beach?-23:rise(side,32)-10],[62,-58]]
   const part=points.map(([x,h])=>at(side*x,onBridge(d)&&x>=14?-30:h))
   if(side<0)profile.push(...part.reverse());else profile.push(...part.slice(1))
  }
  return profile
 }
 for(let i=0;i<=segments;i++){
  const next=row(i)
  if(prev)for(let j=0;j<16;j++){
   const k=j<8?7-j:j-8
   const color=new T.Color([0x394653,i%4<2?0xe64237:0xfff9dd,0xa8a8a0,0x72af50,0x71ae4f,0x639843,0x5e943e,0x646d50][k])
   if(k>=3)color.multiplyScalar(.86+rnd()*.2)
   const n=pts.length/3
   for(const v of [prev[j],prev[j+1],next[j],next[j+1]]){
    pts.push(v.x,v.y,v.z);colors.push(color.r,color.g,color.b)
   }
   indices.push(n,n+1,n+2,n+1,n+3,n+2)
  }
  prev=next
 }
 const geo=new T.BufferGeometry()
 geo.setAttribute('position',new T.Float32BufferAttribute(pts,3))
 geo.setAttribute('color',new T.Float32BufferAttribute(colors,3))
 geo.setIndex(indices);geo.computeVertexNormals()
 scene.add(new T.Mesh(geo,new T.MeshLambertMaterial({vertexColors:true,side:T.DoubleSide,flatShading:true})))
}
terrain()
put(new V(150,-1,0),2400,1,2400,0x139acb)
for(let i=0;i<100;i++){
 const a=i*tau/100,base=285+rnd()*150,h=70+110*rnd(),w=105+rnd()*95
 const dx=Math.cos(a),dz=Math.sin(a)
 // Keep the entire cone base beyond every road segment, including camera clearance.
 let outer=0
 for(const p of roadCenters)outer=Math.max(outer,(p.x-165)*dx+p.z*dz)
 const d=Math.max(base,outer+24+Math.hypot(w*dx,128*dz)/2)
 const pos=new V(165+dx*d,h*.37-12,dz*d)
 put(pos,w,h,128,pick([0x547b84,0x506d86,0x397272]),coneG)
 if(h>128)put(pos.clone().add(new V(0,h*.365,0)),31,h*.29,37,0xe5eff7,coneG)
}
for(let i=0;i<64;i++){
 const x=rnd()*900-280,z=rnd()*900-450,y=rnd()*54+62
 for(let k=0;k<4;k++)put(new V(x+k*10,y+rnd()*3,z+rnd()*8),22,6+rnd()*8,16,0xfffaf3,rockG,null,flat)
}
function tree(p,size,pine){
 put(p.clone().add(new V(0,1.35*size,0)),.42*size,3.7*size,.42*size,0x6b472e,trunkG)
 if(pine){
  for(let k=0;k<3;k++)put(p.clone().add(new V(0,(2.5+k*1.27)*size,0)),(3.9-.69*k)*size,3.7*size,(3.9-.69*k)*size,[0x135c47,0x16764c,0x299047][k],coneG)
 }else{
  put(p.clone().add(new V(0,3.9*size,0)),4.5*size,4.8*size,4.6*size,pick([0x58a92d,0x258048,0x8bbc29]),rockG)
  put(p.clone().add(new V(1.3*size,3*size,0)),2.9*size,3.4*size,3*size,0x469433,rockG)
 }
}
const facade=texture(256,512,c=>{
 c.fillStyle='#fffbec';c.fillRect(0,0,256,512)
 for(let y=12;y<510;y+=51)for(let x=8;x<256;x+=50){
  c.fillStyle=pick(['#345d78','#6197b0','#224364']);c.fillRect(x,y,36,31)
  c.fillStyle='#91c7dd';c.fillRect(x,y+6,36,4)
  c.fillStyle='#ccc5ba';c.fillRect(x-2,y+31,40,4)
 }
})
const wall=new T.MeshLambertMaterial({map:facade})
function tower(p,h){
 const w=10+rnd()*9
 put(p.clone().add(new V(0,h/2-2,0)),w,h,w,pick([0xf5edda,0xbedce6,0xf8c79f,0xaccee0]),boxG,null,wall)
 put(p.clone().add(new V(0,h-1.7,0)),w+.4,.7,w+.4,0xe7e4d9)
 put(p.clone().add(new V(0,h-1,0)),w*.55,2,w*.5,0x748995)
}
function person(s,x,z){
 const skin=pick([0xffcc99,0xb8724b,0xe7a673]),shirt=pick([0xff3354,0x165cea,0xffd423,0xf2f6ff,0x19b899])
 const base=x>0?-1:1
 for(const off of [-.13,.13]){
  local(s,x,.32,z+off,.2,.78,.18,0x1b2d50)
  local(s,x+base*.04,.02,z+off,.29,.13,.2,0xeeeef1)
 }
 local(s,x,.99,z,.34,.65,.49,shirt)
 local(s,x,1.5,z,.33,.39,.34,skin)
 local(s,x,1.71,z,.37,.12,.36,pick([0x422617,shirt,0x2d2533]))
 for(const side of [-1,1]){
  const up=rnd()>.42
  local(s,x,up?1.41:1.04,z+side*.32,.18,.52,.16,shirt)
  local(s,x+base*.03,up?1.76:.73,z+side*.32,.15,.23,.15,skin)
 }
}
for(let i=0;i<460;i++){
 const d=i*lengthM/460,s=sample(d),t=lengthM/460
 chunk=1+Math.floor(d/140)
 for(const side of [-1,1]){
  local(s,7.24*side,.035,0,.14,.025,t+.08,0xffffff)
  if(i%2===0)local(s,2.48*side,.035,0,.12,.022,3.4,0xe7eced)
  local(s,9.27*side,.56,0,.23,.49,t*1.22,0xb3bdc5)
  local(s,9.27*side,.85,0,.25,.1,t*1.22,0xf4f8ff)
  local(s,9.27*side,.34,0,.2,.86,.2,0x424954)
  if(i%3===0)local(s,9.1*side,.68,0,.07,.18,.82,0xe43f35)
  const coast=onBridge(d)||side<0&&(d<200||d>lengthM-150)
  const city=d<163||d>lengthM-110||(d>860&&d<1170)
  if(!coast){
   if(city&&i%6===1)tower(s.at(side*29,-.25),11+rnd()*31)
   if(city&&i%9===1)tower(s.at(side*49,-3),25+rnd()*37)
   if(!city&&i%3===0)tree(s.at(side*17,-1),1.3+rnd(),true)
   if(!city&&i%2===0)put(s.at(side*(20+rnd()*12),-3),12,7+rnd()*15,14,pick([0x879177,0x70866e,0x657372]),rockG)
  }
  if(onBridge(d))continue
  if(i%4===2)tree(s.at(12.7*side,-.35),.91+rnd()*.6,!city)
  if((i%19<3||d<50||i>454)&&i%4!==2){
   for(let n=0;n<4;n++)person(s,(10.1+rnd()*.65)*side,n*.86-1.5)
  }
  if(i%17===2||d<47&&i%4===0){
   local(s,9.65*side,2.55,0,.104,5.1,.104,0x4e5761)
   local(s,9.65*side,3.77,0,.72,2.7,.13,side>0?0x006dff:0xf3243c)
   local(s,9.65*side,4.4,0,.74,.26,.15,0xffffff)
  }
  if(Math.abs(s.h)>.013&&Math.sign(s.h)===-side&&i%3===0){
   local(s,side*9.35,1.6,0,1.7,1.3,.15,0x1a202c)
   for(const a of [-1,1]){
    const q=s.q.clone().multiply(new T.Quaternion().setFromAxisAngle(new V(0,0,1),side*a*.69))
    put(s.at(side*9.35,1.6+a*.21,-.1),.89,.24,.08,0xffce14,boxG,q)
   }
  }
 }
}
function gantry(d,label){
 const s=sample(d)
 for(const k of [-1,1]){
  local(s,k*8.57,3.28,0,.62,6.56,1.12,0x192235)
  local(s,k*8.57,3.3,-.59,.25,6.56,.05,k>0?0x2473ff:0xff2c3a)
 }
 local(s,0,6.44,0,17.76,2.18,1.24,0x112442)
 sign(s,0,6.47,-.64,16.4,2,label)
 for(const k of [-1,1])for(let a=0;a<3;a++)for(let b=0;b<3;b++){
  local(s,k*(7.14+a*.49),5.94+b*.49,-.68,.49,.49,.02,(a+b)%2?0x12162a:0xffffff)
 }
}
gantry(35,'RIVIERA   GP');gantry(625,'ALPINE   PASS');gantry(1220,'SUNSET   BAY')
for(let i=0;i<24;i++)for(let j=0;j<3;j++)local(sample(0),(i-11.5)*.62,.042,-j*.57,.62,.023,.57,(i+j)%2?0xffffff:0x161b2b)
for(let row=0;row<4;row++)for(const k of [-1,1]){
 const s=sample(row*8.8),x=(row%2?3.7:2.55)*k
 local(s,x,.046,2.52,2.94,.02,.14,0xffebae)
 for(const a of [-1,1])local(s,x+a*1.44,.04,1.8,.1,.02,1.43,0xffffff)
}
for(let i=0;i<35;i++){
 const x=-55-rnd()*140,z=155-rnd()*400
 put(new V(x,.05,z),3.4,1,9,0xfaf7ec)
 put(new V(x,4,z),.15,8,.15,0xffffff)
 put(new V(x+.9,4,z),2,7,2,i%3?0xe9f6ff:0xffaf1c,coneG)
}
// Two cable-stayed spans. Anchors follow the bend of the deck.
function cable(a,b){
 const delta=b.clone().sub(a)
 const q=new T.Quaternion().setFromUnitVectors(new V(0,1,0),delta.clone().normalize())
 put(a.clone().lerp(b,.5),.105,delta.length(),.105,0xfff7d6,boxG,q)
}
for(const d of [1390,1519]){
 const s=sample(d)
 for(const k of [-1,1]){
  local(s,k*11,6,0,2,42,2.65,0xde4126)
  local(s,k*11,26,0,2.15,1,2.83,0xffe8bc)
  local(s,k*11,28,0,.39,2,.39,0xd03931)
  for(let n=1;n<=9;n++)for(const direction of [-1,1]){
   cable(s.at(k*11,24-n*.8),sample(d+direction*n*4.8).at(k*10.3,.34))
  }
 }
 local(s,0,15,0,22,2,2.32,0xe24324)
 local(s,0,23,0,22,1.4,2.32,0xe24324)
 sign(s,0,15,-1.18,14.3,1.78,'RIVIERA  /  BAY','#c63521')
}
for(let i=0;i<35;i++){
 const x=-75+rnd()*290,z=280+rnd()*100
 put(new V(x,.04,z),3.5,1.8,11,0xffffff)
 put(new V(x,7,z),.2,14,.2,0x374865)
 put(new V(x+1.4,7,z),4.9,12,2.8,i%3?0xfffcee:0xff8240,coneG)
}
for(const {geo,mat,items} of batches.values()){
 const mesh=new T.InstancedMesh(geo,mat,items.length)
 items.forEach(([matrix,color],i)=>{mesh.setMatrixAt(i,matrix);mesh.setColorAt(i,color)})
 mesh.computeBoundingSphere();scene.add(mesh)
}
batches.clear()
