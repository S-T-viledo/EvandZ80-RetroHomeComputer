// Icons: https://github.com/lobehub/lobe-icons (MIT, see icons/LICENSE)
const models=[
 ['Qwen3 0.6B','0.6B','qwen','7956dc'],
 ['Llama 4 Scout','Scout','meta','217ae8'],
 ['Claude Haiku 4.5','Haiku 4.5','claude','d7704e'],
 ['Gemini 2.5 Flash','2.5 Flash','gemini','139eaf'],
 ['DeepSeek R1','R1','deepseek','394ccb'],
 ['Grok 4','Grok 4','grok','59667c'],
 ['Claude Sonnet 4.5','Sonnet 4.5','claude','ce4269'],
 ['GPT-5','GPT-5','openai','129977'],
 ['Gemini 3 Pro','3 Pro','gemini','a642cb'],
 ['GPT-5.6 Sol','GPT-5.6 Sol','openai','ca8623'],
 ['GPT-6.3 Astra','GPT-6.3 Astra','openai','f04b36']
]
const radii=[17,23,30,38,47,57,68,80,94,109,126]
const W=432,H=720,line=114
function ball(v,x,y){
 return {v,x,y,r:radii[v],vx:0,vy:0,age:0,over:0}
}
function step(balls,merge){
 for(const a of balls){
  a.age++
  a.vy+=.105
  a.vx*=.997
  a.x+=a.vx
  a.y+=a.vy
 }
 // Resolve contacts repeatedly so a stack supports its own weight.
 for(let pass=0;pass<8;pass++){
  for(let i=0;i<balls.length;i++){
   const a=balls[i]
   for(let j=i+1;j<balls.length;j++){
    const b=balls[j],dx=b.x-a.x,dy=b.y-a.y
    const dist=Math.hypot(dx,dy),depth=a.r+b.r-dist
    if(depth<0)continue
    if(a.v===b.v&&a.v<10){
     const c=ball(a.v+1,(a.x+b.x)/2,(a.y+b.y)/2)
     c.vx=(a.vx+b.vx)*.35
     c.vy=-1.2
     balls.splice(j,1)
     balls[i]=c
     merge(c)
     break
    }
    const x=dist?dx/dist:1,y=dist?dy/dist:0
    const f=b.r*b.r/(a.r*a.r+b.r*b.r)
    a.x-=x*depth*f
    a.y-=y*depth*f
    b.x+=x*depth*(1-f)
    b.y+=y*depth*(1-f)
    const impulse=1.14*Math.max(0,(a.vx-b.vx)*x+(a.vy-b.vy)*y)
    a.vx-=x*impulse*f
    a.vy-=y*impulse*f
    b.vx+=x*impulse*(1-f)
    b.vy+=y*impulse*(1-f)
   }
  }
  for(const a of balls){
   if(a.x<a.r||a.x>W-a.r){
    a.x=Math.max(a.r,Math.min(W-a.r,a.x))
    a.vx*=-.28
   }
   if(a.y>H-a.r){
    a.y=H-a.r
    a.vy=-Math.abs(a.vy)*.18
    a.vx*=.96
   }
  }
 }
 for(const a of balls)a.over=a.age>90&&a.y-a.r<line?a.over+1:0
 return balls.some(a=>a.over>120)
}
if(typeof document==='undefined')module.exports={ball,step}
else{
 const canvas=document.querySelector('canvas'),ctx=canvas.getContext('2d')
 ctx.scale(2,2)
 const $=id=>document.getElementById(id),modal=document.querySelector('dialog')
 const icons=models.map(([name,label,id,color])=>{
  const img=new Image(256,256)
  img.src='icons/'+id+'.svg'
  $('list').insertAdjacentHTML('beforeend','<div class="row"><i style="background:#'+color+'"><img src="'+img.src+'"></i>'+name+'</div>')
  return img
 })
 let balls,current,next,aim,score,cool,won,fx,record=0
 try{record=Number(localStorage.astraBest)||0}catch{}
 function reset(demo=false){
  balls=demo?[[6,57,663],[3,150,682],[5,245,663],[4,385,673],[2,126,600],[1,335,600],[0,178,608],[2,38,525]].map(args=>ball(...args)):[]
  for(let i=0;i<300&&demo;i++)step(balls,()=>{})
  score=cool=0
  current=2
  next=0
  aim=216
  won=false
  fx=[]
  modal.close()
 }
 function pause(msg,end=false){
  modal.querySelector('h2').textContent=msg
  $('resume').hidden=end
  modal.oncancel=e=>{if(end)e.preventDefault()}
  modal.showModal()
 }
 $('reset').onclick=()=>pause('重新开始？')
 $('pause').onclick=()=>pause('已暂停')
 $('resume').onclick=()=>modal.close()
 $('again').onclick=()=>reset()
 function clamp(){
  const r=radii[current]
  aim=Math.max(r,Math.min(W-r,aim))
 }
 function drop(){
  if(cool||modal.open)return
  balls.push(ball(current,aim,55))
  current=next
  next=Math.floor(Math.random()*4)
  clamp()
  cool=55
 }
 function point(e){
  const rect=canvas.getBoundingClientRect()
  aim=(e.clientX-rect.left-4)*W/canvas.clientWidth
  clamp()
 }
 canvas.onpointermove=point
 canvas.onpointerdown=e=>{canvas.setPointerCapture(e.pointerId);point(e)}
 canvas.onpointerup=e=>{if(e.button===0){point(e);drop()}}
 window.onkeydown=e=>{
  if(modal.open)return
  if(e.key==='ArrowLeft'||e.key==='ArrowRight'){
   aim+=e.key==='ArrowLeft'?-12:12
   clamp()
  }else if(e.code==='Space'){e.preventDefault();if(!e.repeat)drop()}
 }
 function circle(x,y,r,color){
  ctx.beginPath()
  ctx.arc(x,y,r,0,2*Math.PI)
  ctx.fillStyle=color
  ctx.fill()
 }
 function label(str,x,y,size,color='#fff',stroke='#693510'){
  ctx.font='900 '+size+'px Arial, Microsoft YaHei'
  ctx.textAlign='center'
  ctx.lineJoin='round'
  ctx.lineWidth=size*.13
  ctx.strokeStyle=stroke
  ctx.strokeText(str,x,y)
  ctx.fillStyle=color
  ctx.fillText(str,x,y)
 }
 function drawBall({x,y,v,r,age=100}){
  const color='#'+models[v][3]
  r*=1+.09*Math.sin(Math.PI*Math.min(age/22,1))
  circle(x,y,r,color)
  const light=ctx.createRadialGradient(x-r*.27,y-r*.37,0,x,y,r)
  light.addColorStop(0,'#ffffff46')
  light.addColorStop(.8,'#ffffff00')
  light.addColorStop(1,'#27050048')
  circle(x,y,r,light)
  ctx.strokeStyle='#45231288'
  ctx.lineWidth=2
  ctx.stroke()
  const s=r*1.21
  ctx.filter='brightness(0) invert(1)'
  if(icons[v].naturalWidth)ctx.drawImage(icons[v],x-s/2,y-s/2-(r>=36?r*.14:0),s,s)
  ctx.filter='none'
  if(r>=36)label(models[v][1],x,y+r*.7,r*.235,'white','#0004')
 }
 function paint(){
  ctx.clearRect(0,0,W,H)
  ctx.fillStyle='#fff2bf'
  ctx.fillRect(0,0,W,line)
  const danger=balls.some(a=>a.over)
  ctx.setLineDash([23,14])
  ctx.strokeStyle='#eb5035'
  ctx.lineWidth=danger?7:4
  ctx.beginPath();ctx.moveTo(0,line);ctx.lineTo(W,line);ctx.stroke()
  ctx.setLineDash([])
  const sx=!cool&&aim<115?175:60,nx=!cool&&aim>295?245:380
  label(score,sx,54,34,'#ffdc43')
  label('最高 '+record,sx,80,14,'#894715','#ffefba')
  drawBall({x:nx,y:44,r:21,v:next})
  label('下一个',nx,87,14,'#894715','#ffefba')
  if(!cool){
   let bottom=H
   for(const a of balls){
    const d=a.r+radii[current]
    if(Math.abs(a.x-aim)<d)bottom=Math.min(bottom,a.y-Math.sqrt(d*d-(a.x-aim)**2))
   }
   for(let y=128;y<bottom;y+=15)circle(aim,y,2,'#98552160')
   drawBall({x:aim,y:55,v:current,r:radii[current]})
  }
  balls.forEach(drawBall)
  for(const p of fx){
   ctx.globalAlpha=p.t/70
   label('+'+p.score,p.x,p.y+p.t-70,23,'#ffea69')
  }
  ctx.globalAlpha=1
 }
 function merge(a){
  const value=2**a.v
  score+=value
  fx.push({x:a.x,y:a.y-a.r,t:70,score:value})
  record=Math.max(record,score)
  try{localStorage.astraBest=record}catch{}
  if(a.v===10&&!won){won=true;pause('已合成 GPT-6.3 Astra！')}
 }
 let last=0,acc=0
 function frame(now){
  acc+=Math.min(now-last,60)
  last=now
  while(acc>=1000/120){
   acc-=1000/120
   if(modal.open)continue
   if(cool)cool--
   fx=fx.filter(p=>--p.t>0)
   if(step(balls,merge)&&!modal.open)pause('游戏结束 · '+score+' 分',true)
  }
  paint()
  requestAnimationFrame(frame)
 }
 reset(true)
 requestAnimationFrame(frame)
}

