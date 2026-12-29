// Metres, seconds, +distance along the route. Each tile is 6 m long.
const lengthM=1080, sector=360, lane=3.4, radius=.76
const gaps=[10,23,39,54,68,81,94,107,115,129,140,151,164,174]
const boosts=[2,18,34,48,62,76,90,103,122,136,147,160,170]
const blocks=[[6,-1],[15,0],[28,-1],[43,-1],[50,0],[65,1],[73,0],[85,1],[102,-1],[111,0],[125,-1],[137,0],[144,1],[159,1],[172,-1]]
const narrow=[[17,22,1],[29,34,1],[44,48,1],[70,75,-1],[86,91,-1],[96,102,1],[109,114,1],[131,136,-1],[142,147,-1],[153,159,-1],[166,172,1]]
const bridges=[[30,33,1],[87,90,-1],[97,100,1],[132,135,-1],[154,158,-1],[167,170,1]]
function road(d){
 const i=Math.floor(d/6)
 if(gaps.includes(i))return 0
 const bridge=bridges.find(([a,b])=>i>=a&&i<b)
 if(bridge)return bridge[2]===1?4:1
 const edge=narrow.find(([a,b])=>i>=a&&i<b)
 return edge?(edge[2]===1?6:3):7
}
function solid(x,d){
 const k=Math.floor(x/lane+1.5)
 return k>=0&&k<3&&!!(road(d)&(1<<k))
}
const makeBall=(d=0)=>({d,x:0,y:0,v:0,vx:0,vy:0,boost:0,grace:.09,buffer:0,ground:true})
function simulate(p,keys,dt){
 const steer=Number(keys.has('ArrowRight'))-Number(keys.has('ArrowLeft'))
 p.vx+=(steer*9-p.vx)*(1-Math.exp(-(p.ground?12:6)*dt))
 p.x+=p.vx*dt
 p.boost=Math.max(0,p.boost-dt)
 const target=keys.has('ArrowDown')?12:p.boost?31:keys.has('ArrowUp')?26:19
 p.v+=(target-p.v)*(1-Math.exp(-3.6*dt))
 if(p.buffer>0&&p.grace>0){
  p.vy=10.8;p.ground=false;p.buffer=p.grace=0
 }
 p.buffer-=dt
 p.d+=p.v*dt
 const oldY=p.y
 p.vy-=28*dt;p.y+=p.vy*dt
 p.ground=p.vy<=0&&oldY>=0&&p.y<=0&&solid(p.x,p.d)
 if(p.ground){
  p.y=p.vy=0;p.grace=.09
  if(boosts.includes(Math.floor(p.d/6))&&Math.abs(p.x)<lane/2)p.boost=1.1
 }else p.grace-=dt
 const hit=blocks.some(([i,k])=>Math.abs(p.d-(i*6+3))<1.45&&Math.abs(p.x-k*lane)<1.73&&p.y<1.32)
 if(hit)return 'hit'
 if(p.y< -5)return 'fall'
 if(p.d>=lengthM&&p.ground)return 'win'
 return ''
}
if(typeof module!=='undefined')module.exports={simulate,makeBall,solid,gaps,blocks,lengthM,bridges}



