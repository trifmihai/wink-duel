// Runs the body detectors on recorded clips, in a browser. node tools/detect.js <clips folder> <out folder> <models folder> <tasks-vision package folder> [i/n] [--final]
// Speed here means nothing for an iPhone: the speed check on the recording page measures that.
const fs=require('fs'),path=require('path'),{spawn}=require('child_process'),{chromium}=require('playwright'),{clips,times,final}=require('./clips.js');
const [,,DIR,OUT,MODELS,LIB]=process.argv,part=(process.argv.find(a=>/^\d+\/\d+$/.test(a))||'0/1').split('/').map(Number),EVERY=3;
const M={small:['ObjectDetector','object_detector_efficientdet_lite0_int8_1_efficientdet_lite0.tflite'],finder:['ObjectDetector','object_detector_efficientdet_lite0_float16_1_efficientdet_lite0.tflite'],old:['ObjectDetector','object_detector_ssd_mobilenet_v2_float16_1_ssd_mobilenet_v2.tflite'],body:['PoseLandmarker','pose_landmarker_pose_landmarker_lite_float16_1_pose_landmarker_lite.task']};
(async()=>{
  fs.mkdirSync(OUT,{recursive:true});const b=await chromium.launch(),p=await b.newPage();let pics=[];
  await p.route('**/*',r=>{const u=new URL(r.request().url()).pathname;if(u==='/')return r.fulfill({contentType:'text/html',body:'<!DOCTYPE html>'});if(u.startsWith('/pic/'))return r.fulfill({contentType:'image/jpeg',body:pics[+u.slice(5)]});
    const f=u.startsWith('/lib/')?path.join(LIB,u.slice(5)):path.join(MODELS,u.slice(3));return fs.existsSync(f)?r.fulfill({contentType:/js$/.test(f)?'text/javascript':/wasm$/.test(f)?'application/wasm':'application/octet-stream',body:fs.readFileSync(f)}):r.abort()});
  await p.goto('http://127.0.0.1:8098/');
  await p.evaluate(async M=>{const v=await import('/lib/vision_bundle.mjs'),fs=await v.FilesetResolver.forVisionTasks('/lib/wasm');window.D={};for(const [n,[kind,file]] of Object.entries(M))D[n]=await v[kind].createFromOptions(fs,{baseOptions:{modelAssetPath:'/m/'+file,delegate:'CPU'},runningMode:'IMAGE',...(kind==='ObjectDetector'?{scoreThreshold:.15,maxResults:6,categoryAllowlist:['person']}:{numPoses:3,minPoseDetectionConfidence:.3})})},M);
  const list=clips(DIR,{final}).filter((_,i)=>i%part[1]===part[0]);
  for(const c of list){
    const {t}=times(c),[w,h]=c.log.video,s=w<h?'360:-2':'-2:360',ff=spawn('ffmpeg',['-v','quiet','-i',c.file,'-vf',`select=not(mod(n\\,${EVERY})),scale=${s}`,'-fps_mode','passthrough','-q:v','3','-f','image2pipe','-c:v','mjpeg','-']),parts=[];for await(const d of ff.stdout)parts.push(d);
    const all=Buffer.concat(parts);pics=[];for(let i=0,j;(j=all.indexOf(Buffer.from([255,217]),i))>=0;i=j+2)pics.push(all.subarray(i,j+2));
    const res=await p.evaluate(async([n,names])=>{const out=Object.fromEntries(names.map(k=>[k,[]])),r=v=>+v.toFixed(4);
      for(let i=0;i<n;i++){const m=await createImageBitmap(await (await fetch('/pic/'+i)).blob());for(const k of names){const q=D[k].detect(m);
        out[k].push(q.detections?q.detections.map(d=>({s:r(d.categories[0].score),x:r((d.boundingBox.originX+d.boundingBox.width/2)/m.width),y:r((d.boundingBox.originY+d.boundingBox.height/2)/m.height),w:r(d.boundingBox.width/m.width),h:r(d.boundingBox.height/m.height)})):q.landmarks.map(l=>{const X=l.map(a=>a.x),Y=l.map(a=>a.y),x0=Math.min(...X),x1=Math.max(...X),y0=Math.min(...Y),y1=Math.max(...Y);return{s:1,x:r((x0+x1)/2),y:r((y0+y1)/2),w:r(x1-x0),h:r(y1-y0)}}))}}return out},[pics.length,Object.keys(M)]);
    for(const k in res)fs.writeFileSync(path.join(OUT,`${c.key}.${k}.json`),JSON.stringify({key:c.key,method:k,rows:res[k].map((q,i)=>[Math.round(t[i*EVERY]),q])}));
    console.log(c.key,pics.length,'pictures, person found in',Object.entries(res).map(([k,q])=>`${k} ${Math.round(100*q.filter(d=>d.some(e=>e.s>=.3)).length/q.length)}%`).join(', '));
  }
  await b.close();
})();
