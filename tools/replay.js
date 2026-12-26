// Runs today's flash tracking on recorded clips, with the game's own code. node tools/replay.js <clips folder> <out folder> [--final]
const fs=require('fs'),path=require('path'),{spawn}=require('child_process'),{clips,times,final}=require('./clips.js'),{Tracker}=require('../next/tracker.js');
const [,,DIR,OUT]=process.argv,game=fs.readFileSync(path.join(__dirname,'../next/game.js'),'utf8'),part=(a,b)=>{const i=game.indexOf(a),j=game.indexOf(b,i);if(i<0||j<0)throw Error('game.js changed: '+a);return game.slice(i,j)};
// The turning and room-memory code is cut straight out of game.js, so this can't drift from the real game.
const core=new Function('tracker','cv','poses','rivals','clamp','RAD',part('const dot=(a,b)','// A direction exactly')+part('let posed=null','const others=')+'return{turned,remember}');
const poseCode=part('const a=(e.alpha||0)*RAD','poses.push(pose)').replace('pose={t:now()','return{t:T');const toPose=new Function('e','T','RAD','let pose;'+poseCode),RAD=Math.PI/180;
async function run(c){
  const {t,shift,sure}=times(c),l=c.log,[vw,vh]=l.video,k=360/Math.min(vw,vh),W=Math.round(vw*k),H=Math.round(vh*k),size=W*H*4,tr=new Tracker(),cv={width:W,height:H},poses=[],turn=l.turn.map(([T,alpha,beta,gamma])=>toPose({alpha,beta,gamma},T-l.at,RAD)),delay=l.frames.filter(f=>f[1]).map(f=>f[0]-f[1]).sort((a,b)=>a-b),late=delay[delay.length>>1]??50;
  const opp=l.other?.t0?[{id:'friend',t0:l.other.t0-l.at,per:l.other.per,key:1,self:{t0:l.t0-l.at,per:l.per}}]:[],g=core(tr,cv,poses,()=>opp,(v,a,b)=>Math.min(b,Math.max(a,v)),RAD),rows=[];
  const ff=spawn('ffmpeg',['-v','quiet','-i',c.file,'-vf',`scale=${W}:${H}:flags=bilinear,format=rgba`,'-fps_mode','passthrough','-f','rawvideo','-']);let buf=Buffer.alloc(0),i=0,p=0;
  for await(const d of ff.stdout){buf=Buffer.concat([buf,d]);while(buf.length>=size&&i<t.length){const T=t[i++];while(p<turn.length&&turn[p].t<=T){poses.push(turn[p++]);if(poses.length>40)poses.shift()}
    g.turned(W,H,T-late);tr.frame(buf.subarray(0,size),W,H,T,opp);buf=buf.subarray(size);g.remember(T);
    rows.push([Math.round(T),tr.tracks.filter(k=>k.ok&&T-k.last<450).map(k=>{const q=tr.now(k,T);return{x:+(q.x/W).toFixed(4),y:+(q.y/H).toFixed(4),who:k.who}}),tr.tracks.length])}}
  return{key:c.key,method:'flash',shift:Math.round(shift),sure,lag:tr.lag,flicker:tr.flicker>0?Math.round(tr.flicker):null,rows};
}
(async()=>{fs.mkdirSync(OUT,{recursive:true});for(const c of clips(DIR,{final})){const r=await run(c);fs.writeFileSync(path.join(OUT,c.key+'.flash.json'),JSON.stringify(r));console.log(c.key,r.rows.length,'pictures, circle shown in',Math.round(100*r.rows.filter(x=>x[1].length).length/r.rows.length)+'%, first at',(r.rows.find(x=>x[1].length)?.[0]??NaN),'ms, lag',Math.round(r.lag.friend??NaN))}})();
