import CoreVideo
import MetalKit

/// The bodycam picture: the live camera seen through a wide, slightly dirty lens. The same picture as next/view.js.
final class Lens: NSObject, MTKViewDelegate {
    /// How much of each effect, mostly 0 to 1. move, turn and size push the whole picture around.
    struct Look {
        var expo: Float = 1, dead: Float = 0, glow: Float = 0, haze: Float = 0, low: Float = 0, fall: Float = 0, beat: Float = 0, punch: Float = 0, daze: Float = 0, crack: Float = 0
        var smear = SIMD2<Float>(), sway = SIMD2<Float>(), move = SIMD2<Float>(), turn: Float = 0, size: Float = 1, clear: Float = 0, lift: Float = 0, ghost = SIMD4<Float>(), face = "", front = false, mirror = false, gone: Float = 0          // ghost: the monster's middle, half its height, how visible. face: which picture of it. front: right before the lens, so nothing in the room covers it. clear: 0 bodycam, 1 the plain camera. lift: how much dark parts are brightened
    }
    static let bulge = 0.34, zoom = 1.27             // how much straight lines bend, and how much the middle is magnified
    let view: MTKView
    var look = Look()
    private let lock = NSLock()
    private var picture: CVPixelBuffer?, taken = 0.0, usual = -1.0, even = 1.0
    private var cache: CVMetalTextureCache?, commands: MTLCommandQueue?, pipeline: MTLRenderPipelineState?, glass: MTLTexture?
    private var ghosts: [String: MTLTexture] = [:], asked = false
    private static let pictures = ["figure", "face", "still", "turned", "far", "near", "crawl", "bite", "peek"]
    /// Every picture of the monsters is there.
    var haunted: Bool { ghosts.count == Lens.pictures.count }
    /// Loads the monsters, once, and only when they are switched on. Red: how bright it is. Green: how much of it covers the room.
    func haunt() {
        guard !asked, let device = view.device else { return }
        asked = true
        DispatchQueue.global(qos: .utility).async {
            let loader = MTKTextureLoader(device: device), how: [MTKTextureLoader.Option: Any] = [.SRGB: false]
            func load(_ n: String) -> MTLTexture? { Bundle.main.url(forResource: n, withExtension: "png").flatMap { try? loader.newTexture(URL: $0, options: how) } }
            var all: [String: MTLTexture] = [:]
            for n in Lens.pictures { all[n] = load("monster-" + n) }
            let done = all
            DispatchQueue.main.async { self.ghosts = done }
        }
    }
    private var cracks: [(x: Double, y: Double, seed: Int)] = []

    private struct Values {
        var fit = SIMD2<Float>(), smear = SIMD2<Float>(), size = SIMD2<Float>(), move = SIMD2<Float>(), half = SIMD2<Float>(), sway = SIMD2<Float>()
        var asp: Float = 1, t: Float = 0, expo: Float = 1, dead: Float = 0, glow: Float = 0, haze: Float = 0, low: Float = 0, fall: Float = 0
        var beat: Float = 0, punch: Float = 0, daze: Float = 0, crack: Float = 0, turn: Float = 0, zoom: Float = 1, clear: Float = 0, lift: Float = 0
        var gx: Float = 0, gy: Float = 0, gs: Float = 0, ga: Float = 0, gw: Float = 0, gone: Float = 0, front: Float = 0, even: Float = 1
    }

