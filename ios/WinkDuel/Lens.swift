import CoreVideo
import MetalKit

/// The bodycam picture: the live camera seen through a wide, slightly dirty lens. The same picture as next/view.js.
final class Lens: NSObject, MTKViewDelegate {
    let view: MTKView
    /// expo, dead, glow, haze, low, fall, smear x, smear y, then how the picture is pushed around: x, y, turn, size.
    var look: [Float] = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]
    var running = false { didSet { view.isPaused = !running; if !running { lock.lock(); picture = nil; lock.unlock(); view.isHidden = true } else { view.isHidden = false } } }
    private let lock = NSLock()
    private var picture: CVPixelBuffer?
    private var cache: CVMetalTextureCache?
    private var commands: MTLCommandQueue?
    private var pipeline: MTLRenderPipelineState?

    private struct Values {
        var fit = SIMD2<Float>(), smear = SIMD2<Float>(), size = SIMD2<Float>()
        var asp: Float = 1, t: Float = 0, expo: Float = 1, dead: Float = 0, glow: Float = 0, haze: Float = 0, low: Float = 0, fall: Float = 0
        var move = SIMD2<Float>()
        var turn: Float = 0, zoom: Float = 1
        var half = SIMD2<Float>()
    }

    override init() {
        let device = MTLCreateSystemDefaultDevice()
        view = MTKView(frame: .zero, device: device)
        super.init()
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 60
        view.isPaused = true
        view.isHidden = true
        view.delegate = self
        guard let device else { return }
        view.contentScaleFactor = 2
        commands = device.makeCommandQueue()
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        do {
            let library = try device.makeLibrary(source: Lens.source, options: nil)
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: "corner")
            plan.fragmentFunction = library.makeFunction(name: "lens")
            plan.colorAttachments[0].pixelFormat = view.colorPixelFormat
            pipeline = try device.makeRenderPipelineState(descriptor: plan)
        } catch { print("LENS", error) }
    }

    /// From any queue: the newest camera picture.
    func show(_ p: CVPixelBuffer) { lock.lock(); picture = p; lock.unlock() }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        lock.lock(); let p = picture; lock.unlock()
        guard let p, let cache, let pipeline, let light = texture(cache, p, 0, .r8Unorm), let colour = texture(cache, p, 1, .rg8Unorm),
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = commands?.makeCommandBuffer(), let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let w = Float(view.bounds.width), h = Float(view.bounds.height), cw = Float(CVPixelBufferGetWidth(p)), ch = Float(CVPixelBufferGetHeight(p))
        let c = max(w / cw, h / ch)
        var v = Values()
        v.fit = [h / 2 / (c * cw), h / 2 / (c * ch)]
        v.size = SIMD2(repeating: Float(view.drawableSize.height) / 2)
        v.asp = w / h
        v.t = Float(CACurrentMediaTime().truncatingRemainder(dividingBy: 97))
        (v.expo, v.dead, v.glow, v.haze, v.low, v.fall) = (look[0], look[1], look[2], look[3], look[4], look[5])
        v.smear = [look[6], look[7]]
        v.move = [look[8], look[9]]
        v.turn = look[10]
        v.zoom = max(0.2, look[11])
        v.half = [w / 2, h / 2]
        e.setRenderPipelineState(pipeline)
        e.setFragmentBytes(&v, length: MemoryLayout<Values>.stride, index: 0)
        e.setFragmentTexture(CVMetalTextureGetTexture(light), index: 0)
        e.setFragmentTexture(CVMetalTextureGetTexture(colour), index: 1)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
        buffer.addCompletedHandler { _ in withExtendedLifetime((light, colour, p)) {} }      // keep the picture until it is drawn
        buffer.present(drawable)
        buffer.commit()
    }
    private func texture(_ cache: CVMetalTextureCache, _ p: CVPixelBuffer, _ plane: Int, _ format: MTLPixelFormat) -> CVMetalTexture? {
        var t: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, p, nil, format, CVPixelBufferGetWidthOfPlane(p, plane), CVPixelBufferGetHeightOfPlane(p, plane), plane, &t)
        return t
    }

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct Values { float2 fit, smear, size; float asp, t, expo, dead, glow, haze, low, fall; float2 move; float turn, zoom; float2 half_; };
    struct Out { float4 at [[position]]; float2 v; };
    vertex Out corner(uint i [[vertex_id]]) { float2 a = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1); return { float4(a, 0, 1), a }; }
    static float rnd(float2 p) { p = fract(p * float2(443.897, 441.423)); p += dot(p, p.yx + 19.19); return fract((p.x + p.y) * p.x); }
    static float fog(float2 p) { float2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
      return mix(mix(rnd(i * .017), rnd((i + float2(1, 0)) * .017), f.x), mix(rnd((i + float2(0, 1)) * .017), rnd((i + float2(1, 1)) * .017), f.x), f.y); }
    struct Cam { texture2d<float> y, c; float2 fit;
      float3 at(float2 p) { constexpr sampler s(filter::linear, address::clamp_to_edge); float2 u = float2(.5 + p.x * fit.x, .5 - p.y * fit.y);
        float l = y.sample(s, u).r; float2 q = c.sample(s, u).rg - .5; return saturate(float3(l + 1.5748 * q.y, l - .1873 * q.x - .4681 * q.y, l + 1.8556 * q.x)); } };
    fragment float4 lens(Out in [[stage_in]], constant Values &u [[buffer(0)]], texture2d<float> ty [[texture(0)]], texture2d<float> tc [[texture(1)]]) {
      Cam cam = { ty, tc, u.fit };
      // The whole picture is pushed, turned and scaled when you shoot or get hit.
      float2 px = float2(in.v.x, -in.v.y) * u.half_ - u.move; float cs = cos(u.turn), sn = sin(u.turn);
      px = float2(cs * px.x + sn * px.y, -sn * px.x + cs * px.y) / u.zoom; float2 v = float2(px.x, -px.y) / u.half_;
      float2 p = float2(v.x * u.asp, v.y); float r = dot(p, p); float fa = u.fall * 1.36;
      float2 q = float2x2(float2(cos(fa), sin(fa)), float2(-sin(fa), cos(fa))) * p / (1. + .85 * u.fall) * (1. + .34 * r) / 1.27;
      float m0 = pow(pow(abs(v.x), 3.) + pow(abs(v.y), 3.), 1. / 3.);
      float rim = smoothstep(.55, 1.15, m0); float2 fringe = q * (r * .009 + rim * .02); float3 c = 0;
      for (int i = 0; i < 6; i++) { float f = float(i) / 5. - .5; float2 s = q * (1. + f * rim * .085) + u.smear * f; c += float3(cam.at(s - fringe).r, cam.at(s).g, cam.at(s + fringe).b); }
      c /= 6.;
      float2 e = 1.6 / u.size;
      float3 soft = (cam.at(q + float2(e.x, 0)) + cam.at(q - float2(e.x, 0)) + cam.at(q + float2(0, e.y)) + cam.at(q - float2(0, e.y))) * .25;
      c += (c - soft) * .55 * (1. - u.dead) * (1. - rim);
      c = mix(c, soft, u.dead * .7);
      c *= u.expo * 1.18;                                            // the app's camera is set a little darker
      float l = dot(c, float3(.3, .59, .11));
      c = mix(float3(l), c, .46 - .4 * u.dead);
      c = min(c * 1.16, 1.); c = c * c * (3. - 2. * c) * .85 + c * .15;
      c += float3(-.012, .002, .02) * (1. - l) + float3(.022, .012, -.014) * l; c = mix(c, float3(l * 1.05 + .05, l * .42, l * .27), u.low * .62);
      c = max(c, float3(.018, .022, .026));
      float f = fog(p * 2.3 + float2(u.t * .13, -u.t * .35)); c = mix(c, float3(.52, .5, .47), u.haze * (.25 + .5 * f) * smoothstep(1.3, -.9, p.y) * .55);
      float m = length((p - float2(.1, -.95)) * float2(1., .8)); c += float3(1., .66, .3) * u.glow * exp(-m * m * 3.2);
      float g = rnd(in.at.xy * .0131 + fract(u.t * 7.13)) - .5; c += g * (.045 + .045 * (1. - l));
      c *= 1. - .5 * smoothstep(.34, 1.2, r) - u.low * .25 * smoothstep(.2, 1., r);
      c *= smoothstep(float3(1.2, 1.165, 1.15), float3(1.11, 1.055, 1.045), float3(m0)) * (1. - .4 * u.dead);
      return float4(c, 1.);
    }
    """
}
