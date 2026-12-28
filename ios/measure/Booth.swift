import CoreVideo
import Network
import SwiftUI

/// Only in the measuring copy that patch.py makes: shows every state of the app one after the other, standing still, and writes down where everything is.
/// The game itself doesn't contain this file.
final class Booth: ObservableObject {
    static let model = Booth()
    static let folder = Rehearsal.value("-folder") ?? NSTemporaryDirectory(), probing = Rehearsal.value("-probe") == "1", only = Rehearsal.value("-only")
    static let finder = Finder()
    @Published var n = 0
    @Published var cover = false
    static var tab = 0, group = Opt.Group.match, part = Sounds.Part.gun, sounds = false, tried: Try?, moment = 1.35
    static var pressed = false, patient = false, asking = false, battery: Int?, left = 0.62, bare = false
    static var hurt = 0.0, miss = false, mark = 0, strike = false, lamp = true
    static var frame = 0

    static func reset(_ g: Game) {
        tab = 0; group = .match; part = .gun; sounds = false; tried = nil; moment = 1.35; pressed = false; patient = false; asking = false; battery = nil; left = 0.62; bare = false
        hurt = 0; miss = false; mark = 0; strike = false; finder.duels = []; finder.blocked = false
        UserDefaults.standard.removeObject(forKey: "matches"); g.stageReset()
    }
    static func found(_ names: [String]) { finder.duels = names.enumerated().map { Link.Found(id: "\($0.offset)", name: $0.element, endpoint: NWEndpoint.hostPort(host: "127.0.0.1", port: 9)) } }

    // ---- what is on the screen
    struct Item { var kind: String, text = "", font = "", size = 0.0, colour = "", spacing = 0.0, track = 0.0, align = "", lines = 0, least = 1.0, lean = false }
    static func hex(_ c: Color) -> String { hex(UIColor(c)) }
    static func hex(_ c: UIColor) -> String { var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0; c.getRed(&r, green: &g, blue: &b, alpha: &a); return String(format: "%.4f %.4f %.4f %.4f", r, g, b, a) }
    static func hex(_ c: CGColor?) -> String? { c.flatMap { $0.alpha == 0 ? nil : hex(UIColor(cgColor: $0)) } }
    static func box(_ l: CALayer, _ top: CALayer) -> [Double] { let f = l.convert(l.bounds, to: top); return [f.minX, f.minY, f.width, f.height].map { (Double($0) * 1000).rounded() / 1000 } }
    static func path(_ p: CGPath?, _ l: CALayer, _ top: CALayer) -> String {
        guard let p else { return "" }
        var s = ""
        func at(_ q: CGPoint) -> String { let c = l.convert(q, to: top); return String(format: "%.2f %.2f", c.x, c.y) }
        p.applyWithBlock { e in let q = e.pointee.points; switch e.pointee.type { case .moveToPoint: s += "M\(at(q[0])) "; case .addLineToPoint: s += "L\(at(q[0])) "; case .addQuadCurveToPoint: s += "Q\(at(q[0])) \(at(q[1])) "; case .addCurveToPoint: s += "C\(at(q[0])) \(at(q[1])) \(at(q[2])) "; case .closeSubpath: s += "Z "; @unknown default: break } }
        return s
    }
    static func layers(_ l: CALayer, _ top: CALayer, _ seen: Double, _ out: inout [[String: Any]]) {
        guard !l.isHidden, l.opacity > 0.001 else { return }
        let o = seen * Double(l.opacity); var d: [String: Any] = [:]
        if let c = hex(l.backgroundColor) { d["fill"] = c }
        if l.borderWidth > 0, let c = hex(l.borderColor) { d["border"] = c; d["borderWidth"] = Double(l.borderWidth) }
        if l.shadowOpacity > 0 { d["shadow"] = [hex(l.shadowColor) ?? "", Double(l.shadowOpacity), Double(l.shadowRadius)] as [Any] }
        if let s = l as? CAShapeLayer, s.path != nil {
            d["path"] = path(s.path, l, top); d["fill"] = hex(s.fillColor); d["stroke"] = hex(s.strokeColor); d["lineWidth"] = Double(s.lineWidth); if let p = s.lineDashPattern { d["dash"] = p.map { $0.doubleValue } }; d["cap"] = s.lineCap.rawValue
        }
        if let g = l as? CAGradientLayer { d["gradient"] = (g.colors as? [CGColor] ?? []).map { hex($0) ?? "0 0 0 0" }; d["locations"] = g.locations?.map { $0.doubleValue } ?? []; d["points"] = [g.startPoint.x, g.startPoint.y, g.endPoint.x, g.endPoint.y].map { Double($0) } }
        if let t = l as? CATextLayer { d["text"] = "\(t.string ?? "")"; d["size"] = Double(t.fontSize); d["font"] = (t.font as? UIFont)?.fontName ?? "\(String(describing: t.font))"; d["colour"] = hex(t.foregroundColor) }
        if l.contents != nil { d["contents"] = true }
        if !d.isEmpty { d["class"] = "\(type(of: l))"; d["frame"] = box(l, top); d["opacity"] = o; if l.cornerRadius > 0 { d["radius"] = Double(l.cornerRadius) }; if let v = l.delegate as? UIView { d["view"] = "\(type(of: v))" }; if let z = l as? CALayer, !CGAffineTransformIsIdentity(z.affineTransform()) { let m = z.affineTransform(); d["transform"] = [m.a, m.b, m.c, m.d, m.tx, m.ty].map { Double($0) } }; out.append(d) }
        for s in l.sublayers ?? [] { layers(s, top, o, &out) }
    }
    static func probes(_ v: UIView, _ top: UIView, _ out: inout [[String: Any]]) {
        if let p = v as? Probe.Mark { let i = p.item, f = p.convert(p.bounds, to: top); out.append(["kind": i.kind, "text": i.text, "font": i.font, "size": i.size, "colour": i.colour, "spacing": i.spacing, "track": i.track, "align": i.align, "lines": i.lines, "least": i.least, "lean": i.lean, "frame": [f.minX, f.minY, f.width, f.height].map { (Double($0) * 1000).rounded() / 1000 }, "own": [Double(p.bounds.width), Double(p.bounds.height)]]) }
        for s in v.subviews { probes(s, top, &out) }
    }
    static func scroller(_ v: UIView) -> UIScrollView? { if let s = v as? UIScrollView, s.contentSize.height > 1, s.bounds.height > 100 { return s }; for s in v.subviews.reversed() { if let f = scroller(s) { return f } }; return nil }
    static var windows: [UIWindow] { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.filter { !$0.isHidden } }

