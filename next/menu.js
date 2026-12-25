// The start screen's picture: a dark concrete corridor, someone at the far end, and their phone's flash winking at you.
// Everything is calculated in one shader. There is no image or video to load.
const Menu=(()=>{
  const FS=`precision highp float;varying vec2 v;uniform float asp,t,on;
  float h(vec2 p){p=fract(p*vec2(443.897,441.423));p+=dot(p,p.yx+19.19);return fract((p.x+p.y)*p.x);}
  float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i*.0137),h((i+vec2(1,0))*.0137),f.x),mix(h((i+vec2(0,1))*.0137),h((i+vec2(1,1))*.0137),f.x),f.y);}
  float fbm(vec2 p){return n(p)*.5+n(p*2.1+7.)*.27+n(p*4.3+3.)*.15+n(p*9.1)*.08;}
  float box(vec2 p,vec2 b,float r){vec2 d=abs(p)-b+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
  void main(){
    vec2 p=vec2(v.x*asp,v.y);float rr=dot(p,p);p*=1.+.2*rr;
    float a=.02*sin(t*.7)+.012*sin(t*1.9);p=mat2(cos(a),sin(a),-sin(a),cos(a))*p;
    vec3 ro=vec3(.1*sin(t*.55),.03*sin(t*1.1),0.),rd=normalize(vec3(p.x+.02*sin(t*.43),p.y-.13+.012*sin(t*.9),1.25));
    float tx=(sign(rd.x)*1.25-ro.x)/rd.x,ty=((rd.y>0.?1.25:-1.35)-ro.y)/rd.y,tz=(12.-ro.z)/rd.z,d=min(min(tx,ty),tz);vec3 q=ro+rd*d,nn;float alb,shine=0.;
    vec3 L=vec3(-.06+.03*sin(t*.6),.02+.02*sin(t*1.3),6.4);
    if(d==tx){nn=vec3(-sign(rd.x),0,0);vec2 w=vec2(q.z,q.y);float f=fbm(w*2.2),g=fbm(w*vec2(9.,1.3)+4.);alb=.2+.4*f;alb*=mix(1.,.5,smoothstep(.02,-.02,q.y+.28+.02*f));alb*=.75+.45*smoothstep(.3,.7,g);
      float z=mod(q.z+(q.x>0.?0.:2.1),4.2);float o=step(abs(z-2.),.52)*step(q.y,.72);alb=mix(alb,.012,o);alb=mix(alb,.55,step(abs(abs(z-2.)-.57),.045)*step(q.y,.78));}
    else if(d==ty){nn=vec3(0,-sign(rd.y),0);float f=fbm(q.xz*2.6);if(rd.y<0.){alb=.1+.32*f*f*1.8;shine=smoothstep(.42,.62,fbm(q.xz*.9+2.));}else{alb=.14+.26*f;float c=abs(q.x-.72);alb+=.5*smoothstep(.12,.0,c)-.12*smoothstep(.2,.12,c);}}
    else{nn=vec3(0,0,-1);alb=.2+.2*fbm(q.xy*3.);}
    vec3 l=L-q;float dd=dot(l,l);float li=max(dot(nn,normalize(l)),0.)*on*5.5/(dd+.35);
    float me=.5/(1.+d*d*.7);
    vec3 c=alb*(li*vec3(1.,.93,.82)+me*vec3(.6,.72,.9)*.55+vec3(.012,.016,.022));
    if(d==tz){float e=box(q.xy-vec2(.1,-.45),vec2(.55,.95),.02);c+=vec3(.12,.17,.23)*smoothstep(.02,-.02,e)*(.7+.5*fbm(q.xy*2.));}
    if(shine>0.){vec3 r=reflect(rd,nn);vec3 m=L-q;float s=length(cross(r,m));c+=shine*on*vec3(1.,.9,.75)*.22/(s*s*26.+.05)*.5;}
    // the other player, standing in the light from behind
    vec2 b=(ro+rd*(6.5/rd.z)).xy;float s=length((b-vec2(.12,.42))*vec2(1.12,.9))-.125;s=min(s,box(b-vec2(.12,-.1),vec2(.25,.37),.13));s=min(s,box(b-vec2(.01,-.86),vec2(.1,.5),.05));s=min(s,box(b-vec2(.25,-.86),vec2(.1,.5),.05));s=min(s,box(b-vec2(-.1,.0),vec2(.17,.085),.06));
    if(d>6.5)c=mix(c,vec3(.008,.009,.011)+on*vec3(.05,.045,.04)*exp(-dot(b-L.xy,b-L.xy)*22.),smoothstep(.012,-.012,s));
    // the flash itself: burnt-out core, colour-fringed halo, a streak across the lens
    vec2 g=b-L.xy;float k=dot(g,g);vec3 halo=vec3(.030/(k*vec3(.75,1.,1.35)+.012));c+=on*(halo*vec3(1.,.93,.84)*.62+exp(-k*170.)*5.+vec3(.45,.6,1.)*exp(-abs(g.y)*46.)*exp(-abs(g.x)*1.3)*.32);
    c+=on*vec3(.9,.85,.78)*.035*(.6+.8*fbm(p*2.2+vec2(t*.05,-t*.08)));
    c=c/(1.+c*.55)*1.35;float lu=dot(c,vec3(.3,.59,.11));c=mix(vec3(lu),c,.55);c=pow(max(c,0.),vec3(.78));
    c+=(h(gl_FragCoord.xy*.0131+fract(t*7.13))-.5)*.075;
    c*=1.-.55*smoothstep(.3,1.2,rr);c*=1.-.93*smoothstep(-.12,-.62,v.y);      // the menu sits in the dark part
    float m=pow(pow(abs(v.x),3.)+pow(abs(v.y),3.),1./3.);c*=smoothstep(vec3(1.19,1.155,1.14),vec3(1.10,1.045,1.035),vec3(m));
    gl_FragColor=vec4(c,1.);}`;
  let gl,cv,u={},id=0,calm=matchMedia('(prefers-reduced-motion:reduce)').matches;
  function init(c){
    cv=c;gl=cv.getContext('webgl',{alpha:false,antialias:false,depth:false,powerPreference:'low-power'});if(!gl)return;
    const pr=gl.createProgram();for(const [k,s] of [[gl.VERTEX_SHADER,'attribute vec2 a;varying vec2 v;void main(){v=a;gl_Position=vec4(a,0.,1.);}'],[gl.FRAGMENT_SHADER,FS]]){const o=gl.createShader(k);gl.shaderSource(o,s);gl.compileShader(o);if(!gl.getShaderParameter(o,gl.COMPILE_STATUS)){console.warn(gl.getShaderInfoLog(o));gl=null;return}gl.attachShader(pr,o)}
    gl.linkProgram(pr);gl.useProgram(pr);gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,3,-1,-1,3]),gl.STATIC_DRAW);const a=gl.getAttribLocation(pr,'a');gl.enableVertexAttribArray(a);gl.vertexAttribPointer(a,2,gl.FLOAT,false,0,0);
    for(const k of ['asp','t','on'])u[k]=gl.getUniformLocation(pr,k);
  }
  function frame(t,on){const w=innerWidth,h=innerHeight,k=Math.min(1.25,560/w)*scale,W=w*k|0,H=h*k|0;if(cv.width!==W||cv.height!==H){cv.width=W;cv.height=H;gl.viewport(0,0,W,H)}gl.uniform1f(u.asp,w/h);gl.uniform1f(u.t,t%600);gl.uniform1f(u.on,on);gl.drawArrays(gl.TRIANGLES,0,3)}
  let scale=1;
  return{
    start(c){if(!gl)init(c);if(!gl)return;const me=++id;let last=0,lit=1;
      const go=n=>{if(me!==id)return;requestAnimationFrame(go);if(n-last<32||document.hidden)return;const dt=Math.min(.1,(n-last)/1000);last=n;const s=n/1000,want=s%2.7>2.5?0:1;lit+=(want-lit)*Math.min(1,dt*(want?22:40));frame(s+3,lit)};      // about one wink every 3 seconds
      if(calm){frame(3,1);addEventListener('resize',()=>me===id&&frame(3,1))}else requestAnimationFrame(go)},
    stop(){id++},small(s){scale=s},
  };
})();
