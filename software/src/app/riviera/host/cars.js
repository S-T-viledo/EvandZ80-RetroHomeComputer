// Faceted sports coupe. Cross sections run from the nose to the rear deck.
const carShadow=texture(128,256,(c,w,h)=>{
 c.fillStyle='#000';c.filter='blur(8px)';c.fillRect(12,14,w-24,h-28)
})
const tire=new T.CylinderGeometry(.392,.392,.327,20)
const hub=new T.CylinderGeometry(.25,.25,.35,12)
const disc=new T.CylinderGeometry(.14,.14,.37,8)
const rubber=new T.MeshLambertMaterial({color:0x111321})
const alloy=new T.MeshPhongMaterial({color:0xb7c3ca,shininess:30})
const carbon=new T.MeshLambertMaterial({color:0x111725})
const glass=new T.MeshPhongMaterial({color:0x153049,shininess:90,specular:0xadcbff})
const trim=new T.MeshBasicMaterial({color:0xfff6dc})
const tail=new T.MeshBasicMaterial({color:0xff3b36})
const brakeLamp=new T.MeshBasicMaterial({color:0xffe4be})
function makeCar(i){
 const root=new T.Group(),body=new T.Group(),wheels=[],lamps=[]
 scene.add(root);root.add(body)
 const paint=new T.MeshPhongMaterial({color:paints[i],shininess:50,specular:0x96938a})
 function add(geo,mat,x,y,z,parent=body){
  const m=new T.Mesh(geo,mat);parent.add(m);m.position.set(x,y,z);return m
 }
 function block(x,y,z,w,h,d,m){
  const b=add(boxG,m,x,y,z);b.scale.set(w,h,d);return b
 }
 function hull(rows,mat){
  const pts=[],idx=[]
  for(const [z,w,b,h,top] of rows){
   for(const [x,y] of [[-w,b],[w,b],[w,b+(h-b)*.54],[top,h],[-top,h],[-w,b+(h-b)*.54]])pts.push(x,y,z)
  }
  for(let r=0;r<rows.length-1;r++)for(let k=0;k<6;k++){
   const a=r*6+k,b=r*6+(k+1)%6
   idx.push(a,b,b+6,a,b+6,a+6)
  }
  const end=(rows.length-1)*6
  for(let k=1;k<5;k++)idx.push(0,k+1,k,end,end+k,end+k+1)
  const g=new T.BufferGeometry()
  g.setAttribute('position',new T.Float32BufferAttribute(pts,3));g.setIndex(idx);g.computeVertexNormals()
  add(g,mat,0,0,0)
 }
 hull([[-2.25,.91,.21,.57,.78],[-1.83,1.04,.19,.78,.88],[-1.22,1.09,.2,.92,.88],
  [-.62,1,.22,.88,.93],[.61,1.01,.22,.9,.91],[1.25,1.12,.19,1.02,.98],
  [1.87,1.11,.19,.96,.94],[2.19,1,.25,.88,.92]],paint)
 hull([[-1.24,.89,.78,.88,.85],[-.47,.86,.8,1.37,.68],[.47,.86,.8,1.4,.69],[1.48,.91,.9,1.02,.84]],glass)
 block(0,1.399,.02,1.38,.065,.99,paint)
 for(const k of [-1,1]){
  block(k*.83,1.162,.967,.115,.115,1.12,paint).rotation.x=.365
  block(k*.976,1.035,-.61,.3,.13,.21,paint)
  block(k*1.031,.212,0,.11,.123,2.38,carbon)
  block(k*.665,.549,-2.206,.5,.11,.105,trim)
  for(const z of [-1.375,1.385]){
   const wheel=new T.Group()
   wheel.position.set(k*.96,.394,z);root.add(wheel);wheels.push(wheel)
   for(const [g,m] of [[tire,rubber],[hub,alloy],[disc,carbon]])add(g,m,0,0,0,wheel).rotation.z=Math.PI/2
  }
 }
 for(const s of [-1,1]){
  block(s*.176,1.436,.02,.19,.009,.974,trim)
  block(s*.176,.971,1.796,.19,.017,.655,trim).rotation.x=.165
 }
 block(0,.658,2.195,1.96,.27,.042,carbon)
 block(0,.27,2.195,1.94,.21,.09,carbon)
 block(0,.205,2.20,2.09,.09,.15,carbon)
 for(const k of [-1,1]){
  for(let j=0;j<3;j++)lamps.push(block(k*(.54+j*.155),.679,2.225,.108,.151,.04,tail))
  block(k*.703,.965,1.972,.07,.36,.13,carbon)
  block(k*1.013,1.14,1.967,.058,.18,.36,carbon)
  for(const v of [.595,.78]){
   const exhaust=add(new T.CylinderGeometry(.082,.082,.16,12),alloy,k*v,.315,2.245)
   exhaust.rotation.x=Math.PI/2
   add(new T.CylinderGeometry(.063,.063,.17,12),carbon,k*v,.315,2.246).rotation.x=Math.PI/2
  }
 }
 block(0,1.165,1.98,2.05,.076,.29,carbon)
 block(0,1.196,1.98,1.965,.022,.278,paint)
 block(0,.897,2.17,1.68,.035,.08,paint)
 const plate=texture(256,64,c=>{
  c.fillStyle='#f0f3ff';c.fillRect(0,0,256,64)
  c.fillStyle='#122345';c.font='1000 italic 48px Arial';c.textAlign='center'
  c.fillText(i<2?'P'+(i+1)+'  •  GP':'GP  0'+(i+1),128,51)
 })
 add(new T.PlaneGeometry(.68,.17),new T.MeshBasicMaterial({map:plate}),0,.44,2.241)
 add(new T.PlaneGeometry(3.12,5.57),new T.MeshBasicMaterial({map:carShadow,transparent:true,opacity:.72,depthWrite:false}),.08,.079,-.05,root).rotation.x=-Math.PI/2
 return {root,body,wheels,lamps}
}
function updateCar(c,car,dt){
 const s=sample(c.d)
 car.root.visible=!c.time
 car.root.position.copy(s.at(c.x,.047))
 car.root.quaternion.copy(s.q)
 car.root.rotateY(-Math.atan2(c.vx,Math.max(c.v,12))*.72)
 car.body.rotation.z=c.steer*.04
 car.body.rotation.x=c.braking&&c.v>1?-.04:0
 for(const w of car.wheels)w.rotation.x-=dt*c.v/.392
 for(const l of car.lamps)l.material=c.braking?brakeLamp:tail
}