    @MainActor static func write(_ name: String, _ extra: [String: Any] = [:]) {
        var all: [[String: Any]] = []
        for w in windows { var p: [[String: Any]] = [], l: [[String: Any]] = []; probes(w, w, &p); layers(w.layer, w.layer, 1, &l); let s = w.safeAreaInsets; all.append(["window": "\(type(of: w))", "size": [Double(w.bounds.width), Double(w.bounds.height)], "safe": [Double(s.top), Double(s.bottom)], "items": p, "layers": l]) }
        var d = extra; d["name"] = name; d["windows"] = all
        do { try JSONSerialization.data(withJSONObject: d, options: [.sortedKeys]).write(to: URL(fileURLWithPath: "\(folder)/\(name).json")) } catch { say("FAIL \(name): \(error)") }
    }
    static func say(_ s: String) { let p = "\(folder)/notes"; if !FileManager.default.fileExists(atPath: p) { FileManager.default.createFile(atPath: p, contents: nil) }; if let f = FileHandle(forWritingAtPath: p) { f.seekToEndOfFile(); f.write(Data((s + "\n").utf8)); f.closeFile() } }
    @MainActor static func rest(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    @MainActor static func picture(_ name: String) async {
        try? name.write(toFile: "\(folder)/ask", atomically: true, encoding: .utf8)
        let end = clockMs() + 300000
        while clockMs() < end, (try? String(contentsOfFile: "\(folder)/got", encoding: .utf8)) != name { await rest(0.03) }
        if clockMs() >= end { say("FAIL no picture of \(name)") }
    }
    @MainActor static func keep(_ name: String) async { if probing { write(name) } else { await picture(name) } }

    @MainActor static func run(_ g: Game) async {
        UIView.setAnimationsEnabled(false)
        let cam = PretendCamera { p, _ in g.lens.show(p, 1000, 100) }; cam.start(); await rest(1); cam.stop(); await rest(0.2)
        var done = 0
        for s in g.stages where only == nil || only!.split(separator: ",").contains(where: { $0.hasSuffix(".") ? s.name == String($0.dropLast()) : s.name.hasPrefix($0) }) {
            reset(g); s.set(); let covers = s.name.hasPrefix("lab") || s.name.hasPrefix("sounds")
            if model.cover != covers { model.cover = covers; await rest(1) }
            model.n += 1; await rest(s.wait)
            if asking { NotificationCenter.default.post(name: Rehearsal.press, object: "ask"); await rest(1.2) }
            await keep(s.name)
            if covers, let v = windows.last(where: { scroller($0) != nil }).flatMap({ scroller($0) }), tried == nil {
                let most = v.contentSize.height + v.adjustedContentInset.bottom - v.bounds.height; var i = 1, y = v.contentOffset.y
                while y < most - 1 { y = min(most, y + v.bounds.height * 0.8); v.setContentOffset(CGPoint(x: 0, y: y), animated: false); await rest(0.35); if probing { write("\(s.name)~\(i)", ["scroll": Double(y)]) } else { await picture("\(s.name)~\(i)") }; i += 1 }
            }
            if asking { NotificationCenter.default.post(name: Rehearsal.press, object: "stay"); await rest(0.8) }
            done += 1
        }
        say("DONE \(done)")
    }
}
struct Pose { let name: String; var wait = 0.7; let set: () -> Void }

struct BoothRoot: View {
    @ObservedObject var game: Game
    @ObservedObject var model = Booth.model
    var body: some View {
        Root(game: game).id(model.n)
            .fullScreenCover(isPresented: $model.cover) { Group { if Booth.sounds { SoundsView(game: game) {} } else { LabView(game: game) {} } }.id(model.n) }
            .tint(.hot).font(.mono(13)).foregroundStyle(Color.ink)
            .task { await Booth.run(game) }
    }
}

// ---- texts and icons that know what they are. Same names as SwiftUI's, so the game's code uses them without a change.
private struct Tone: EnvironmentKey { static let defaultValue = Color.clear }
private struct Lean: EnvironmentKey { static let defaultValue = false }
private struct Track: EnvironmentKey { static let defaultValue = 0.0 }
extension EnvironmentValues { var tone: Color { get { self[Tone.self] } set { self[Tone.self] = newValue } }; var lean: Bool { get { self[Lean.self] } set { self[Lean.self] = newValue } }; var track: Double { get { self[Track.self] } set { self[Track.self] = newValue } } }
extension View {
    func foregroundStyle(_ c: Color) -> some View { environment(\.tone, c).foregroundStyle(AnyShapeStyle(c)) }
    func tracked(_ x: CGFloat) -> some View { environment(\.track, Double(x)).tracking(x) }
}
enum Fonts { static var known: [Font: (String, Double)] = [:] }
extension Font {
    static func sys(_ size: CGFloat, _ w: Font.Weight) -> Font { let f = Font.system(size: size, weight: w); Fonts.known[f] = ("system \(w == .black ? "black" : w == .bold ? "bold" : w == .medium ? "medium" : "other")", Double(size)); return f }
}
struct Probe: UIViewRepresentable {
    final class Mark: UIView { var item = Booth.Item(kind: "") }
    let item: Booth.Item
    func makeUIView(context: Context) -> Mark { let v = Mark(); v.isUserInteractionEnabled = false; v.item = item; return v }
    func updateUIView(_ v: Mark, context: Context) { v.item = item }
}
struct Text: View {
    let s: String
    init(_ s: String) { self.s = s }
    @Environment(\.font) private var font
    @Environment(\.tone) private var tone
    @Environment(\.lineSpacing) private var spacing
    @Environment(\.multilineTextAlignment) private var align
    @Environment(\.lineLimit) private var limit
    @Environment(\.minimumScaleFactor) private var least
    @Environment(\.lean) private var lean
    @Environment(\.track) private var track
    var body: some View {
        if Booth.probing { let f = font.flatMap { Fonts.known[$0] } ?? ("?", 0); SwiftUI.Text(verbatim: s).background(Probe(item: Booth.Item(kind: "text", text: s, font: f.0, size: f.1, colour: Booth.hex(tone), spacing: Double(spacing), track: track, align: "\(align)", lines: limit ?? 0, least: Double(least), lean: lean))) } else { SwiftUI.Text(verbatim: s) }
    }
}
struct Image: View {
    let name: String
    init(systemName: String) { name = systemName }
    @Environment(\.font) private var font
    @Environment(\.tone) private var tone
    var body: some View {
        if Booth.probing { let f = font.flatMap { Fonts.known[$0] } ?? ("?", 0); SwiftUI.Image(systemName: name).background(Probe(item: Booth.Item(kind: "icon", text: name, font: f.0, size: f.1, colour: Booth.hex(tone)))) } else { SwiftUI.Image(systemName: name) }
    }
}
