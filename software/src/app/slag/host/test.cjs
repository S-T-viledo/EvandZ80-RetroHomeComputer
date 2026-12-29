const fs=require('node:fs'),assert=require('node:assert/strict')
const canvas={getContext:()=>({fillRect(){},createImageData:()=>({data:new Uint8Array(480*270*4)})})}
const document={createElement:()=>canvas,querySelector:()=>canvas},window={},requestAnimationFrame=()=>{}
function run(){
 start();keys.add('Space')
 for(let i=0;i<30;i++)update(1/60)
 assert.equal(kills,1);keys.clear()
 function route(tx,ty){
 const queue=[[floor(x),floor(y),[]]],seen=new Set()
 for(const [a,b,path] of queue){
 if(seen.has(a+','+b))continue
 seen.add(a+','+b)
 if(a==tx&&b==ty)return path
 for(let [u,v] of [[1,0],[-1,0],[0,1],[0,-1]])if(!wall(a+u,b+v))queue.push([a+u,b+v,path.concat(Math.atan2(v,u))])
 }
 throw Error('blocked '+tx+','+ty)
 }
 const layouts=new Set()
 for(let n=0;n<50;n++){
   reset();layouts.add(map.join(''))
   for(const o of objs)route(floor(o.x),floor(o.y))
   route(19,2)
 }
 assert.equal(layouts.size,50)
 start()
 // Test navigation separately from combat, on a fresh map.
 for(const o of objs)if(o.k=='e')o.h=0
 keys.add('KeyW')
 for(const goal of [[19,18],[19,2]]){
 for(const dir of route(...goal)){ang=dir;for(let i=0;i<20;i++)update(1/60)}
 assert(key)
 }
 assert.equal(mode,'won');console.log('shoot, path, pickup, exit OK',hp)
 reset();start();for(let i=0;i<2000;i++)update(1/60)
 assert.equal(mode,'lost');start();assert.equal(hp,100)
}
eval(fs.readFileSync(__dirname+'/game.js','utf8')+'\n('+run.toString()+')()')
