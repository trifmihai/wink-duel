import SwiftUI

/// The option you just tapped in the Lab: before and now, side by side.
struct Try: Equatable { let o: Opt, was: Int, now: Int, at = Date() }

/// Two small copies of the play screen. The same thing happens in both, again and again: they appear, you fire, it hits or misses. Only the option differs.
/// Nothing in here flashes more than once in a round of 2.8 seconds.
struct TryView: View {
    let t: Try, close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var calm
    private static let long = 2.8
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(t.o.info.title).font(.mono(13, "SemiBold")).lineLimit(1).minimumScaleFactor(0.7); Spacer(); Button("Hide", action: close).font(.mono(13)).foregroundStyle(Color.dim).frame(minWidth: 56, minHeight: 32) }
            HStack(alignment: .top, spacing: 10) { side(t.now == t.o.normal ? "BEFORE" : t.was == t.o.normal ? "NORMAL" : "BEFORE", t.was, false); side("NOW", t.now, true) }
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 8).frame(maxWidth: 560).frame(maxWidth: .infinity)
        .background(Color(red: 0.06, green: 0.06, blue: 0.07).ignoresSafeArea()).overlay(alignment: .top) { Rectangle().fill(Color.edge).frame(height: 1) }
    }
    private func side(_ head: String, _ v: Int, _ now: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(head): \(t.o.info.names[v])").font(.mono(11, "SemiBold")).foregroundStyle(now ? Color.hot : .dim).lineLimit(1).minimumScaleFactor(0.7)
            TimelineView(.animation) { c in
                Canvas { g, size in Stage(o: t.o, v: v, calm: calm, at: max(0, c.date.timeIntervalSince(t.at)).truncatingRemainder(dividingBy: Self.long)).draw(&g, size) }
            }
            .frame(height: 128).clipShape(RoundedRectangle(cornerRadius: 4)).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(now ? Color.hot.opacity(0.8) : .edge, lineWidth: now ? 1.5 : 1))
            Text(t.o.says(v)).font(.mono(11)).foregroundStyle(Color.dim).lineSpacing(2).lineLimit(3).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    struct Stage {
        let o: Opt, v: Int, calm: Bool, at: Double
        private let shot = 1.1
        /// What this side shows of an option: the choice if it is the option you tapped, else what is normal.
        private func pick(_ x: Opt) -> Int { x == o ? v : x.normal }
        private var since: Double { at - shot }
        private var misses: Bool { o == .miss || o == .help }

        func draw(_ g: inout GraphicsContext, _ s: CGSize) {
            let W = Double(s.width), H = Double(s.height), mx = W / 2, my = H / 2, one = W / 118
            let full = Path(CGRect(x: 0, y: 0, width: W, height: H)), hot = Color.hot, white = Color.white
            func spot(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
            func line(_ x: Double, _ y: Double, _ parts: [[(Double, Double)]]) -> Path {
                Path { q in for part in parts { for (n, e) in part.enumerated() { let to = CGPoint(x: x + e.0, y: y + e.1); if n == 0 { q.move(to: to) } else { q.addLine(to: to) } } } }
            }
            func text(_ on: GraphicsContext, _ t: String, _ x: Double, _ y: Double, _ size: Double, _ c: Color) {
                let lines = t.split(separator: "\n").map(String.init), step = size * 1.25, top = y - step * Double(lines.count - 1) / 2
                for (n, l) in lines.enumerated() { on.draw(Text(l).font(.mono(CGFloat(size), "Bold")).foregroundColor(c), at: CGPoint(x: x, y: top + step * Double(n))) }
            }
            if let big = words { g.fill(full, with: .color(Color(white: 0.09))); text(g, big.0, mx, my, Double(big.1), .ink); return }

            if o == .fall, since > 0.5, v == 0 { g.fill(full, with: .color(Color(white: 0.09))); text(g, "RESULT", mx, my, 18, white); return }

            // the room
            var light = 0.3
            if o == .night { light = v == 1 ? 0.42 : 0.07 } else if pick(.view) == 2 { light = 0.5 } else if pick(.view) == 1 { light = 0.4 }
            let wall = pick(.view) == 0 ? Color(red: light * 0.86, green: light, blue: light * 0.94) : Color(white: light)
            g.fill(full, with: .color(wall)); g.fill(full, with: .linearGradient(Gradient(colors: [Color.clear, Color.black.opacity(0.5)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: H)))
            // your own shot pushes the picture up
            var w = g
            if since > 0, !calm { let push: Double = [0, 0.5, 1][pick(.recoil)]; let up: Double = exp(-since * 7) * sin(min(since * 22, Double.pi)); w.translateBy(x: 0, y: CGFloat(16 * push * up)) }
            for x in [0.12, 0.86] { w.fill(Path(CGRect(x: W * x - 9 * one, y: 14, width: 18 * one, height: H)), with: .color(Color.black.opacity(0.22))) }
            // someone, with their flash
            var px = mx, late = 0.0
            if !calm { if o == .smooth { px = mx + sin(at * 4.4) * 20 * one; late = [0, 1.5, 6][v] * cos(at * 4.4) * one } else if o == .pace { let pace: Double = [0, 0.5, 1, 2.2, 4][v]; px = mx + sin(at * 2.24 * pace) * 14 * one } else { px = mx + sin(at * 2.24) * 5 * one } }
            let suit = Color(white: o == .night && v == 0 ? 0.12 : 0.17)
            w.fill(Path(ellipseIn: CGRect(x: px - 7 * one, y: my - 33 * one, width: 14 * one, height: 16 * one)), with: .color(suit))
            w.fill(Path(roundedRect: CGRect(x: px - 13 * one, y: my - 17 * one, width: 26 * one, height: 72 * one), cornerRadius: 8), with: .color(suit))
            let lamp: Double = [3.0, 4.2, 6.0, 8.0][pick(.flash)] * one
            w.fill(spot(px, my, lamp * 2), with: .color(white.opacity(0.18))); w.fill(spot(px, my, lamp), with: .color(white))

            // the circle
            let size: Double = [0.75, 1, 1.3, 1.607][pick(.size)], r = 24 * one * size, cx = px - late, cy = my
            let from: Double = o == .proof ? [0.25, 0.5, 0.95][v] : 0.15, found = at > from, proven = o != .early || at > 1.5
            let beside = o == .help && v > 0, hits = since > 0 && (!misses || beside)
            let twice = v == 1 && (o == .middle || o == .last || o == .revenge), damage: Int = o == .finale && v == 1 ? 100 : [100, 50, 34, 25][pick(.hits)] * (twice ? 2 : 1)
            if found, proven || v != 2, o != .dead {
                let style = pick(.ring), slip = o == .miss && v < 2 && since > 0 && since < 0.4
                var h = w; if slip, !calm { h.translateBy(x: CGFloat(sin(since * 62) * 5 * (1 - since / 0.4)), y: 0) }
                var ring = spot(cx, cy, r)
                if style == 2 { let l = r * 0.5; ring = line(cx, cy, [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)].map { a, b in [(a * (r - l), b * r), (a * r, b * r), (a * r, b * (r - l))] }) }
                if style == 0, !slip { h.stroke(ring, with: .color(hot.opacity(0.35)), lineWidth: 8) }
                let open = slip || (!proven && v == 0), dash: [CGFloat] = open ? [CGFloat(r * 0.5), CGFloat(r * 0.28)] : []
                h.stroke(ring, with: .color(slip ? white : hot), style: StrokeStyle(lineWidth: style == 1 ? 1.4 : 3.2, dash: dash))
                if beside { let far: Double = v == 1 ? 1.35 : 1.8; h.stroke(spot(cx, cy, r * far), with: .color(white.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 4])) }
                if o == .middle, v == 1 { h.fill(spot(cx, cy, r * 0.35), with: .color(hot.opacity(0.55))) }
                // their life, in 4 pieces
                if pick(.secret) == 0 {
                    let left = hits ? max(0, 100 - damage) : 100, pieces = (left + 24) / 25
                    for i in 0..<4 {
                        let a = -Double.pi / 2 + 0.12 + Double(i) * Double.pi / 2, b = a + Double.pi / 2 - 0.24
                        let arc = Path { q in q.addArc(center: CGPoint(x: cx, y: cy), radius: CGFloat(r + 6), startAngle: .radians(a), endAngle: .radians(b), clockwise: false) }
                        h.stroke(arc, with: .color(white.opacity(i < pieces ? 0.95 : 0.25)), lineWidth: 2.5)
                    }
                }
                if hits, since < 0.7 {
                    if pick(.hit) == 0 { h.fill(spot(cx, cy, r * min(1, 0.3 + since * 8)), with: .color(hot.opacity(max(0, 0.8 - since * 1.6)))) }
                    if pick(.hit) < 2 { text(h, "-\(damage)", cx, cy - 8 - since * 18, 15, white) }
                }
            }
            if o == .eyes, v == 1 {
                for (x, y) in [(px, my), (W * 0.14, 26.0), (W * 0.88, 40.0)] { g.stroke(Path(CGRect(x: x - 5, y: y - 5, width: 10, height: 10)), with: .color(Color(white: 0.8)), lineWidth: 1.2) }
                text(g, "60 pictures/s  3 lights", mx, H - 9, 8, white)
            }

            // your aim: beside them when this is about missing
            let ax = misses ? mx + 29 * one : mx, dot = pick(.dot)
            if dot < 2 { g.fill(spot(ax, my, dot == 1 ? 4 : 2.2), with: .color(hot)) }
            if dot == 2 { g.stroke(line(ax, my, [[(4, 0), (11, 0)], [(-4, 0), (-11, 0)], [(0, 4), (0, 11)], [(0, -4), (0, -11)]]), with: .color(hot), lineWidth: 2) }
            if hits, since < 0.35 { g.stroke(line(ax, my, [[(8, 8), (15, 15)], [(-8, 8), (-15, 15)], [(8, -8), (15, -15)], [(-8, -8), (-15, -15)]]), with: .color(white.opacity(1 - since / 0.35)), lineWidth: 2) }
            if misses, v == 0, since > 0, since < 0.7 { text(g, "MISS", ax, my + 28 + since * 12, 12, white.opacity(1 - since / 0.7)) }

            // what happens to you
            if o == .hurt, since > 0 {
                let f = max(0, 1 - since / 1.5)
                if v < 2 { g.fill(full, with: .radialGradient(Gradient(colors: [Color.clear, Color(red: 0.6, green: 0.03, blue: 0.02).opacity(0.9 * f)]), center: CGPoint(x: mx, y: my), startRadius: CGFloat(H * 0.28), endRadius: CGFloat(W * 0.62))) }
                if v != 1 {
                    var glass: [[(Double, Double)]] = []
                    for i in 0..<9 { let n = Double(i) * 0.7, k = 18 + Double(i * 37 % 26); glass.append([(0, 0), (cos(n) * k * 0.6, sin(n) * k * 0.5), (cos(n + 0.2) * k, sin(n + 0.2) * k)]) }
                    g.stroke(line(W * 0.8, H * 0.22, glass), with: .color(white.opacity(0.75)), lineWidth: 1)
                }
            }
            if o == .fall, since > 0 { text(g, "YOU WIN", mx, H - 14, 11, white) }
            if o == .dead, since > 0 { g.fill(full, with: .color(v == 0 ? Color(red: 1, green: 0, blue: 0) : Color(red: 0.55, green: 0, blue: 0).opacity(0.62))); text(g, "7", mx, my, 34, white) }
            if o == .arrow, v == 1 { g.stroke(line(mx, 12, [[(-7, 8), (0, 0), (7, 8)]]), with: .color(white), lineWidth: 3); text(g, "RELOAD", mx, 32, 9, white) }
            if o == .text { text(g, "Life! First to shoot it gets it.", mx, H - 14, v == 1 ? 9.5 : 6.5, white) }
            if o == .steal {
                let life = since > 0 && v == 1 ? 0.6 : 0.5; g.fill(Path(CGRect(x: 10, y: H - 12, width: (W - 20) * life, height: 5)), with: .color(white))
                if since > 0, v == 1 { text(g, "+10 life", mx, H - 22, 10, Color(red: 0.33, green: 0.88, blue: 0.5)) }
            }
            if o == .last { text(g, since > 0 ? "0" : "1", W - 14, H - 14, 16, white) }
            if o == .finale { text(g, "0:\(24 - Int(at))", mx, 12, 13, white) }
            if o == .revenge { text(g, "They got you", mx, 11, 9, white) }
        }
        /// Rules without a picture: the number or word itself.
        private var words: (String, CGFloat)? {
            switch o {
            case .end: return (["1\nkill", "3\nkills", "5\nkills", "1:00", "2:00", "3:00", "5:00"][v], 26)
            case .bullets: let n = [6, 10, 20, 0][v], left = n - min(n, Int(at * 3)); return (n == 0 ? "∞" : (0..<n).map { ($0 > 0 && $0 % 5 == 0 ? "\n" : "") + ($0 < left ? "●" : "○") }.joined(), n == 0 ? 44 : 17)
            case .reload: return (["▲\nraise", "▼\nlower", "\(max(1, 3 - Int(at)))"][v], v == 2 ? 44 : 24)
            case .load: let left = max(0, 2.4 - at); return ([left > 0 ? String(format: "◔ %.1f", left) : "●", at < 0.4 ? "0" : "15", left > 0 ? String(format: "RELOADING\n%.1f", left) : "LOADED"][v], v == 2 ? 18 : 28)
            case .rate: let n = [6, 7, 3, 2][v], on = Int(at * Double(n)); return (String(repeating: "|", count: min(14, on)), 22)
            case .out: return ("\(max(1, [5, 8, 12][v] - Int(at)))", 48)
            case .up: return (["shake", "tap tap", "shake\n+ tap", "wait"][v], 22)
            case .safe: return (["—", "2 s", "4 s", "until\nyou fire"][v], v == 3 ? 20 : 34)
            case .life: return (["none", "✚", "✚ ✚ ✚"][v], 28)
            case .bang: return (["none", "after 2\nkills or\ndeaths", "from the\nstart"][v], 18)
            case .blind: return (at > 0.3 && at < 0.3 + Double(v + 1) * 0.75 ? "can’t see" : "…", 20)
            case .monster: return (["—", "?", "stands,\nthen\nscreams", "don’t\nlook\naway", "closer\nwith each\nflash", "on the\nfloor", "listen"][v], 18)
            case .heal: return (v == 1 ? "\(min(100, 50 + Int(at * 9))) life" : "50 life", 24)
            case .prize: return (["—", "+25\nlife", "20\nbullets"][v], 26)
            case .start: return (["3", "10", "20"][v], 48)
            case .titles: return (v == 1 ? "“Trigger\nhappy”" : "—", 20)
            case .range: return (v == 1 ? "test\nno damage" : "match", 20)
            case .sun: return (["☀︎ → darker", "☀︎", "always\ndarker"][v], 20)
            case .day: return (["☀︎ on\n☾ off", "always\non", "always\noff"][v], 20)
            case .record: return (v == 1 ? "▒▓█▓▒\nin the log" : "—", 20)
            case .speed: return (["30", "60", "120"][v] + "\npictures", 24)
            case .mirror: return (v == 1 ? "mirror\ncounts" : "mirror\ndoesn’t", 20)
            case .hold: return (v == 1 ? String(repeating: "|", count: min(14, Int(at * 6))) : at > 0.3 ? "|" : "", 22)
            case .touch: return (["off", "hits only", "light", "full"][v], 24)
            case .voice: return (["—", "“You died.”", "“You died.”\n“Empty.”"][v], 17)
            case .heart: return (v == 1 ? (at.truncatingRemainder(dividingBy: 0.9) < 0.25 ? "♥" : "♡") : "—", 40)
            case .more: return (v == 1 && at > 0.3 ? "Sam wants\none more.\nI’m in" : "play\nagain", 18)
            case .sense: return (v == 1 ? "tick" : "—", 30)
            case .loud: let n = v == 0 ? 0 : min(3, 1 + Int(at / 0.93)); return (["bang\nbang\nbang", "BANG", "bang", "bang"][n], [18, 38, 24, 12][n])
            case .clear: return (v == 0 ? "white\n1 s" : at < 1.4 ? "phone ▼\nwhite" : at < 2.1 ? "phone ▲\nwhite" : "phone ▲\nyou see", 20)
            case .cat: return (v == 0 ? "—" : at < 1.5 ? "fssss" : "▲▲ hit\n▼▼ hit\n▲▼ safe", 20)
            default: return nil
            }
        }
    }
}

