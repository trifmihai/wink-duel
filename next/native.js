// Only does something inside the iPhone app (see ios/). There the app itself runs the camera, finds the lights, switches
// and dims the flash, draws the bodycam picture behind this page and vibrates. The rules, circles and sounds stay here.
const App=(()=>{
  const h=window.webkit?.messageHandlers;if(!window.WINK_APP||!h?.wink)return null;
  const call=(k,o={})=>h.wink.postMessage({k,...o}),quiet=(k,o)=>void call(k,o).catch(()=>{});
  let off=1e12,onframe=null,level=+(localStorage.level||.35);
  document.documentElement.classList.add('app');
  // One camera picture. pts: when it was taken, sent: when the app passed it on, both on the app's clock. b: x, y, area, big for each light.
  window.WINK_FRAME=(pts,sent,b)=>{
    off=Math.min(off+.002,performance.now()-sent);const lights=[];
    for(let i=0;i<b.length;i+=4)lights.push({x:b[i],y:b[i+1],area:b[i+2],big:!!b[i+3]});
    onframe?.(pts+off,lights);
  };
  return{
    W:360,H:640,
    async camera(){const c=await call('camera',{level});off=1e12;return c},
    track:{get readyState(){return 'live'},getCapabilities:()=>({torch:true}),getSettings:()=>({frameRate:60}),applyConstraints:c=>call('torch',{on:!!(c.torch??c.advanced?.[0]?.torch)}),stop(){onframe=null;quiet('stop')}},
    frames(f){onframe=f},
    view(o){h.winkView.postMessage(o)},
    haptic(kind){quiet('haptic',{kind})},
    red(on){quiet('red',{on})},
    get level(){return level},set level(v){level=v;localStorage.level=v;quiet('level',{level:v})},
  };
})();
