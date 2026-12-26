// Contact sheets for marking by hand where the player is. node tools/sheet.js <clips folder> <out folder> [step in ms] [--final]
// Lines are drawn every tenth of the picture. Marks go in <out>/<clip>.label.json: [[ms, "seen"|"half"|"hidden"|"out", x, y, width, height], ...], as parts of the picture.
const {execFileSync}=require('child_process'),path=require('path'),fs=require('fs'),{clips,times,final}=require('./clips.js');
const [,,DIR,OUT,STEP]=process.argv,step=+STEP||500;fs.mkdirSync(OUT,{recursive:true});
for(const c of clips(DIR,{final})){
  const {t}=times(c),want=[];for(let T=0;T<=t.at(-1);T+=step){let b=0;t.forEach((v,i)=>{if(Math.abs(v-T)<Math.abs(t[b]-T))b=i});if(!want.includes(b))want.push(b)}
  const list=want.map(n=>`eq(n\\,${n})`).join('+'),label=want.map((n,i)=>`drawtext=text='${Math.round(t[n])}':x=6:y=4:fontsize=22:fontcolor=yellow:box=1:boxcolor=black:enable='eq(n\\,${i})'`).join(',');
  execFileSync('ffmpeg',['-v','error','-y','-i',c.file,'-vf',`select='${list}',setpts=N/30/TB,scale=300:-2,drawgrid=w=iw/10:h=ih/10:t=1:c=white@.35,${label},tile=6x3:padding=4`,'-fps_mode','passthrough',path.join(OUT,c.key+'.sheet%d.jpg')]);
  console.log(c.key,want.length,'pictures to mark');
}