extension Opt {
    /// One line: what this choice does to a match.
    func says(_ v: Int) -> String {
        switch self {
        case .hits: return ["One hit and they’re out.", "Two hits.", "Three hits.", "Four hits: 25 life each."][v]
        case .bullets: return v == 3 ? "You never reload." : "You reload after \([6, 10, 20][v]) shots."
        case .size: return ["Harder to hit.", "As it is meant.", "Easier to hit.", "Much easier to hit."][v]
        case .help: return ["Beside is beside.", "Up to the dotted line counts. Good for beginners.", "Even far beside counts."][v]
        case .middle: return v == 1 ? "50 life for a hit in the middle." : "25 life wherever you hit."
        case .proof: return ["Appears first, more often wrong.", "Fast and safe.", "Appears last, almost never wrong."][v]
        case .early: return ["Open until it’s certain.", "Always closed.", "Nothing until it’s certain."][v]
        case .flash: return ["Cooler phone, seen less far.", "Cool enough for a long match.", "Seen farther, warmer phone.", "Farthest. Gets hot, and can switch off."][v]
        case .smooth: return ["Sticks to the light, trembles a little.", "Sticks, without the tremble.", "Calmer, but lags behind."][v]
        case .pace: return ["It stays in one place.", "Easy to follow.", "Drifts slowly around.", "Harder to stay on.", "Darts from side to side."][v]
        case .recoil: return ["The picture stays still.", "A small push.", "A strong push."][v]
        case .view: return ["Dark edges and a dirty lens.", "Less dirt and dark.", "The plain camera."][v]
        case .night: return v == 1 ? "You see the room." : "As dark as it is."
        case .hurt: return ["Red edge and broken glass.", "Red edge.", "Broken glass."][v]
        case .dead: return ["Your face lights up red.", "You still see the room."][v]
        case .monster: return ["Nobody is there.", "You never know which one.", "Stands there, then it’s in your face.", "It never moves while you watch.", "You see it only when you flash.", "Low, and fast.", "You hear it first."][v]
        case .touch: return ["You feel nothing.", "Hits, reload, knockouts.", "Everything, softly.", "Everything."][v]
        case .more: return v == 1 ? "One tick for the others, once." : "Nobody is told."
        case .fall: return v == 1 ? "4 seconds before the result." : "The result comes after a second."
        case .load: return ["No box. The ring around the dot is red when empty, fills up yellow with the seconds beside it, and turns green when loaded.", "Raise the phone and it’s loaded. No wait.", "The same ring, and a small box that says it in words."][v]
        case .kinds: return v == 1 ? "Everyone picks a class." : "Everyone is the same."
        case .last: return v == 1 ? "50 life with the last bullet." : "Every bullet is the same."
        case .revenge: return v == 1 ? "Your first hit back: 50 life." : "Every hit is the same."
        case .steal: return v == 1 ? "You get 10 life for each hit." : "Hits don’t heal you."
        case .sense: return v == 1 ? "You feel it when you’re on them." : "Only the dot shows it."
        case .loud: return v == 1 ? "Here, next room, far away." : "Every shot sounds the same."
        case .clear: return v == 1 ? "Hiding your phone doesn’t end it." : "It ends by itself."
        case .cat: return v == 1 ? "Same as them: hit. The other way: safe." : "Only flashbangs."
        case .finale: return v == 1 ? "One hit knocks out at the end." : "Always the same."
        default: return ""
        }
    }
}

