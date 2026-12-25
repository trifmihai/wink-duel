// Runs inside both simulated iPhones. ROLE is a (starts the duel and shoots) or b (joins with CODE and gets shot).
(async()=>{
  const $=id=>document.getElementById(id),wait=ms=>new Promise(r=>setTimeout(r,ms)),note=t=>window.webkit.messageHandlers.wink.postMessage({k:'note',text:t});
  const until=async(what,f,ms=40000)=>{const t=performance.now();while(performance.now()-t<ms){try{if(f())return Math.round(performance.now()-t)}catch{}await wait(50)}note('FAIL '+what+' '+JSON.stringify({msg:$('msg').textContent,say:$('say').textContent}));throw what};
  addEventListener('error',e=>note('FAIL page error '+e.message+' '+(e.filename||'').split('/').pop()+':'+e.lineno));
  const circle=()=>[...document.querySelectorAll('svg.r.on')].some(e=>e.style.display!=='none'&&/^p/.test(e.dataset.key)),tap=()=>$('game').dispatchEvent(new PointerEvent('pointerdown',{bubbles:true}));
  try{
    await wait(2500);note('READY '+document.fonts.check('12px Mono')+' '+innerWidth+'x'+innerHeight);await wait(2500);
    if(ROLE==='a')$('host').click();else{$('code').value=CODE;$('join').click()}
    await until('lobby',()=>!$('sheet').hidden);if(ROLE==='a'){note('CODE '+$('showcode').textContent);await until('second player joins',()=>!$('go').hidden&&/2 players/.test($('sheettext').textContent),90000);await wait(4000);$('go').click()}
    await until('match starts',()=>$('sheet').hidden&&$('big').hidden,120000);
    note('PASS circle after '+await until('circle',circle)+' ms');note('SHOT playing');await wait(2500);
    if(ROLE==='a'){
      for(let i=0;i<2;i++){await until('circle',circle);tap();await wait(300)}
      const l=__log();note('PASS shots '+JSON.stringify(l.shots.map(s=>[s.result,s.lag])));
      const off=l.torchMs.slice(-12);note('flash ms '+off+' | pictures a second '+l.fps+' | lag '+JSON.stringify(l.tracker.lag));
      await wait(1200);for(let i=0;i<8&&!/out/.test($('say').textContent);i++){await until('circle',circle);tap();await wait(300)}note('PASS knocked the other one out');
    }else{
      await until('hit',()=>document.querySelector('#life b').textContent!=='100');note('PASS hit, life '+document.querySelector('#life b').textContent);note('SHOT hurt');
      await until('out',()=>$('game').classList.contains('dead'));await wait(700);note('PASS out, red screen '+getComputedStyle($('red')).opacity);note('SHOT out');
    }
    await wait(6000);note('DONE');
  }catch(e){note('STOPPED '+e)}
})();
