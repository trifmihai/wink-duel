// The bodycam picture. Redraws the live camera through a wide, slightly dirty lens: bulging edges, colour fringes,
// blown highlights, crushed shadows, sensor noise, smear when the phone turns, and an exposure that reacts to shots.
const View=(()=>{
  const BULGE=.34, ZOOM=1.27;                // how much straight lines bend, and how much the middle is magnified. Past the edge of the lens it is black.
  const VS='attribute vec2 a;varying vec2 v;void main(){v=a;gl_Position=vec4(a,0.,1.);}';
  const FS=`precision highp float;varying vec2 v;uniform sampler2D cam;uniform vec2 fit,smear,size;uniform float asp,t,expo,dead,glow,haze,low,fall;
  float rnd(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
  float fog(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(rnd(i*.017),rnd((i+vec2(1,0))*.017),f.x),mix(rnd((i+vec2(0,1))*.017),rnd((i+vec2(1,1))*.017),f.x),f.y);}
  vec3 at(vec2 p){return texture2D(cam,.5+p*fit).rgb;}
  void main(){
    vec2 p=vec2(v.x*asp,v.y);float r=dot(p,p);float fa=fall*1.36;vec2 w=mat2(cos(fa),sin(fa),-sin(fa),cos(fa))*p/(1.+.85*fall);vec2 q=w*(1.+${BULGE.toFixed(2)}*r)/${ZOOM.toFixed(2)};
    vec2 fringe=q*r*.0105;vec3 c=vec3(0.);
    for(int i=0;i<4;i++){vec2 s=q+smear*(float(i)/3.-.5);c+=vec3(at(s-fringe).r,at(s).g,at(s+fringe).b);}c*=.25;
    vec2 e=vec2(1.6)/size;vec3 soft=(at(q+vec2(e.x,0.))+at(q-vec2(e.x,0.))+at(q+vec2(0.,e.y))+at(q-vec2(0.,e.y)))*.25;
    c+=(c-soft)*.55*(1.-dead);                                         // cheap in-camera sharpening
    c=mix(c,soft,dead*.7);
    c*=expo;
    float l=dot(c,vec3(.3,.59,.11));
    c=mix(vec3(l),c,.6-.54*dead);
    c=min(c*1.1,1.);c=c*c*(3.-2.*c)*.8+c*.2;                                         // darker shadows, harder highlights
    c+=vec3(-.012,.006,.016)*(1.-l)+vec3(.03,.014,-.02)*l;             // cool shadows, warm highlights
    c=max(c,vec3(.018,.022,.026));
    float f=fog(p*2.3+vec2(t*.13,-t*.35));c=mix(c,vec3(.52,.5,.47),haze*(.25+.5*f)*smoothstep(1.3,-.9,p.y)*.55);
    float m=length((p-vec2(.1,-.95))*vec2(1.,.8));c+=vec3(1.,.66,.3)*glow*exp(-m*m*3.2);
    float g=rnd(gl_FragCoord.xy*.0131+fract(t*7.13))-.5;c+=g*(.05+.05*(1.-l));
    c*=1.-.72*smoothstep(.34,1.15,r)-low*.25*smoothstep(.2,1.,r);
    c*=smoothstep(1.03,.86,r)*(1.-.4*dead);
    gl_FragColor=vec4(c,1.);
  }`;
  let gl,cv,u={},tex,scale=1,ok=false;
  function start(canvas){
    cv=canvas;gl=cv.getContext('webgl',{alpha:false,antialias:false,depth:false,powerPreference:'low-power'});if(!gl)return ok=false;
    const pr=gl.createProgram();
    for(const [type,src] of [[gl.VERTEX_SHADER,VS],[gl.FRAGMENT_SHADER,FS]]){const s=gl.createShader(type);gl.shaderSource(s,src);gl.compileShader(s);if(!gl.getShaderParameter(s,gl.COMPILE_STATUS)){console.warn(gl.getShaderInfoLog(s));return ok=false}gl.attachShader(pr,s)}
    gl.linkProgram(pr);if(!gl.getProgramParameter(pr,gl.LINK_STATUS))return ok=false;gl.useProgram(pr);
    gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,3,-1,-1,3]),gl.STATIC_DRAW);const a=gl.getAttribLocation(pr,'a');gl.enableVertexAttribArray(a);gl.vertexAttribPointer(a,2,gl.FLOAT,false,0,0);
    for(const n of ['fit','smear','size','asp','t','expo','dead','glow','haze','low','fall'])u[n]=gl.getUniformLocation(pr,n);
    tex=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,tex);gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);
    for(const [k,x] of [[gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE],[gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE],[gl.TEXTURE_MIN_FILTER,gl.LINEAR],[gl.TEXTURE_MAG_FILTER,gl.LINEAR]])gl.texParameteri(gl.TEXTURE_2D,k,x);
    cv.onwebglcontextlost=e=>{e.preventDefault();ok=false;cv.hidden=true};cv.onwebglcontextrestored=()=>{start(cv);cv.hidden=!ok};
    return ok=true;
  }
  // fresh: a new camera picture has arrived. o: the effect amounts, each 0 to 1. smear: in half screen heights.
  function draw(video,fresh,o){
    if(!ok||!video.videoWidth)return;
    const w=innerWidth,h=innerHeight,k=Math.min(2,devicePixelRatio||1,800/w)*scale,W=Math.round(w*k),H=Math.round(h*k);
    if(cv.width!==W||cv.height!==H){cv.width=W;cv.height=H;gl.viewport(0,0,W,H)}
    if(fresh)gl.texImage2D(gl.TEXTURE_2D,0,gl.RGB,gl.RGB,gl.UNSIGNED_BYTE,video);
    const c=Math.max(w/video.videoWidth,h/video.videoHeight);
    gl.uniform2f(u.fit,h/2/(c*video.videoWidth),h/2/(c*video.videoHeight));gl.uniform2f(u.smear,o.smear[0],o.smear[1]);gl.uniform2f(u.size,H/2,H/2);
    gl.uniform1f(u.asp,w/h);gl.uniform1f(u.t,performance.now()/1000%97);for(const n of ['expo','dead','glow','haze','low','fall'])gl.uniform1f(u[n],o[n]);
    gl.drawArrays(gl.TRIANGLES,0,3);
  }
  // Where a point of the flat camera picture ends up behind the bent lens. In pixels from the middle of the screen.
  function bend(x,y){
    if(!ok)return{x,y};const h=innerHeight/2,d=Math.hypot(x,y)/h*ZOOM;if(!d||d>50)return{x:x*ZOOM,y:y*ZOOM};
    let r=Math.min(d,Math.cbrt(d/BULGE));for(let i=0;i<8;i++)r-=(r+BULGE*r*r*r-d)/(1+3*BULGE*r*r);const f=r/(d/ZOOM);return{x:x*f,y:y*f};
  }
  return{start,draw,bend,get zoom(){return ok?ZOOM:1},get on(){return ok},lighter(s=.7){scale=s}};
})();
