// Loads recorded clips from a private folder (never this project): dark-2-A.mp4 with dark-data-A.txt, and so on.
const fs=require('fs'),path=require('path'),{align}=require('../tests/align.js');
// One third of the 20 scenes, chosen before any footage existed: every light and every distance is in it. Only opened once, for the final score.
const LOCKED=['sun-2','sun-4','indoor-1','indoor-5','dusk-3','dark-1','dark-3'];
function clips(dir,{final=false,only}={}){
  const out=[];for(const d of fs.readdirSync(dir).filter(f=>/-data-.*\.(txt|json)$/.test(f)))for(const log of JSON.parse(fs.readFileSync(path.join(dir,d),'utf8')).clips){
    const scene=`${log.light}-${log.clip}`;if(LOCKED.includes(scene)!==final||(only&&!log.key.includes(only)))continue;
    const file=['.mp4','.webm','.mov'].map(e=>path.join(dir,log.key+e)).find(f=>fs.existsSync(f));if(file)out.push({key:log.key,scene,log,file});else console.error('no video for',log.key);
  }
  if(final)fs.appendFileSync(path.join(dir,'FINAL-OPENED.txt'),new Date().toISOString()+' '+process.argv.slice(1).join(' ')+'\n');
  return out.sort((a,b)=>a.key<b.key?-1:1);
}
// Times of every picture, as milliseconds after the clip's start signal.
const times=c=>{const a=align(c.file,c.log);return{...a,t:a.t.map(t=>t-c.log.at)}};
module.exports={clips,times,LOCKED,final:process.argv.includes('--final')};
