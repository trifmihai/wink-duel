import MetalKit
import SwiftUI

/// The start screen's picture: a dark concrete corridor, someone at the far end, and their phone's flash winking at you.
/// Everything is calculated in one shader, the same as next/menu.js.
struct Scene: UIViewRepresentable {
    func makeCoordinator() -> Painter { Painter() }
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        v.colorPixelFormat = .bgra8Unorm; v.preferredFramesPerSecond = 30; v.autoResizeDrawable = false; v.isUserInteractionEnabled = false; v.delegate = context.coordinator
        if UIAccessibility.isReduceMotionEnabled { v.enableSetNeedsDisplay = true; v.isPaused = true }
        context.coordinator.set(v)
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) { DispatchQueue.main.async { context.coordinator.size(v) } }

    final class Painter: NSObject, MTKViewDelegate {
        private var commands: MTLCommandQueue?, pipeline: MTLRenderPipelineState?, lit: Float = 1, last = 0.0
        func set(_ v: MTKView) { guard let d = v.device else { return }; commands = d.makeCommandQueue(); pipeline = Lens.pipeline(d, Self.source, "scene") }
        func size(_ v: MTKView) { let w = v.bounds.width; guard w > 0 else { return }; let k = min(1.4, 620 / w); v.drawableSize = CGSize(width: w * k, height: v.bounds.height * k); if v.isPaused { v.setNeedsDisplay() } }
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in v: MTKView) {
            if v.drawableSize.width < 10 { size(v) }
            guard let pipeline, let pass = v.currentRenderPassDescriptor, let drawable = v.currentDrawable, let b = commands?.makeCommandBuffer(), let e = b.makeRenderCommandEncoder(descriptor: pass) else { return }
            let t = CACurrentMediaTime().truncatingRemainder(dividingBy: 540), dt = Float(min(0.1, t - last)); last = t
            let want: Float = v.isPaused ? 1 : t.truncatingRemainder(dividingBy: 2.7) > 2.5 ? 0 : 1          // about one wink every 3 seconds
            lit += (want - lit) * min(1, max(0, dt) * (want > 0 ? 22 : 40))
            var u = SIMD3<Float>(Float(v.drawableSize.width / v.drawableSize.height), v.isPaused ? 3 : Float(t) + 3, lit)
            e.setRenderPipelineState(pipeline); e.setFragmentBytes(&u, length: MemoryLayout<SIMD3<Float>>.stride, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding(); b.present(drawable); b.commit()
        }
        private static let source = """
    static float noise1(float2 p){return noise(p,.0137);}
    static float wrap(float x,float y){return x-y*floor(x/y);}
    static float fbm(float2 p){return noise1(p)*.5+noise1(p*2.1+7.)*.27+noise1(p*4.3+3.)*.15+noise1(p*9.1)*.08;}
    static float box(float2 p,float2 b,float r){float2 d=abs(p)-b+r;return length(max(d,0.))+min(max(d.x,d.y),0.)-r;}
    fragment float4 scene(Out in [[stage_in]], constant float3 &u [[buffer(0)]]){ float2 v=in.v; float asp=u.x,t=u.y,on=u.z;
    float2 p=float2(v.x*asp,v.y);float rr=dot(p,p);p*=1.+.2*rr;
    float a=.02*sin(t*.7)+.012*sin(t*1.9);p=float2x2(float2(cos(a),sin(a)),float2(-sin(a),cos(a)))*p;
    float3 ro=float3(.1*sin(t*.55),.03*sin(t*1.1),0.),rd=normalize(float3(p.x+.02*sin(t*.43),p.y-.13+.012*sin(t*.9),1.25));
    float tx=(sign(rd.x)*1.25-ro.x)/rd.x,ty=((rd.y>0.?1.25:-1.35)-ro.y)/rd.y,tz=(12.-ro.z)/rd.z,d=min(min(tx,ty),tz);float3 q=ro+rd*d,nn;float alb,shine=0.;
    float3 L=float3(-.06+.03*sin(t*.6),.02+.02*sin(t*1.3),6.4);
    if(d==tx){nn=float3(-sign(rd.x),0,0);float2 w=float2(q.z,q.y);float f=fbm(w*2.2),g=fbm(w*float2(9.,1.3)+4.);alb=.2+.4*f;alb*=mix(1.,.5,smoothstep(.02,-.02,q.y+.28+.02*f));alb*=.75+.45*smoothstep(.3,.7,g);
    float z=wrap(q.z+(q.x>0.?0.:2.1),4.2);float o=step(abs(z-2.),.52)*step(q.y,.72);alb=mix(alb,.012,o);alb=mix(alb,.55,step(abs(abs(z-2.)-.57),.045)*step(q.y,.78));}
    else if(d==ty){nn=float3(0,-sign(rd.y),0);float f=fbm(q.xz*2.6);if(rd.y<0.){alb=.1+.32*f*f*1.8;shine=smoothstep(.42,.62,fbm(q.xz*.9+2.));}else{alb=.14+.26*f;float c=abs(q.x-.72);alb+=.5*smoothstep(.12,.0,c)-.12*smoothstep(.2,.12,c);}}
    else{nn=float3(0,0,-1);alb=.2+.2*fbm(q.xy*3.);}
    float3 l=L-q;float dd=dot(l,l);float li=max(dot(nn,normalize(l)),0.)*on*5.5/(dd+.35);
    float me=.5/(1.+d*d*.7);
    float3 c=alb*(li*float3(1.,.93,.82)+me*float3(.6,.72,.9)*.55+float3(.012,.016,.022));
    if(d==tz){float e=box(q.xy-float2(.1,-.45),float2(.55,.95),.02);c+=float3(.12,.17,.23)*smoothstep(.02,-.02,e)*(.7+.5*fbm(q.xy*2.));}
    if(shine>0.){float3 r=reflect(rd,nn);float3 m=L-q;float s=length(cross(r,m));c+=shine*on*float3(1.,.9,.75)*.22/(s*s*26.+.05)*.5;}
    // the other player, standing in the light from behind
    float2 b=(ro+rd*(6.5/rd.z)).xy;float s=length((b-float2(.12,.42))*float2(1.12,.9))-.125;s=min(s,box(b-float2(.12,-.1),float2(.25,.37),.13));s=min(s,box(b-float2(.01,-.86),float2(.1,.5),.05));s=min(s,box(b-float2(.25,-.86),float2(.1,.5),.05));s=min(s,box(b-float2(-.1,.0),float2(.17,.085),.06));
    if(d>6.5)c=mix(c,float3(.008,.009,.011)+on*float3(.05,.045,.04)*exp(-dot(b-L.xy,b-L.xy)*22.),smoothstep(.012,-.012,s));
    // the flash itself: burnt-out core, colour-fringed halo, a streak across the lens
    float2 g=b-L.xy;float k=dot(g,g);float3 halo=float3(.030/(k*float3(.75,1.,1.35)+.012));c+=on*(halo*float3(1.,.93,.84)*.62+exp(-k*170.)*5.+float3(.45,.6,1.)*exp(-abs(g.y)*46.)*exp(-abs(g.x)*1.3)*.32);
    c+=on*float3(.9,.85,.78)*.035*(.6+.8*fbm(p*2.2+float2(t*.05,-t*.08)));
    c=c/(1.+c*.55)*1.35;float lu=dot(c,float3(.3,.59,.11));c=mix(float3(lu),c,.55);c=pow(max(c,0.),float3(.78));
    c+=(rnd(in.at.xy*.0131+fract(t*7.13))-.5)*.075;
    c*=1.-.55*smoothstep(.3,1.2,rr);c*=1.-.93*smoothstep(-.12,-.62,v.y);      // the menu sits in the dark part
    float m=pow(pow(abs(v.x),3.)+pow(abs(v.y),3.),1./3.);c*=smoothstep(float3(1.19,1.155,1.14),float3(1.10,1.045,1.035),float3(m));
    return float4(c,1.);}
    """
    }
}
