// The bodycam picture. Redraws the live camera through a wide, slightly dirty lens: bulging edges, colour fringes,
// blown highlights, crushed shadows, sensor noise, smear when the phone turns, and an exposure that reacts to shots.
const View=(()=>{
  const BULGE=.34, ZOOM=1.27;                // how much straight lines bend, and how much the middle is magnified. Past the edge of the lens it is black.
  const VS='attribute vec2 a;varying vec2 v;void main(){v=a;gl_Position=vec4(a,0.,1.);}';
  const FS=`precision highp float;varying vec2 v;uniform sampler2D cam,glass;uniform vec2 fit,smear,size,sway;uniform float asp,t,expo,dead,glow,haze,low,fall,beat,punch,daze,crack;
  float rnd(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
  float fog(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(rnd(i*.017),rnd((i+vec2(1,0))*.017),f.x),mix(rnd((i+vec2(0,1))*.017),rnd((i+vec2(1,1))*.017),f.x),f.y);}
  vec3 at(vec2 p){return texture2D(cam,.5+p*fit).rgb;}
  void main(){
    vec2 p=vec2(v.x*asp,v.y);float r=dot(p,p);float fa=fall*1.36;vec2 w=mat2(cos(fa),sin(fa),-sin(fa),cos(fa))*p/(1.+.85*fall);vec2 q=w*(1.+${BULGE.toFixed(2)}*r)/${ZOOM.toFixed(2)};
    vec3 k=texture2D(glass,v*.5+.5).rgb;q+=(vec2(k.b,fract(k.b*7.3))-vec2(.502,.665))*step(.02,abs(k.b-.502))*.05*crack;q+=sway;      // broken glass: each splinter shows the room a little shifted
    float m0=pow(pow(abs(v.x),3.)+pow(abs(v.y),3.),1./3.);              // how close to the rim of the lens: 1 at the middle of a side, 1.26 in a corner
    float rim=smoothstep(.55,1.15,m0);vec2 fringe=q*(r*.009+rim*.02);vec3 c=vec3(0.);
    for(int i=0;i<6;i++){float f=float(i)/5.-.5;vec2 s=q*(1.+f*(rim*.085+punch*(.05+.16*r)))+smear*f;          // sharp in the middle, dragged outwards at the edges
      c+=vec3(at(s-fringe).r,at(s).g,at(s+fringe).b);}c/=6.;
    if(daze>.01){vec2 d=vec2(sin(t*1.9),.35*cos(t*1.3))*.05*daze;c=mix(c,(at(q+d)+at(q-d))*.5,.6*min(1.,daze*1.4));}      // seeing double after a hit
    vec2 e=vec2(1.6)/size;vec3 soft=(at(q+vec2(e.x,0.))+at(q-vec2(e.x,0.))+at(q+vec2(0.,e.y))+at(q-vec2(0.,e.y)))*.25;
    c+=(c-soft)*.55*(1.-dead)*(1.-rim);                                         // cheap in-camera sharpening
    c=mix(c,soft,dead*.7);
    c*=expo;
    float l=dot(c,vec3(.3,.59,.11));
    c=mix(vec3(l),c,.46-.4*dead);
    c=min(c*1.16,1.);c=c*c*(3.-2.*c)*.85+c*.15;                                         // darker shadows, harder highlights
    c+=vec3(-.012,.002,.02)*(1.-l)+vec3(.022,.012,-.014)*l;c=mix(c,vec3(l*1.05+.05,l*.42,l*.27),low*.62);             // cool shadows, warm highlights
    c=c*(1.-k.g*.7*crack)+k.r*crack*(.1+.5*l);                                         // cracks catch the light
    c=max(c,vec3(.018,.022,.026));
    float f=fog(p*2.3+vec2(t*.13,-t*.35));c=mix(c,vec3(.52,.5,.47),haze*(.25+.5*f)*smoothstep(1.3,-.9,p.y)*.55);
    float m=length((p-vec2(.1,-.95))*vec2(1.,.8));c+=vec3(1.,.66,.3)*glow*exp(-m*m*3.2);
    float g=rnd(gl_FragCoord.xy*.0131+fract(t*7.13))-.5;c+=g*(.045+.045*(1.-l));
    c*=1.-.5*smoothstep(.34,1.2,r)-(low*.25+beat*.34)*smoothstep(.2,1.,r);
    c*=smoothstep(vec3(1.2,1.165,1.15),vec3(1.11,1.055,1.045),vec3(m0))*(1.-.4*dead);      // red reaches further out than blue, which burns the rim orange
    gl_FragColor=vec4(c,1.);
  }`;
  let gl,cv,u={},tex,glass,scale=1,ok=false,cracks=[];
  function start(canvas){
    cv=canvas;gl=cv.getContext('webgl',{alpha:false,antialias:false,depth:false,powerPreference:'low-power'});if(!gl)return ok=false;
    const pr=gl.createProgram();
    for(const [type,src] of [[gl.VERTEX_SHADER,VS],[gl.FRAGMENT_SHADER,FS]]){const s=gl.createShader(type);gl.shaderSource(s,src);gl.compileShader(s);if(!gl.getShaderParameter(s,gl.COMPILE_STATUS)){console.warn(gl.getShaderInfoLog(s));return ok=false}gl.attachShader(pr,s)}
    gl.linkProgram(pr);if(!gl.getProgramParameter(pr,gl.LINK_STATUS))return ok=false;gl.useProgram(pr);
    gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,3,-1,-1,3]),gl.STATIC_DRAW);const a=gl.getAttribLocation(pr,'a');gl.enableVertexAttribArray(a);gl.vertexAttribPointer(a,2,gl.FLOAT,false,0,0);
    for(const n of ['fit','smear','sway','size','asp','t','expo','dead','glow','haze','low','fall','beat','punch','daze','crack','glass'])u[n]=gl.getUniformLocation(pr,n);
    tex=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,tex);gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);
    for(const [k,x] of [[gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE],[gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE],[gl.TEXTURE_MIN_FILTER,gl.LINEAR],[gl.TEXTURE_MAG_FILTER,gl.LINEAR]])gl.texParameteri(gl.TEXTURE_2D,k,x);
    gl.uniform1i(u.glass,1);shatter();
    cv.onwebglcontextlost=e=>{e.preventDefault();ok=false;cv.hidden=true};cv.onwebglcontextrestored=()=>{glass=null;start(cv);cv.hidden=!ok};
    return ok=true;
  }
  // fresh: a new camera picture has arrived. o: the effect amounts, each 0 to 1. smear: in half screen heights.
  function draw(video,fresh,o){
    if(!ok||!video.videoWidth)return;
    const w=innerWidth,h=innerHeight,k=Math.min(2,devicePixelRatio||1,800/w)*scale,W=Math.round(w*k),H=Math.round(h*k);
    if(cv.width!==W||cv.height!==H){cv.width=W;cv.height=H;gl.viewport(0,0,W,H)}
    if(fresh)gl.texImage2D(gl.TEXTURE_2D,0,gl.RGB,gl.RGB,gl.UNSIGNED_BYTE,video);
    const c=Math.max(w/video.videoWidth,h/video.videoHeight);
    gl.uniform2f(u.fit,h/2/(c*video.videoWidth),h/2/(c*video.videoHeight));gl.uniform2f(u.smear,o.smear[0],o.smear[1]);gl.uniform2f(u.size,H/2,H/2);gl.uniform2f(u.sway,...(o.sway||[0,0]));
    gl.uniform1f(u.asp,w/h);gl.uniform1f(u.t,performance.now()/1000%97);for(const n of ['expo','dead','glow','haze','low','fall','beat','punch','daze','crack'])gl.uniform1f(u[n],o[n]||0);
    gl.drawArrays(gl.TRIANGLES,0,3);
  }
  // Broken glass, painted once per hit. Red: bright edges of the cracks. Green: their shadows. Blue: how far a splinter shifts the picture.
  function shatter(){
    const W=360,H=780,c=document.createElement('canvas'),x=c.getContext('2d');c.width=W;c.height=H;x.fillStyle='rgb(0,0,128)';x.fillRect(0,0,W,H);
    for(const [px,py,seed] of cracks){
      let s=seed;const R=()=>(s=(s*16807)%2147483647)/2147483647,X=(px*.5+.5)*W,Y=(py*.5+.5)*H,n=11+R()*5|0,rays=[];
      for(let i=0;i<n;i++){const a=(i+R()*.75)/n*6.283,far=R()<.3?150+R()*190:34+R()*62,p=[];let b=a,d=0;while(d<far){const qx=X+Math.cos(b)*d,qy=Y+Math.sin(b)*d;if(d&&Math.hypot(qx/W*2-1,qy/H*2-1)<.46)break;p.push([qx,qy]);d+=9+R()*15;b=a+(b-a)*.6+(R()-.5)*.24}rays.push(p)}
      for(let i=0;i<n;i++){const a=rays[i],b=rays[(i+1)%n];for(let j=0;j<4;j++){if(!a[j+1]||!b[j+1]||R()<j*.2)continue;x.fillStyle=`rgb(${R()*14|0},${R()*30|0},${40+R()*175|0})`;x.beginPath();for(const [k,q] of [[0,a[j]],[1,a[j+1]],[1,b[j+1]],[1,b[j]]])k?x.lineTo(...q):x.moveTo(...q);x.fill()}}
      x.globalCompositeOperation='lighter';x.lineJoin='round';
      const line=(p,w,col,o)=>{x.strokeStyle=col;x.lineWidth=w;x.beginPath();p.forEach((q,i)=>i?x.lineTo(q[0]+o,q[1]+o):x.moveTo(q[0]+o,q[1]+o));x.stroke()};
      for(const p of rays){line(p,1.7,'rgb(0,190,0)',1.1);line(p,.9,`rgb(${120+R()*135|0},0,0)`,0)}
      for(let i=0;i<n;i++)for(let j=1;j<4;j++){const a=rays[i][j],b=rays[(i+1)%n][j];if(a&&b&&R()<.62)line([a,b],.7,`rgb(${70+R()*130|0},60,0)`,0)}
      const g=x.createRadialGradient(X,Y,0,X,Y,9);g.addColorStop(0,'rgba(220,150,0,.9)');g.addColorStop(1,'rgba(0,0,0,0)');x.fillStyle=g;x.fillRect(X-9,Y-9,18,18);x.globalCompositeOperation='source-over';
    }
    glass??=gl.createTexture();gl.activeTexture(gl.TEXTURE1);gl.bindTexture(gl.TEXTURE_2D,glass);
    for(const [k,v] of [[gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE],[gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE],[gl.TEXTURE_MIN_FILTER,gl.LINEAR],[gl.TEXTURE_MAG_FILTER,gl.LINEAR]])gl.texParameteri(gl.TEXTURE_2D,k,v);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGB,gl.RGB,gl.UNSIGNED_BYTE,c);gl.activeTexture(gl.TEXTURE0);
  }
  // Where a point of the flat camera picture ends up behind the bent lens. In pixels from the middle of the screen.
  function bend(x,y){
    if(!ok)return{x,y};const h=innerHeight/2,d=Math.hypot(x,y)/h*ZOOM;if(!d||d>50)return{x:x*ZOOM,y:y*ZOOM};
    let r=Math.min(d,Math.cbrt(d/BULGE));for(let i=0;i<8;i++)r-=(r+BULGE*r*r*r-d)/(1+3*BULGE*r*r);const f=r/(d/ZOOM);return{x:x*f,y:y*f};
  }
  // The lens cracks where you were hit: near the edge, so the middle stays clear to aim. -1 mends the last crack, 0 all of them.
  function crack(n){
    if(n>0){const l=cracks[cracks.length-1],a=l?Math.atan2(l[1],l[0])+1.7+Math.random()*1.2:Math.random()*6.283,d=.64+Math.random()*.22;cracks.push([Math.cos(a)*d,Math.sin(a)*d,1+Math.random()*1e9|0]);if(cracks.length>3)cracks.shift()}else if(n<0)cracks.pop();else{if(!cracks.length)return;cracks=[]}
    if(ok)shatter();
  }
  return{start,draw,bend,crack,get cracks(){return cracks.length},get zoom(){return ok?ZOOM:1},get on(){return ok},lighter(s=.7){scale=s}};
})();