extension Game {
    /// How the option you just picked sounds and feels. One moment of a match, never more.
    func demo(_ o: Opt, _ v: Int) {
        demos += 1; let turn = demos          // another tap ends this one
        func then(_ from: Double, _ f: @escaping () -> Void) { if from <= 0 { f() } else { DispatchQueue.main.asyncAfter(deadline: .now() + from) { if self.demos == turn, !self.playing { f() } } } }
        func sing(_ n: String, _ g: Float = 1, _ from: Double = 0) { then(from) { self.sound.play(n, g) } }
        func hit(_ from: Double = 1.1) { fire(from); then(from + 0.055) { self.haptics.play(.hit) }; sing("hit", 1, from + 0.055) }
        func fire(_ from: Double = 1.1) { sing("shot", 1, from); sing("kick", 1, from); then(from) { self.haptics.play(.shot) } }
        func feel(_ k: Haptics.Kind, _ from: Double = 0) { then(from) { self.haptics.play(k) } }
        guard !playing else { return feel(.tick) }                         // in the middle of a match, no shots that nobody fired
        sound.hush()
        switch o {
        case .hits, .size, .middle, .hit, .ring, .dot, .secret, .recoil, .last, .revenge, .steal, .finale, .proof, .early: hit()
        case .miss: fire()
        case .more: if v == 1 { sing("tick", 1.4, 0.3); feel(.tick, 0.3) }
        case .fall: hit(); sing("knockout", 1, 1.17); feel(.knockout, 1.17)
        case .help: if v > 0 { hit() } else { fire() }
        case .rate: for i in 0..<([6, 7, 3, 2][v]) { fire(Double(i) / Double([6, 7, 3, 2][v])) }
        case .hold: for i in 0..<(v == 1 ? 6 : 1) { fire(0.3 + Double(i) / 6) }
        case .bullets: if v < 3 { sound.play("empty", 1); feel(.dry) } else { fire(0) }
        case .reload, .load: sing("reload", 1, 0.2); feel(.reload, 0.2)
        case .hurt: sing("hurt", 1, 1.1); sing("pain", 1, 1.2); if v != 1 { sing("crack", 1, 1.13) }; feel(.hurt, 1.1)
        case .dead, .out, .up: sing("down", 1, o == .dead ? 1.1 : 0); sing("death", 1, o == .dead ? 1.16 : 0.06); feel(.out, o == .dead ? 1.1 : 0)
        case .safe: sound.play("revive"); feel(.revive)
        case .life, .heal, .prize: if v > 0 { sound.play("pickup"); feel(.revive) }
        case .monster: if v > 0 { sing("creak", 1, 0.3) }
        case .bang, .blind: if o == .blind || v > 0 { sing("flashbang", 0.6, 0.3); sing("ringing", 0.6, 0.42); feel(.bang, 0.3) }
        case .touch: feel(.shot); feel(.hit, 0.35); feel(.hurt, 0.9)
        case .voice: if v > 0 { sound.speak(v == 2 ? "You died. Empty." : "You died.") }
        case .heart: if v == 1 { for i in 0..<3 { sing("heart", 1, Double(i) * 0.9); feel(.beat, Double(i) * 0.9) } }
        case .sense: if v == 1 { feel(.tick, 0.3); feel(.tick, 1.3) }
        case .loud: sing(v == 1 ? "near" : "far", 1, 0.1); sing("far", v == 1 ? 0.55 : 1, 1); sing(v == 1 ? "away" : "far", 1, 1.9)
        case .clear: sing("flashbang", 0.6, 0.3); sing("ringing", 0.6, 0.42); feel(.bang, 0.3)
        case .cat: if v == 1 { sound.fizz(1); for i in 0..<7 { feel(.fizz, Double(i) * 0.2) }; sing("flashbang", 0.5, 1.5) }
        default: sound.play("tick", 1); feel(.tick)
        }
    }
}