    override init() {
        let device = MTLCreateSystemDefaultDevice()
        view = MTKView(frame: .zero, device: device)
        super.init()
        view.colorPixelFormat = .bgra8Unorm
        view.isPaused = true
        view.enableSetNeedsDisplay = false              // drawn by the field, in step with the circles
        view.delegate = self
        view.isUserInteractionEnabled = false
        view.autoResizeDrawable = false                  // fit() decides how many pixels are drawn
        guard let device else { return }
        (view.layer as? CAMetalLayer)?.presentsWithTransaction = true
        commands = device.makeCommandQueue()
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        pipeline = Lens.pipeline(device, Lens.source, "lens")
        glass = shatter([])
    }
    static func pipeline(_ device: MTLDevice, _ source: String, _ name: String) -> MTLRenderPipelineState? {
        do {
            let library = try device.makeLibrary(source: Lens.common + source, options: nil)
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: "corner")
            plan.fragmentFunction = library.makeFunction(name: name)
            plan.colorAttachments[0].pixelFormat = .bgra8Unorm
            return try device.makeRenderPipelineState(descriptor: plan)
        } catch { print("LENS", error); return nil }
    }

    /// From any queue: the newest camera picture, when it was taken, and how bright it is on average, 0 to 255.
    /// In a dark room every flash lights up the walls and so the whole screen. That pulse is evened out here, only in what is drawn: the recogniser has already looked at the untouched picture.
    /// Always worked out from this very picture, so nothing is shown later than before.
    func show(_ p: CVPixelBuffer?, _ t: Double, _ bright: Double = 0) {
        lock.lock(); defer { lock.unlock() }
        if p != nil {
            if usual < 0 || t < taken || t - taken > 1000 { usual = bright }
            usual += (bright - usual) * (1 - exp(-max(0, t - taken) / 1000))
            even = pow(max(0.4, min(2, pow((usual + 4) / (bright + 4), 0.85))), max(0, min(1, (100 - usual) / 40)))          // in a lit room nothing is changed
        }
        picture = p; taken = t
    }
    private var held: (CVPixelBuffer, Double, Double)?
    /// Takes the newest picture for the next draw(), and tells when it was taken, so the circles can be put where the lights are in exactly that picture.
    func take() -> Double? { lock.lock(); defer { lock.unlock() }; held = picture.map { ($0, taken, even) }; return held?.1 }

    /// Where a point of the flat camera picture ends up behind the bent lens. In screen points from the middle.
    static func bend(_ p: CGPoint, _ height: Double) -> CGPoint {
        let h = height / 2, d = hypot(p.x, p.y) / h * zoom
        guard d > 0, d < 50 else { return CGPoint(x: p.x * zoom, y: p.y * zoom) }
        var r = min(d, cbrt(d / bulge))
        for _ in 0..<8 { r -= (r + bulge * r * r * r - d) / (1 + 3 * bulge * r * r) }
        let f = r / (d / zoom)
        return CGPoint(x: p.x * f, y: p.y * f)
    }

    /// The glass cracks where you were hit: near the edge, so the middle stays clear to aim. -1 mends the last crack, 0 all of them.
    func crack(_ n: Int) {
        if n > 0 {
            let a = cracks.last.map { atan2($0.y, $0.x) + 1.7 + Double.random(in: 0...1.2) } ?? Double.random(in: 0...6.283), d = Double.random(in: 0.64...0.86)
            cracks.append((cos(a) * d, sin(a) * d, Int.random(in: 1...999_999_999))); if cracks.count > 3 { cracks.removeFirst() }
        } else if n < 0 { _ = cracks.popLast() } else { if cracks.isEmpty { return }; cracks = [] }
        painted += 1; let mine = painted, all = cracks
        DispatchQueue.global(qos: .userInitiated).async { let t = self.shatter(all); DispatchQueue.main.async { if mine == self.painted, let t { self.glass = t } } }          // takes a few ms: not while you are being hit
    }
    private var painted = 0
    /// Broken glass, painted once per hit. Red: bright edges of the cracks. Green: their shadows. Blue: how far a splinter shifts the picture.
    private func shatter(_ cracks: [(x: Double, y: Double, seed: Int)]) -> MTLTexture? {
        let W = 360, H = 780
        guard let device = view.device, let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        func paint(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor { CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [r / 255, g / 255, b / 255, a])! }
        c.setFillColor(paint(0, 0, 128)); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
        for k in cracks {
            var s = k.seed
            func R() -> Double { s = (s * 16807) % 2147483647; return Double(s) / 2147483647 }
            let X = (k.x * 0.5 + 0.5) * Double(W), Y = (k.y * 0.5 + 0.5) * Double(H), n = 11 + Int(R() * 5)
            var rays: [[CGPoint]] = []
            for i in 0..<n {
                let a = (Double(i) + R() * 0.75) / Double(n) * 6.283, far = R() < 0.3 ? 150 + R() * 190 : 34 + R() * 62
                var p: [CGPoint] = [], b = a, d = 0.0
                while d < far {
                    let qx = X + cos(b) * d, qy = Y + sin(b) * d
                    if d > 0, hypot(qx / Double(W) * 2 - 1, qy / Double(H) * 2 - 1) < 0.46 { break }
                    p.append(CGPoint(x: qx, y: qy)); d += 9 + R() * 15; b = a + (b - a) * 0.6 + (R() - 0.5) * 0.24
                }
                rays.append(p)
            }
            for i in 0..<n {
                let a = rays[i], b = rays[(i + 1) % n]
                for j in 0..<4 where j + 1 < a.count && j + 1 < b.count {
                    if R() < Double(j) * 0.2 { continue }
                    c.setFillColor(paint(R() * 14, R() * 30, 40 + R() * 175)); c.addLines(between: [a[j], a[j + 1], b[j + 1], b[j]]); c.fillPath()
                }
            }
            c.setBlendMode(.plusLighter); c.setLineJoin(.round)
            func line(_ p: [CGPoint], _ w: Double, _ col: CGColor, _ o: Double) { guard p.count > 1 else { return }; c.setStrokeColor(col); c.setLineWidth(w); c.addLines(between: p.map { CGPoint(x: $0.x + o, y: $0.y + o) }); c.strokePath() }
            for p in rays { line(p, 1.7, paint(0, 190, 0), 1.1); line(p, 0.9, paint(120 + R() * 135, 0, 0), 0) }
            for i in 0..<n { for j in 1..<4 where j < rays[i].count && j < rays[(i + 1) % n].count && R() < 0.62 { line([rays[i][j], rays[(i + 1) % n][j]], 0.7, paint(70 + R() * 130, 60, 0), 0) } }
            c.setBlendMode(.normal)
        }
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: W, height: H, mipmapped: false)
        plan.usage = .shaderRead
        guard let data = c.data, let t = device.makeTexture(descriptor: plan) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0, withBytes: data, bytesPerRow: c.bytesPerRow)
        return t
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    // ---- never slower than the screen
    // The recordings showed a 13 Pro Max drawing 10 to 30 pictures a second once it was warm: the graphics chip had slowed itself down. So: fewer pixels to begin with,
    // and fewer still when a picture takes too long. The camera picture has 720 across, so this is hard to see.
    private var fine = 1.5, busy = 0, work = 0.0, drawnN = 0, leftOut = 0, calmSince = 0.0, checkedAt = 0.0
    /// Whether another picture can be drawn now. If not, that one is left out.
    var free: Bool { lock.lock(); defer { lock.unlock() }; if busy >= 2 { leftOut += 1 }; return busy < 2 }
    private func fit() {
        let s = CGSize(width: (view.bounds.width * fine).rounded(), height: (view.bounds.height * fine).rounded())
        if s.width > 8, view.drawableSize != s { view.drawableSize = s }
    }
    /// How the last second went: milliseconds of work for each picture, pictures drawn, pictures left out, how finely it draws.
    func report() -> (work: Double, drawn: Int, left: Int, fine: Double) {
        lock.lock(); defer { work = 0; drawnN = 0; leftOut = 0; lock.unlock() }
        return (drawnN > 0 ? work / Double(drawnN) : 0, drawnN, leftOut, fine)
    }
    /// Once a second: adapts to how warm and how slow the phone is. Slowly back up, so that it doesn't go back and forth.
    func adapt(_ ms: Double, _ hot: ProcessInfo.ThermalState) {
        let now = CACurrentMediaTime(), most = hot == .critical ? 1.0 : hot == .serious ? 1.25 : 1.5
        if ms > 9 || fine > most { fine = max(1, min(most, fine - 0.25)); calmSince = now } else if ms < 5, fine < most, now - calmSince > 20 { fine += 0.25; calmSince = now }
    }
    func draw(in view: MTKView) {
        // Two pictures are still being worked on: leave this one out, rather than making everything else wait.
        lock.lock(); let full = busy >= 2; lock.unlock()
        guard !full else { return }
        fit()
        guard let p = held?.0, let cache, let pipeline, let glass, let light = texture(cache, p, 0, .r8Unorm), let colour = texture(cache, p, 1, .rg8Unorm),
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = commands?.makeCommandBuffer(), let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let w = Float(view.bounds.width), h = Float(view.bounds.height), cw = Float(CVPixelBufferGetWidth(p)), ch = Float(CVPixelBufferGetHeight(p))
        let c = max(w / cw, h / ch)
        var v = Values()
        v.fit = [h / 2 / (c * cw), h / 2 / (c * ch)]
        v.size = SIMD2(repeating: Float(view.drawableSize.height) / 2)
        v.asp = w / h
        v.t = Float(CACurrentMediaTime().truncatingRemainder(dividingBy: 97))
        v.half = [w / 2, h / 2]
        (v.expo, v.dead, v.glow, v.haze, v.low, v.fall) = (look.expo, look.dead, look.glow, look.haze, look.low, look.fall)
        (v.beat, v.punch, v.daze, v.crack, v.turn, v.zoom) = (look.beat, look.punch, look.daze, look.crack, look.turn, max(0.2, look.size))
        v.clear = look.clear; v.lift = look.lift; v.even = Float(held?.2 ?? 1)
        (v.smear, v.sway, v.move) = (look.smear, look.sway, look.move)
        let ghost = ghosts[look.face]
        if let ghost, look.ghost.w > 0 { (v.gx, v.gy, v.gs, v.ga) = (look.ghost.x, look.ghost.y, look.ghost.z, look.ghost.w); v.gw = Float(ghost.width) / Float(ghost.height) * (look.mirror ? -1 : 1); v.gone = look.gone; v.front = look.front ? 1 : 0 }
        e.setRenderPipelineState(pipeline)
        e.setFragmentBytes(&v, length: MemoryLayout<Values>.stride, index: 0)
        e.setFragmentTexture(CVMetalTextureGetTexture(light), index: 0)
        e.setFragmentTexture(CVMetalTextureGetTexture(colour), index: 1)
        e.setFragmentTexture(glass, index: 2); e.setFragmentTexture(ghost ?? glass, index: 3)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
        lock.lock(); busy += 1; lock.unlock()
        buffer.addCompletedHandler { [weak self] b in withExtendedLifetime((light, colour, p)) {}; guard let self else { return }; self.lock.lock(); self.busy -= 1; self.drawnN += 1; self.work += (b.gpuEndTime - b.gpuStartTime) * 1000; self.lock.unlock() }      // keep the picture until it is drawn
        // Shown in the same moment as the circles, so a circle never trails its light.
        buffer.commit(); buffer.waitUntilScheduled(); drawable.present()
    }
    private func texture(_ cache: CVMetalTextureCache, _ p: CVPixelBuffer, _ plane: Int, _ format: MTLPixelFormat) -> CVMetalTexture? {
        var t: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, p, nil, format, CVPixelBufferGetWidthOfPlane(p, plane), CVPixelBufferGetHeightOfPlane(p, plane), plane, &t)
        return t
    }

    static let common = """
    #include <metal_stdlib>
    using namespace metal;
    struct Out { float4 at [[position]]; float2 v; };
    vertex Out corner(uint i [[vertex_id]]) { float2 a = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1); return { float4(a, 0, 1), a }; }
    static float rnd(float2 p) { p = fract(p * float2(443.897, 441.423)); p += dot(p, p.yx + 19.19); return fract((p.x + p.y) * p.x); }
    static float noise(float2 p, float k) { float2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
      return mix(mix(rnd(i * k), rnd((i + float2(1, 0)) * k), f.x), mix(rnd((i + float2(0, 1)) * k), rnd((i + float2(1, 1)) * k), f.x), f.y); }

    """
    private static let source = """
    struct Values { float2 fit, smear, size, move, half_, sway; float asp, t, expo, dead, glow, haze, low, fall, beat, punch, daze, crack, turn, zoom, clear, lift, gx, gy, gs, ga, gw, gone, front, even; };
    struct Cam { texture2d<float> y, c; float2 fit;
      float light(float2 p) { constexpr sampler s(filter::linear, address::clamp_to_edge); return y.sample(s, float2(.5 + p.x * fit.x, .5 - p.y * fit.y)).r; }
      float3 at(float2 p) { constexpr sampler s(filter::linear, address::clamp_to_edge); float2 u = float2(.5 + p.x * fit.x, .5 - p.y * fit.y);
        float l = y.sample(s, u).r; float2 q = c.sample(s, u).rg - .5; return saturate(float3(l + 1.5748 * q.y, l - .1873 * q.x - .4681 * q.y, l + 1.8556 * q.x)); } };
    fragment float4 lens(Out in [[stage_in]], constant Values &u [[buffer(0)]], texture2d<float> ty [[texture(0)]], texture2d<float> tc [[texture(1)]], texture2d<float> tg [[texture(2)]], texture2d<float> tm [[texture(3)]]) {
      Cam cam = { ty, tc, u.fit };
      // The whole picture is pushed, turned and scaled when you shoot or get hit.
      float2 px = float2(in.v.x, -in.v.y) * u.half_ - u.move; float cs = cos(u.turn), sn = sin(u.turn);
      px = float2(cs * px.x + sn * px.y, -sn * px.x + cs * px.y) / u.zoom; float2 v = float2(px.x, -px.y) / u.half_;
      float2 p = float2(v.x * u.asp, v.y); float r = dot(p, p); float fa = u.fall * 1.36;
      float2 q = float2x2(float2(cos(fa), sin(fa)), float2(-sin(fa), cos(fa))) * p / (1. + .85 * u.fall) * (1. + .34 * r) / 1.27;
      constexpr sampler gs(filter::linear, address::clamp_to_edge); float3 k = tg.sample(gs, float2(v.x * .5 + .5, .5 - v.y * .5)).rgb;
      q += (float2(k.b, fract(k.b * 7.3)) - float2(.502, .665)) * step(.02, abs(k.b - .502)) * .05 * u.crack; q += u.sway;      // broken glass: each splinter shows the room a little shifted
      float m0 = pow(pow(abs(v.x), 3.) + pow(abs(v.y), 3.), 1. / 3.);
      float rim = smoothstep(.55, 1.15, m0); float2 fringe = q * (r * .009 + rim * .02); float3 c = 0; int n = u.punch > .03 || length(u.smear) > .006 ? 6 : 3;      // standing still, three are enough
      for (int i = 0; i < n; i++) { float f = float(i) / float(n - 1) - .5; float2 s = q * (1. + f * (rim * .085 + u.punch * (.05 + .16 * r))) + u.smear * f; c += float3(cam.at(s - fringe).r, cam.at(s).g, cam.at(s + fringe).b); }
      c /= float(n);
      if (u.daze > .01) { float2 d = float2(sin(u.t * 1.9), .35 * cos(u.t * 1.3)) * .05 * u.daze; c = mix(c, (cam.at(q + d) + cam.at(q - d)) * .5, .6 * min(1., u.daze * 1.4)); }      // seeing double after a hit
      float2 e = 1.6 / u.size;
      float near = (cam.light(q + float2(e.x, 0)) + cam.light(q - float2(e.x, 0)) + cam.light(q + float2(0, e.y)) + cam.light(q - float2(0, e.y))) * .25;
      // The monster stands in the room before the lens adds anything, so it gets the same grain, colours and dark edges as everything else.
      float ghost = 0.;
      if (u.ga > .01) { float2 g = (p - float2(u.gx, u.gy)) / u.gs; float2 at = float2(.5 + g.x / u.gw * .5, .5 - g.y * .5);
        if (all(abs(at - .5) < .5)) { float2 m = tm.sample(gs, at).rg; float2 d = float2(.05, 0);
          float room = (cam.light(q) + cam.light(q + d) + cam.light(q - d) + cam.light(q + d.yx) + cam.light(q - d.yx)) * .2;
          ghost = m.g * u.ga * mix(mix(.3, 1., smoothstep(.85, .5, room)), 1., u.front);                             // one further back is covered by what is bright in the room
          if (u.gone > 0.) ghost *= smoothstep(u.gone * 1.3 - .3, u.gone * 1.3, noise(g * 9., .031));                // hit: it falls apart
          c = mix(c, max(float3(m.r) * mix(.8, 1., room) / (1. + u.lift * .75) + (cam.light(q) - near) * .9, float3(0.)), ghost); } }     // it borrows the camera's own noise, or it would look cleaner than the room
      c += (dot(c, float3(.2126, .7152, .0722)) - near) * .55 * (1. - u.dead) * (1. - rim) * (1. - ghost);
      c = mix(c, float3(near), u.dead * .7);
      float even = mix(u.even, 1., max(ghost, smoothstep(.45, .75, dot(c, float3(.2126, .7152, .0722)))));      // the lights themselves and the monster keep their full brightness
      c *= even; c = c * (1. + u.lift) / (1. + u.lift * c);                     // in the dark: raises what is dim, and leaves bright lights as they are
      c *= u.expo * 1.18;                                            // the app's camera is set a little darker
      float l = dot(c, float3(.3, .59, .11));
      c = mix(float3(l), c, .46 - .4 * u.dead);
      c = min(c * 1.16, 1.); c = c * c * (3. - 2. * c) * .85 + c * .15;
      c += float3(-.012, .002, .02) * (1. - l) + float3(.022, .012, -.014) * l; if (u.clear > 0.) { float3 raw = cam.at(q) * even; raw = raw * (1. + u.lift) / (1. + u.lift * raw); c = mix(c, min(raw * u.expo * 1.18, 1.), u.clear); } c = mix(c, float3(l * 1.05 + .05, l * .42, l * .27), u.low * .62);
      c = c * (1. - k.g * .7 * u.crack) + k.r * u.crack * (.1 + .5 * l);                                         // cracks catch the light
      c = max(c, float3(.018, .022, .026));
      if (u.haze > .01) { float f = noise(p * 2.3 + float2(u.t * .13, -u.t * .35), .017); c = mix(c, max(c, float3(.52, .5, .47)), u.haze * (1. - u.clear) * (.25 + .5 * f) * smoothstep(1.3, -.9, p.y) * .55); }      // smoke only shows on what is darker: over a bright wall every shot would darken the screen, and that is a flash too
      float m = length((p - float2(.1, -.95)) * float2(1., .8)); float mz = u.glow * exp(-m * m * 3.2), lz = min(1., dot(c, float3(.3, .59, .11)));
      c = mix(c, c * float3(1.25, .86, .5), mz * lz) + float3(1., .66, .3) * mz * (1. - lz);                      // your shot lights the room: adds light where it is dark, colours what is bright already
      float band = max(smoothstep(.62, .78, v.y), smoothstep(-.70, -.80, v.y)) * (1. - u.clear * .5); c *= 1. - .62 * band * smoothstep(.35, .8, dot(c, float3(.3, .59, .11)));      // white behind the white text is held back. Dark pictures stay as they are
      float g = rnd(in.at.xy * .0131 + fract(u.t * 7.13)) - .5; c += g * (.045 + .045 * (1. - l)) * (1. - u.clear);
      c *= 1. - .5 * (1. - u.clear) * smoothstep(.34, 1.2, r) - (u.low * .25 + u.beat * .34) * smoothstep(.2, 1., r);
      c *= max(float3(u.clear), smoothstep(float3(1.2, 1.165, 1.15), float3(1.11, 1.055, 1.045), float3(m0))) * (1. - .4 * u.dead);
      return float4(c, 1.);
    }
    """
}
