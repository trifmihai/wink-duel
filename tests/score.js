// Checks the scoring on a clip with known answers. node tests/score.js
const {score}=require('../tools/score.js'),assert=require('assert');
const L=[[0,'seen',.5,.5,.1,.3],[1000,'seen',.5,.5,.1,.3],[1010,'out',0,0,0,0],[2000,'out',0,0,0,0],[2010,'half',.2,.5,.1,.3],[3000,'half',.2,.5,.1,.3]],rows=[];
for(let t=0;t<3000;t+=100)rows.push([t,t>=300&&t<1000?[{x:.5,y:.5}]:t>=1500&&t<1700?[{x:.9,y:.5}]:t>=2500?[{x:.2,y:.5}]:[]]);
const s=score(rows,L);assert.deepEqual([s.first,s.wrong,s.seen,s.on,s.half,s.halfOn,s.never],[[300,400],2,11,7,9,5,0]);console.log('PASS scoring',JSON.stringify({...s,off:undefined}));
