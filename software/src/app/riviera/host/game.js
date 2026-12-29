const $=id=>document.getElementById(id)
const gl=new T.WebGLRenderer({antialias:true,alpha:true})
document.body.prepend(gl.domElement)
gl.setScissorTest(true)
const cameras=[0,1].map(()=>new T.PerspectiveCamera(61,1,.16,520))
const ui=['p1','p2'].map((id,i)=>{
 const el=$(id),controls=i?['↑','↓','←','→']:['W','S','A','D']
 el.innerHTML='<div class="id"><b>P'+(i+1)+'</b><span class="position"></span></div>'+
  '<div class="stats"><small>圈数</small><span class="lap"></span></div>'+
  '<div class="dash"><span class="speed">0</span> <small>KM/H</small><div class="gauge"><div></div></div><span class="timer"></span></div>'+
  '<div class="guide">'+controls.map(v=>'<kbd>'+v+'</kbd>').join('')+'</div><div class="finished" hidden></div>'
 return Object.fromEntries(['position','lap','speed','gauge div','timer','guide','finished'].map(k=>[k,el.querySelector('.'+k)]))
})
const keys=new Set(),cars=grid(),models=cars.map(c=>makeCar(c.i))
let mode='ready',elapsed=0,delay=0,acc=0,prev=0,prior='run'
function resize(){
 gl.setPixelRatio(Math.min(1.6,devicePixelRatio))
 gl.setSize(innerWidth,innerHeight)
 for(const cam of cameras){
  cam.aspect=innerWidth/(2*innerHeight)
  cam.updateProjectionMatrix()
 }
}
resize();addEventListener('resize',resize)
const map=$('map').getContext('2d')
function minimap(){
 map.clearRect(0,0,310,276)
 const xy=p=>[155+(p.x-170)*.48,138+p.z*.46]
 map.lineJoin='round';map.beginPath()
 for(let i=0;i<=200;i++)map.lineTo(...xy(curve.getPointAt(i/200)))
 map.closePath()
 map.lineWidth=22;map.strokeStyle='#0a1738cd';map.stroke()
 map.lineWidth=7;map.strokeStyle='#d6e8f8';map.stroke()
 for(let i=7;i>=0;i--){
  const c=cars[i]
  if(c.time)continue
  const [x,y]=xy(curve.getPointAt(wrap(c.d)/lengthM))
  map.beginPath();map.arc(x,y,i<2?10:4,0,tau)
  map.fillStyle=i===0?'#ff3037':i===1?'#147eff':'#43546d';map.fill()
  if(i<2){map.lineWidth=3;map.strokeStyle='white';map.stroke()}
 }
}
function setMode(m){
 mode=m
 $('launch').hidden=!['ready','pause','end'].includes(m)
 $('launch').textContent=m==='end'?'空格键　再赛一场':m==='pause'?'继续比赛':'空格键　开始比赛'
 $('message').textContent=m==='pause'?'比赛暂停':''
 $('map').hidden=!['run','count'].includes(m)
 for(const u of ui)u.guide.hidden=m!=='ready'
}
function start(){
 if(mode==='pause'){setMode(prior);return}
 if(mode!=='ready'&&mode!=='end')return
 cars.splice(0,cars.length,...grid());elapsed=acc=0;delay=3
 setMode('count')
}
function pauseRace(){
 if(mode==='pause'){start();return}
 if(mode==='count'||mode==='run'){prior=mode;keys.clear();setMode('pause')}
}
$('launch').onclick=start
addEventListener('keydown',e=>{
 if(e.code.startsWith('Arrow')||e.code==='Space')e.preventDefault()
 keys.add(e.code)
 if(e.repeat)return
 if(e.code==='Space'||e.code==='Enter')start()
 if(e.code==='KeyP'||e.code==='Escape')pauseRace()
 if(e.code==='KeyR'){setMode('ready');start()}
})
addEventListener('keyup',e=>keys.delete(e.code))
addEventListener('blur',()=>{keys.clear();if(mode==='run'||mode==='count')pauseRace()})
function update(dt){
 if(mode==='count'){
  delay-=dt
  $('message').textContent=Math.ceil(delay)
  if(delay<=0)setMode('run')
 }else if(mode==='run'){
  elapsed+=dt
  $('message').textContent=elapsed<.82?'GO!':''
  step(cars,keys,dt,elapsed)
  if(cars[0].time&&cars[1].time)setMode('end')
 }
}
function formatted(t){
 const cs=Math.round(t*100)
 return Math.floor(cs/6000)+':'+((cs%6000)/100).toFixed(2).padStart(5,'0')
}
function render(now){
 const dt=Math.min(.08,(now-prev)/1000)
 prev=now;acc+=dt
 while(acc>=1/120){update(1/120);acc-=1/120}
 for(const c of cars)updateCar(c,models[c.i],mode==='run'?dt:0)
 if(!$('map').hidden)minimap()
 for(let i=0;i<2;i++){
  const c=cars[i],cam=cameras[i],u=ui[i],s=sample(c.d)
  const running=mode==='run'||mode==='count'||mode==='pause'
  u.position.textContent=running?c.rank+' / 8':(i?'蓝队':'红队')
  u.lap.textContent=c.lap+' / '+laps
  u.speed.textContent=Math.round(c.v*3.6)
  u['gauge div'].style.width=(100*c.v/55)+'%'
  u.timer.textContent=formatted(c.time||elapsed)
  u.finished.hidden=!c.time
  if(c.time)u.finished.innerHTML=(mode==='end'&&c.time<cars[1-i].time?'双人对决胜出':'已冲线')+' · 第 '+c.rank+' 名<br><small>'+formatted(c.time)+'</small>'
  const shake=c.impact*Math.sin(120*elapsed)*.38
  cam.position.copy(s.at(c.x*.88+shake,3.6+shake,-7.65))
  const target=sample(c.d+10)
  cam.up.copy(s.up)
  cam.lookAt(target.at(c.x*.65,.02))
  cam.fov=59+c.v*.11;cam.updateProjectionMatrix()
  const half=Math.floor(innerWidth*.5),w=i?innerWidth-half:half
  gl.setScissor(i*half,0,w,innerHeight);gl.setViewport(i*half,0,w,innerHeight)
  // Do not let a pursuing car between the camera and the player
  // obscure the player's own car during overtakes.
  for(const other of cars){
   const behind=wrap(c.d-other.d)
   const obscures=other!==c&&behind>1.9&&behind<9&&Math.abs(other.x-c.x)<2.3
   models[other.i].root.visible=!other.time&&!obscures
  }
  gl.render(scene,cam)
 }
 requestAnimationFrame(render)
}
requestAnimationFrame(render)
