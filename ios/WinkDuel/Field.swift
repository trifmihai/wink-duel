import SwiftUI
import UIKit

/// The play screen under the text: the camera picture, the circles that stay on the lights, and how hits and shots push it all around.
final class Field: UIView {
    enum Kick { case shot, near, hurt }
    private let game: Game, rings = CALayer(), hurtLayer = CAGradientLayer(), red = CALayer(), force = CAShapeLayer(), forceEdge = CAShapeLayer(), dot = CAShapeLayer(), dotEdge = CAShapeLayer(), cross = CAShapeLayer(), crossEdge = CAShapeLayer(), arrow = CAShapeLayer(), arrowEdge = CAShapeLayer(), bulb = CALayer(), slip = CAShapeLayer(), slipText = CATextLayer(), safe = CALayer(), safeEdge = CALayer(), white = CALayer(), eyes = CAShapeLayer(), eyesText = CATextLayer()
    // Can I fire? See gate().
    private let gauge = CALayer(), loadEdge = CAShapeLayer(), loadBack = CAShapeLayer(), loadArc = CAShapeLayer(), loadTime = CATextLayer(), loadText = CATextLayer(), arrowText = CATextLayer()
    private var popN = 0, popAt = 0.0, arrowTurn = 0.0, arrowLoud = 0, gateWas = Gauge.none
    private enum Gauge { case none, empty, loading, loaded }
    private var aimMark = -1, holding = 0, tappedAt = 0.0, eyesAt = 0.0, eyesFrames = 0
    private var clock: CADisplayLink?, pool: [String: Ring] = [:], last = 0.0, drawn = 0.0
    private let calm = UIAccessibility.isReduceMotionEnabled
    // Springs, so movements overlap smoothly instead of restarting.
    private var x = 0.0, y = 0.0, a = 0.0, z = 0.0, vx = 0.0, vy = 0.0, va = 0.0, vz = 0.0
    private var expo = 1.0, glow = 0.0, haze = 0.0, dead = 0.0, fall = 0.0, low = 0.0, redness = 0.0, beatness = 0.0, punch = 0.0, daze = 0.0, crack = 0.0, hurtness = 0.0, breath = 0.0, sway = (0.0, 0.0)
    private var whereabouts: [Int: (CGPoint, Double, Double)] = [:], hurtAt = 0.0, moved = CGAffineTransform.identity          // where each opponent was seen last, and when
    private var blinkAt = 0.0, sore = 0.0, markAt = 0.0, markBig = false, missAt = 0.0, shade = 1.0, brightness: CGFloat?, blindTo = 0.0, whiteness = 0.0

    init(_ game: Game) {
        self.game = game
        super.init(frame: .zero)
        backgroundColor = .black; isMultipleTouchEnabled = true; clipsToBounds = true
        addSubview(game.lens.view)
        layer.addSublayer(rings)
        hurtLayer.type = .radial; hurtLayer.startPoint = CGPoint(x: 0.5, y: 0.5); hurtLayer.endPoint = CGPoint(x: 1.05, y: 1.05); hurtLayer.opacity = 0
        hurtLayer.colors = [UIColor.clear.cgColor, UIColor(red: 0.37, green: 0.03, blue: 0.01, alpha: 0.5).cgColor, UIColor(red: 0.19, green: 0.01, blue: 0, alpha: 0.95).cgColor]; hurtLayer.locations = [0.45, 0.82, 1]
        // How hard the next shot hits: an arc around the aim mark that shrinks with every hurried shot and grows back by itself. It only changes its length, never its brightness.
        for (l, wide, c) in [(forceEdge, 5.0, UIColor(white: 0, alpha: 0.45)), (force, 2.5, UIColor(white: 1, alpha: 0.9))] { l.path = UIBezierPath(arcCenter: .zero, radius: 17, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath; l.fillColor = nil; l.strokeColor = c.cgColor; l.lineWidth = wide }
        dot.lineCap = .round; dot.fillColor = UIColor(red: 1, green: 0.23, blue: 0.24, alpha: 1).cgColor
        dot.shadowColor = UIColor.red.cgColor; dot.shadowRadius = 4; dot.shadowOpacity = 1; dot.shadowOffset = .zero
        let c = UIBezierPath(); for (sx, sy) in [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)] { c.move(to: CGPoint(x: 22 * sx, y: 22 * sy)); c.addLine(to: CGPoint(x: 11 * sx, y: 11 * sy)) }
        cross.path = c.cgPath; cross.fillColor = nil; cross.opacity = 0
        let p = UIBezierPath(); p.move(to: CGPoint(x: 74, y: -8)); p.addLine(to: CGPoint(x: 84, y: 0)); p.addLine(to: CGPoint(x: 74, y: 8))
        arrow.path = p.cgPath; arrow.fillColor = nil; arrow.strokeColor = UIColor.white.cgColor; arrow.lineWidth = 3
        // A black edge under each of them: on a bright wall a red or white mark alone can't be seen.
        for (l, over) in [(arrowEdge, arrow), (crossEdge, cross)] { l.path = over.path; l.fillColor = nil; l.strokeColor = UIColor(white: 0, alpha: 0.7).cgColor; l.lineCap = .round }
        arrowEdge.lineWidth = 7; dotEdge.fillColor = nil; dotEdge.strokeColor = UIColor(white: 0, alpha: 0.8).cgColor; dotEdge.lineCap = .round; dotEdge.lineJoin = .round
        // Out: the whole screen turns bright red and stays so, to light up your face for everyone else. It never blinks.
        red.backgroundColor = UIColor(displayP3Red: 1, green: 0, blue: 0, alpha: 1).cgColor; red.opacity = 0
        // A miss: an empty ring with a bar through it falls away below the middle, where it doesn't cover an opponent, and says so.
        let s = UIBezierPath(ovalIn: CGRect(x: -15, y: -15, width: 30, height: 30)); s.move(to: CGPoint(x: -10.6, y: 10.6)); s.addLine(to: CGPoint(x: 10.6, y: -10.6))
        slip.path = s.cgPath; slip.fillColor = nil; slip.strokeColor = UIColor(white: 0.9, alpha: 1).cgColor; slip.lineWidth = 2.5; slip.opacity = 0; slip.shadowOpacity = 1; slip.shadowRadius = 2; slip.shadowOffset = .zero
        Ring.write(slipText, 15); slipText.string = "MISS"; slipText.frame = CGRect(x: -35, y: 21, width: 70, height: 20); slip.addSublayer(slipText)
        // Practice: the flashing target.
        bulb.backgroundColor = UIColor.white.cgColor; bulb.shadowColor = UIColor(red: 1, green: 0.95, blue: 0.8, alpha: 1).cgColor; bulb.shadowRadius = 12; bulb.shadowOpacity = 1; bulb.shadowOffset = .zero; bulb.isHidden = true
        bulb.borderColor = UIColor(white: 0, alpha: 0.55).cgColor; bulb.borderWidth = 2.5; bulb.bounds.size = CGSize(width: 25, height: 25); bulb.cornerRadius = 12.5       // so that it shows in front of a window as well
        rings.addSublayer(bulb)
        // Safe after getting up: a calm white frame around the screen.
        safe.borderColor = UIColor(white: 0.95, alpha: 0.85).cgColor; safe.borderWidth = 6; safe.isHidden = true
        safeEdge.borderColor = UIColor(white: 0, alpha: 0.6).cgColor; safeEdge.borderWidth = 2; safe.addSublayer(safeEdge)
        // Only when switched on in the Lab: what the recogniser sees. Squares, so that they are never mistaken for an opponent's circle.
        eyes.fillColor = nil; eyes.strokeColor = UIColor(white: 0.75, alpha: 0.9).cgColor; eyes.lineWidth = 1.5; eyes.isHidden = true
        Ring.write(eyesText, 12); eyesText.alignmentMode = .left; eyesText.isWrapped = true; eyesText.isHidden = true
        // A flashbang: white once, for a second, and then the picture comes back slowly. Never more than one at a time.
        white.backgroundColor = UIColor.white.cgColor; white.opacity = 0
        for (l, wide, c) in [(loadEdge, 9.0, UIColor(white: 0, alpha: 0.55)), (loadBack, 5.0, UIColor(white: 1, alpha: 0.25)), (loadArc, 5.0, UIColor.white)] { l.path = UIBezierPath(arcCenter: .zero, radius: 29, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath; l.fillColor = nil; l.strokeColor = c.cgColor; l.lineWidth = wide; gauge.addSublayer(l) }
        loadArc.lineCap = .round; gauge.isHidden = true
        for t in [loadTime, loadText, arrowText] { let face = CATextLayer(); for l in [t, face] { Ring.write(l, 15); l.isWrapped = t === arrowText; l.actions = ["contents": NSNull(), "string": NSNull()] }; face.shadowOpacity = 0; t.addSublayer(face); t.isHidden = true }; gauge.addSublayer(loadTime); gauge.addSublayer(loadText)
        for l in [hurtLayer, eyes, gauge, forceEdge, force, dotEdge, dot, crossEdge, cross, slip, arrowEdge, arrow, arrowText, safe, white, red, eyesText] { layer.addSublayer(l) }
        game.field = self
    }
    required init?(coder: NSCoder) { nil }
    override func didMoveToWindow() {
        clock?.invalidate(); clock = nil
        if window != nil { let c = CADisplayLink(target: self, selector: #selector(frameTick)); c.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60); c.add(to: .main, forMode: .common); clock = c } else { calmDown() }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        game.lens.view.frame = bounds
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for l in [hurtLayer, red, safe, white] { l.frame = bounds }; safe.cornerRadius = bounds.height / bounds.width > 2 ? 48 : 0; safeEdge.frame = bounds.insetBy(dx: 6, dy: 6); safeEdge.cornerRadius = max(0, safe.cornerRadius - 6); eyesText.frame = CGRect(x: 24, y: bounds.height * 0.24, width: bounds.width - 48, height: 80)
        let m = CGPoint(x: bounds.midX, y: bounds.midY)
        rings.bounds = .zero; gauge.bounds = .zero
        for l in [rings, eyes, gauge, forceEdge, force, dotEdge, dot, crossEdge, cross, slip, arrowEdge, arrow] { l.position = m }
        CATransaction.commit()
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        holding += touches.count
        if game.held, !game.ready, touches.contains(where: { let p = $0.location(in: self); return p.x < 130 && p.y > bounds.height - 200 }) { game.keepShut() }
        fire()                                                             // several fingers at the same moment are one shot: four of them would be a knockout nobody can answer
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { holding = max(0, holding - touches.count) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { holding = max(0, holding - touches.count) }
    private func fire() { tappedAt = CACurrentMediaTime(); game.tap(radius: game.aimRadius(bounds.width, bounds.height), moved: moved) }

    // ---- what happens to you
    /// from: where the shooter is on the screen, -1 left, 1 right, 0 not known.
    /// weight: how much of your life it took, 1 for a heavy blow.
    func kick(_ k: Kick, from: Double = 0, weight: Double = 1) {
        let push = [0, 0.5, 1][game.pick(.recoil)] * (k == .hurt ? 0.55 + 0.45 * min(1, weight) : 1), calm = calm || push == 0
        let now = CACurrentMediaTime(), side = (Bool.random() ? 1.0 : -1.0) * push, blink = now - blinkAt > 0.4          // however fast you tap or get hit, the screen flashes at most 3 times a second
        if blink, k == .shot, sore == 0 { blinkAt = now }
        switch k {
        case .shot:
            haze = min(1, haze + 0.5)
            if calm { if blink, sore == 0 { glow = 0.25 }; return }
            if blink, sore == 0 { glow = 1; expo = 0.72 + 0.18 * max(0, min(1, (game.radar.daylight - 60) / 50)) }          // in a lit room darkening everything would be a strobe, in the dark it is a wink
            punch = 0.55 * push; vy = min(560, vy + (430 + 130 * game.adrenaline) * push); vx += side * 90; va += side * 14; vz = min(0.75, vz + 0.75 * push)
        case .near: if !calm { vx += (from == 0 ? side : from > 0 ? -push : push) * 260; va += side * 20; punch = 0.4 * push }
        case .hurt:
            daze = push; punch = push; if game.pick(.hurt) != 2 { sore = 0.5 + 0.5 * min(1, weight) }          // the red comes with the next picture that may blink, at most 0.4 s later
            missAt = 0; hurtAt = now
            if !calm { let away = from == 0 ? side : from > 0 ? -push : push; vx = max(-900, min(900, vx + away * 900)); vy = max(-520, vy - 520 * push); va -= away * 62; vz = min(1.1, vz + 1.1 * push) }
        }
    }
    func beat(_ v: Double) { beatness = v }
    /// until: on this phone's clock, in ms. Nothing else may flash until the picture is back.
    func dazzle(_ until: Double) { blindTo = max(blindTo, until / 1000); blinkAt = max(blinkAt, blindTo + 0.8); glow = 0; missAt = 0; if !calm { daze = 1 }; sore = 0 }
    func mark(_ who: Int, _ out: Bool, _ harm: Int) {
        let now = CACurrentMediaTime()
        if !out, markBig, now - markAt < 0.8 { return }          // the last bullets of a knockout must not replace its big mark
        markAt = now; markBig = out; missAt = 0; pool["p\(who)"]?.missed = 0; if out { punch = 0.8; if !calm, let l = whereabouts[who], now - l.2 < 0.6 { burst(l.0, l.1) } } else if game.pick(.hit) < 2 {
            // The disk lights up together with the shot that did it, or not at all: shot and hit are one flash, never two.
            let free = now - blinkAt > 0.4, fill = game.pick(.hit) == 0 && (free || now - blinkAt < 0.16); if fill, free { blinkAt = now }
            pool["p\(who)"]?.strike(markAt, harm, fill: fill)
        }
    }
    /// who: the player whose circle was closest, if it was close.
    /// Right after a hit, a knockout or being hit, it says nothing: those matter more.
    func miss(_ who: Int?) { let kind = game.pick(.miss), now = CACurrentMediaTime(); guard now - max(markAt + (markBig ? 0.45 : 0), hurtAt) > 0.35 else { return }; if kind == 0 { missAt = now }; if kind < 2, let who { pool["p\(who)"]?.missed = now } }
    /// A knockout: their circle breaks apart from where it last was. Red pieces of a line, no bright spots that could be taken for a flash.
    private func burst(_ at: CGPoint, _ r: Double) {
        let l = CAShapeLayer(), p = CGMutablePath(); p.addEllipse(in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
        let piece = 2 * .pi * r / 8
        l.path = p; l.fillColor = nil; l.strokeColor = Ring.hot; l.lineWidth = 3.5; l.lineDashPattern = [NSNumber(value: piece * 0.45), NSNumber(value: piece * 0.55)]; l.position = at; l.opacity = 0
        rings.addSublayer(l)
        let grow = CABasicAnimation(keyPath: "transform.scale"); grow.fromValue = 1; grow.toValue = 1.4
        let thin = CABasicAnimation(keyPath: "lineWidth"); thin.fromValue = 3.5; thin.toValue = 1
        let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = 1; fade.toValue = 0
        let all = CAAnimationGroup(); all.animations = [grow, thin, fade]; all.duration = 0.25; all.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin(); CATransaction.setCompletionBlock { l.removeFromSuperlayer() }; l.add(all, forKey: nil); CATransaction.commit()
    }
    func normalBrightness() { if let b = brightness { UIScreen.main.brightness = b; brightness = nil } }
    func calmDown() {
        normalBrightness(); holding = 0; safe.isHidden = true; eyes.isHidden = true; eyesText.isHidden = true
        for r in pool.values { r.root.removeFromSuperlayer() }
        pool = [:]; whereabouts = [:]; (x, y, a, z, vx, vy, va, vz) = (0, 0, 0, 0, 0, 0, 0, 0); (expo, glow, haze, dead, fall, low, redness, beatness, punch, daze, crack, hurtness) = (1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0); sore = 0
        red.opacity = 0; hurtLayer.opacity = 0; white.opacity = 0; whiteness = 0; blindTo = 0; shade = 1; bulb.isHidden = true
    }

    // ---- every picture
    @objc private func frameTick() {
        guard bounds.width > 10, game.screen == .game else { return }
        #if targetEnvironment(simulator)
        if Rehearsal.frozen { return }
        #endif
        let now = CACurrentMediaTime(), dt = min(0.05, max(0.001, now - last)); last = now
        for _ in 0..<3 {
            let h = dt / 3
            func spring(_ p: inout Double, _ v: inout Double, _ k: Double, _ d: Double) { v += (-k * p - d * v) * h; p += v * h }
            spring(&x, &vx, 260, 17); spring(&y, &vy, 300, 20); spring(&a, &va, 240, 15); spring(&z, &vz, 220, 22)
        }
        let g = game, out = g.red
        // Being hit goes before your own shots: whoever taps fast must still see that they are losing life.
        if out { sore = 0 }
        if sore > 0, now - blinkAt > 0.4 { blinkAt = now; redness = sore; hurtness = sore; expo = 1 - 0.4 * sore; sore = 0 }
        func go(_ v: inout Double, _ to: Double, _ s: Double) { v += (to - v) * (1 - exp(-dt / s)) }
        go(&shade, g.shade, 0.2); go(&expo, 1, 0.28); go(&glow, 0, 0.075); go(&haze, 0, 0.9); go(&redness, 0, 0.7); go(&beatness, 0, 0.13); go(&punch, 0, 0.075); go(&daze, 0, 0.75); go(&crack, out ? 0 : 1, 0.12); go(&hurtness, 0, 0.45)
        go(&dead, out ? 1 : 0, out ? 0.2 : 0.25); go(&fall, out && !calm ? 1 : 0, out ? 0.22 : 0.3); go(&low, g.low && g.table.ph == .play && !g.falling ? 1 : 0, 0.6)
        if g.playing { let rest = g.low && !g.practice ? 0.75 : 100 * (1 - Double(g.me.life) / Double(g.fullLife(g.slot))) / 220; g.adrenaline += (rest - g.adrenaline) * (1 - exp(-dt / (g.adrenaline > rest ? 5 : 1.5))); breath += dt * 6.283 * (0.26 + 0.34 * g.adrenaline) } else { g.adrenaline = 0 }
        sway = calm ? (0, 0) : (sin(breath * 0.5) * (0.003 + 0.006 * g.adrenaline), sin(breath) * (0.004 + 0.009 * g.adrenaline))
        // Your screen goes to full brightness while you're out, so that your face lights up red.
        // The same for a flashbang.
        let dazzled = now < blindTo && !out && g.playing && !g.falling; if out || !g.playing || g.falling { blindTo = 0 }
        go(&whiteness, dazzled ? 1 : 0, dazzled ? (calm ? 0.2 : 0.03) : out ? 0.05 : 0.35); if dazzled, !calm { daze = 1 }
        if (out && g.pick(.dead) == 0) || (dazzled && !calm) { if brightness == nil { brightness = UIScreen.main.brightness; UIScreen.main.brightness = 1 } } else if whiteness < 0.1 { normalBrightness() }
        // Holding a finger down keeps firing, 6 shots a second at most.
        if holding > 0, g.on(.hold), g.fighting, g.ammo > 0, !g.loading, now - tappedAt > max(0.16, g.pace / 1000) { fire() }

        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        #if targetEnvironment(simulator)
        Rehearsal.whiter(whiteness)
        #endif
        let cover = g.pick(.dead) == 0 ? 1.0 : 0.55
        let turn = g.radar.turning, size = 1 + (calm ? 0 : min(0.06, hypot(x, y) / 260 + abs(a) / 50) + max(0, z)), tilt = calm ? 0 : a * .pi / 180
        func f(_ v: Double) -> Float { Float(v) }
        var look = Lens.Look(expo: f(expo * pow(max(0.1, shade), -0.42)), dead: f(dead), glow: f(glow), haze: f(haze), low: f(max(low * 0.55, redness)), fall: f(fall), beat: f(beatness), punch: calm ? 0 : f(punch), daze: calm ? 0 : f(daze), crack: f(crack))
        look.smear = calm ? .zero : [f(max(-0.05, min(0.05, turn.0 * 0.016))), f(max(-0.05, min(0.05, turn.1 * 0.016)))]
        look.sway = [f(sway.0), f(sway.1)]; look.move = calm ? .zero : [f(x), f(y)]; look.turn = f(tilt); look.size = f(size); look.clear = [0, 0.6, 1][g.pick(.view)]
        look.lift = g.on(.night) ? f(4 * max(0, min(1, (70 - g.radar.daylight) / 50))) : 0
        g.lens.look = look
        if g.lens.free, let t = g.lens.take() {          // the circles move together with the picture, or not at all
            let w = bounds.width, h = bounds.height, k = max(w / 720, h / 1280), s = sway
            g.look(t, width: w, height: h) { px, py in Lens.bend(CGPoint(x: px * k - s.0 * h / 2, y: py * k + s.1 * h / 2), h) }
            for c in g.circles { whereabouts[c.light.who] = (c.at, c.r, now) }
            circles(now)
            if let b = g.beast { g.lens.look.ghost = [f(b.at.x * 2 / bounds.height), f(-b.at.y * 2 / bounds.height), f(b.half * 2 / bounds.height), f(b.shown)]; g.lens.look.face = b.picture; g.lens.look.front = b.front; g.lens.look.mirror = b.mirror; g.lens.look.gone = b.shot > 0 ? f(min(1, (clockMs() - b.shot) / 250)) : 0 }
            if (dead < 0.985 || cover < 1) && whiteness < 0.98 || t - drawn > 300 { drawn = t; g.lens.view.draw() }
            moved = calm ? .identity : CGAffineTransform(translationX: x, y: y).rotated(by: tilt).scaledBy(x: size, y: size); rings.setAffineTransform(moved)          // only together with a new picture, or the circles would jump off the lights
        }
        red.opacity = Float((out ? min(1, dead * 1.1) : dead * dead) * cover); safe.isHidden = !(g.fighting && (g.moving || !g.practice && g.me.prot > (g.link?.time ?? 0))); safe.borderColor = g.moving ? (g.kindOf(g.slot).move == .shield ? Ring.blue : UIColor(white: 0.45, alpha: 0.85).cgColor) : UIColor(white: 0.95, alpha: 0.85).cgColor; hurtLayer.opacity = Float(hurtness); white.opacity = Float(min(1, whiteness * 1.03) * (calm ? 0.8 : 1))
        dot.isHidden = !g.fighting || dazzled; dotEdge.isHidden = dot.isHidden
        force.isHidden = dot.isHidden || !g.classes || g.kindOf(g.slot).cool == 0 || g.loading || g.ammo == 0 || clockMs() - g.loadedAt < 420; forceEdge.isHidden = force.isHidden; if !force.isHidden { force.strokeEnd = g.strength }
        let since = now - markAt, hold = markBig ? 0.5 : 0.09
        cross.opacity = Float(max(0, min(1, 1 - (since - hold) / 0.3))); cross.strokeColor = markBig ? UIColor(red: 1, green: 0.26, blue: 0.27, alpha: 1).cgColor : UIColor.white.cgColor; cross.lineWidth = markBig ? 4 : 2.5
        let gone = now - missAt
        slip.isHidden = !g.fighting || dazzled || !g.big.isEmpty
        slip.opacity = Float(max(0, min(1, 1 - (gone - 0.1) / 0.18))); slip.setAffineTransform(calm ? CGAffineTransform(translationX: 0, y: 84) : CGAffineTransform(translationX: 0, y: 84 + 26 * gone * gone / 0.27).scaledBy(x: 1 + 0.5 * max(0, 1 - gone / 0.1), y: 1 + 0.5 * max(0, 1 - gone / 0.1)))
        let grow = calm ? 1 : markBig ? 1.9 : 1 + 0.35 * max(0, 1 - since / 0.22); cross.setAffineTransform(CGAffineTransform(scaleX: grow, y: grow)); crossEdge.setAffineTransform(CGAffineTransform(scaleX: grow, y: grow)); crossEdge.opacity = cross.opacity; crossEdge.lineWidth = cross.lineWidth + 3
        aimAt(g.pick(.dot)); gate(now, dazzled); watch(now)
    }
    /// Can I fire? The ring around the dot says it, and it hangs on the very same point as the dot: red is empty, yellow fills up while it loads, green for a moment is loaded.
    /// A tap that fires nothing makes it jump, once and short. Nothing here blinks. More than the ring comes only while somebody keeps tapping, see Game.hint.
    private func gate(_ now: Double, _ dazzled: Bool) {
        let g = game, fresh = clockMs() - g.loadedAt, boxed = g.pick(.load) == 2
        let v: Gauge = !g.fighting || dazzled || g.law.range ? .none : g.loading ? .loading : g.ammo <= 0 ? .empty : fresh < 420 ? .loaded : .none
        if let r = g.refusal, r.n != popN { popN = r.n; if [.empty, .loading, .raised].contains(r.stop) { popAt = now; seen(r.stop) } }
        if v != gateWas { gateWas = v; if v == .empty { seen(.empty) } else if v == .loading { seen(.loading) } }
        gauge.isHidden = v == .none
        let left = max(0, 1 - (now - popAt) / 0.12), jump = calm ? 1 : 1 + 0.2 * left * left
        if v != .none {
            loadArc.strokeColor = v == .empty ? Ring.hot : v == .loading ? Ring.amber : Ring.green
            loadArc.strokeEnd = v == .loading ? g.loadPart : 1; loadBack.isHidden = v != .loading
            gauge.opacity = v == .loaded ? Float(max(0, min(1, (420 - fresh) / 120))) : 1
            loadArc.lineWidth = calm && left > 0 ? 9 : 5; loadEdge.lineWidth = loadArc.lineWidth + 4          // with Reduce Motion it gets thicker instead
            gauge.setAffineTransform(CGAffineTransform(scaleX: jump, y: jump))
        }
        let k = g.on(.text) ? 1.35 : 1.0
        loadTime.isHidden = v != .loading || boxed
        if !loadTime.isHidden { put(loadTime, String(format: "%.1f", g.loadLeft), 15 * k, CGRect(x: 38, y: -9 * k, width: 36 * k, height: 19 * k), Ring.amber) }
        // No arrow for a reload that comes by itself, so its words are below the ring.
        let alone = v == .empty && g.how.icon == nil
        loadText.isHidden = boxed || g.hint < 2 || !(v == .loading || alone)
        if !loadText.isHidden { put(loadText, alone ? "EMPTY, RELOADS BY ITSELF" : "WAIT, RELOADING", 14 * k, CGRect(x: -150 * k, y: 44, width: 300 * k, height: 18 * k), alone ? Ring.hot : Ring.amber) }
        let turn = CGAffineTransform(rotationAngle: arrowTurn), loud = v == .empty && arrowLoud > 0, big = loud ? jump : 1
        for l in [arrow, arrowEdge] { l.setAffineTransform(turn.scaledBy(x: big, y: big)) }
        arrow.lineWidth = loud ? 4.5 : 3; arrowEdge.lineWidth = arrow.lineWidth + 4
        arrowText.isHidden = !loud || arrow.isHidden || arrowLoud < 2
        if !arrowText.isHidden {
            // Just beyond the arrow, never over it, and never beyond the edge of the screen.
            let x = cos(arrowTurn) * 79, y = sin(arrowTurn) * 79, wide = 170 * k, high = 38 * k, w = Double(bounds.width), h = Double(bounds.height), side = max(0, w / 2 - wide / 2 - 8)
            let tx = max(-side, min(side, x)), ty = y + (y > 1 ? 1.0 : -1.0) * (18 + high / 2)
            put(arrowText, "EMPTY\n" + g.how.text, 14 * k, CGRect(x: w / 2 + tx - wide / 2, y: h / 2 + ty - high / 2, width: wide, height: high), UIColor(white: 0.97, alpha: 1).cgColor)
        }
    }
    /// Letters with a black edge of 1.7 points and no box: they change at once, a fade would blur a number that changes ten times a second. also readable on a white sheet under a lamp, where people stood empty in the recordings of build 30.
    private func put(_ t: CATextLayer, _ s: String, _ size: CGFloat, _ r: CGRect, _ color: CGColor) {
        guard let face = t.sublayers?.first as? CATextLayer else { return }
        let what = "\(s) \(size) \(color === Ring.hot)"
        if t.name != what {
            t.name = what
            let font = UIFont(name: "WinkMono-Bold", size: size) ?? UIFont.monospacedSystemFont(ofSize: size, weight: .bold)
            t.string = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: UIColor.black, .strokeColor: UIColor.black, .strokeWidth: -24])
            face.string = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: UIColor(cgColor: color)])
        }
        if t.frame != r { t.frame = r; face.frame = CGRect(origin: .zero, size: r.size) }
    }
    /// For the automatic check: the ring says this now.
    private func seen(_ s: Game.Stop) {
        #if targetEnvironment(simulator)
        if game.pick(.load) != 2 { Rehearsal.reasons[s] = clockMs() }; Rehearsal.apart = hypot(gauge.position.x - dot.position.x, gauge.position.y - dot.position.y)
        #endif
    }
    private func aimAt(_ kind: Int) {
        guard kind != aimMark else { return }
        aimMark = kind
        let s = kind == 1 ? 4.5 : 2.1, p = UIBezierPath()
        if kind < 2 { p.append(UIBezierPath(ovalIn: CGRect(x: -s, y: -s, width: 2 * s, height: 2 * s))) }
        if kind == 2 { for (a, b) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] { p.move(to: CGPoint(x: 5 * a, y: 5 * b)); p.addLine(to: CGPoint(x: 14 * a, y: 14 * b)) } }
        dot.path = p.cgPath; dot.strokeColor = kind == 2 ? dot.fillColor : nil; dot.lineWidth = 2.5; dotEdge.path = dot.path; dotEdge.lineWidth = kind == 2 ? 5 : 2.8; if kind < 2 { dotEdge.fillColor = dotEdge.strokeColor }
    }
    /// What the game sees: a square on every bright spot, and the numbers behind it.
    private func watch(_ now: Double) {
        let g = game, on = g.on(.eyes) && g.playing
        eyes.isHidden = !on; eyesText.isHidden = !on
        guard on else { return }
        let p = CGMutablePath(); p.addRects(g.spots); eyes.path = p
        guard now - eyesAt > 0.5 else { return }
        let n = g.radar.count.frames, rate = Double(n - eyesFrames) / (now - eyesAt), own = g.radar.ownDelay, clock = g.link?.clock ?? []
        eyesAt = now; eyesFrames = n
        let line = String(format: "%.0f pictures/s  %d lights  camera %.0f%%  %@\n", rate, g.spots.count, g.shade * 100, g.radar.isDay ? "day" : "dark")
        let delay: String = own.map { String(format: "flash delay %.0f/%.0f ms  ", $0.off, $0.on) } ?? "flash delay not known  "
        let net: String = clock.isEmpty ? "\n" : String(format: "link %.0f ms\n", clock[0])
        let calm: String = g.radar.careful > 0 ? String(format: "careful for %.0f s: something blinks here", g.radar.careful) : "calm"
        eyesText.string = line + delay + net + calm
    }

    private func circles(_ now: Double) {
        let g = game, w = bounds.width, h = bounds.height, r = g.aimRadius(w, h)
        var used = Set<String>(), pointer: CGPoint?, tint = UIColor.white.cgColor
        func ring(_ key: String, _ kind: Ring.Kind) -> Ring { used.insert(key); if let r = pool[key] { return r }; let n = Ring(kind); rings.addSublayer(n.root); pool[key] = n; return n }
        if g.fighting, !g.blind {
            for c in g.circles {
                let who = c.light.who, o = g.others[who], many = g.others.count > 1 || !(o?.name.isEmpty ?? true), all = Double(g.fullLife(who))
                var label = many && !g.practice ? g.nameOf(who) : ""
                if g.classes, !g.practice { label += (label.isEmpty ? "" : ", ") + g.kindOf(who).name }
                ring("p\(who)", .player).set(c.at, c.r, on: c.d < c.r * g.law.reach, sure: c.light.state == 2 || g.pick(.early) == 1, shield: (o?.prot ?? 0) > (g.link?.time ?? 0), wall: g.shielded(who), left: g.law.range ? nil : g.shielded(who) ? o?.ward : g.on(.secret) ? nil : o?.life ?? Int(all), of: g.shielded(who) ? Kind.ward : Int(all), bite: g.harm(g.slot), next: g.next, label: label, style: g.pick(.ring), glide: g.pick(.smooth), now: now, calm: calm)
            }
            if let p = g.target, p.at == nil || abs(p.at!.x) > w / 2 - 20 || abs(p.at!.y) > h / 2 - 20 { pointer = p.at ?? p.side }
            let own = g.kindOf(g.slot), found: (String, Ring.Kind, String) = g.classes ? ("mine-\(own.id)", own.move == .shield ? .shield : own.move == .hide ? .hide : .bang, own.moveName) : g.skyCat ? ("cat", .cat, "Copycat") : ("bang", .bang, "Flashbang")
            let marks: [(String, Ring.Kind, Game.Sky?, Double, String)] = [("life", .life, g.lifeSky, Game.lifeStays, "+25 life"), (found.0, found.1, g.bangSky, Game.bangStays, found.2), ("reload", .reload, g.reloadSky, 0, "Reload")]
            for (key, kind, s, stays, name) in marks {
                guard let s else { continue }
                if let p = s.at { let size = r * Game.sky * (kind == .reload ? 1.25 : 1); ring(key, kind).set(p, size, on: hypot(p.x, p.y) < size, life: stays > 0 ? max(0, 1 - (clockMs() - s.born) / stays) : nil, label: name, now: now, calm: calm) }
                if s.at == nil || abs(s.at!.x) > w / 2 - 20 || abs(s.at!.y) > h / 2 - 20 { if !s.spoken { continue }; pointer = s.at ?? s.side; tint = kind.tint }
            }
        }
        if let p = g.target?.at, g.fighting { bulb.isHidden = g.target?.lit != true; bulb.position = p } else { bulb.isHidden = true }
        for (k, r) in pool where !used.contains(k) { r.root.removeFromSuperlayer(); pool[k] = nil }
        // Empty, and they keep tapping: the arrow turns red and shows the way to the reload, whatever else it was pointing at.
        arrowLoud = 0
        if g.fighting, !g.blind, g.ammo <= 0, !g.loading, g.hint > 0, g.pick(.load) != 2, g.how.icon != nil {
            let way: CGPoint? = g.pick(.reload) == 1 ? CGPoint(x: 0, y: 1) : g.reloadSky.map { $0.at ?? $0.side }
            if let way, g.pick(.reload) == 1 || hypot(way.x, way.y) > 100 || g.reloadSky?.at == nil { pointer = way; tint = Ring.hot; arrowLoud = g.hint }
        }
        arrow.isHidden = pointer == nil || !(g.practice || g.on(.arrow) || arrowLoud > 0)
        arrowEdge.isHidden = arrow.isHidden
        if let p = pointer { arrow.strokeColor = tint; arrowTurn = atan2(p.y, p.x) }
    }

    /// One circle. Opponents get a glowing ring, reload and life a dark scope to look through. Nothing else gets one.
    final class Ring {
        enum Kind { case player, reload, life, bang, cat, shield, hide; var tint: CGColor { switch self { case .life: return Ring.green; case .bang: return Ring.amber; case .cat, .shield: return Ring.blue; default: return UIColor.white.cgColor } } }
        let root = CALayer()
        var missed = 0.0
        private var struck = 0.0, first = 0.0, taken = 0, had = -1, chips = (from: 0, to: 0, at: 0.0), armour = false
        private let disk = CAShapeLayer(), harm = CATextLayer(), chip = CAShapeLayer(), last = CATextLayer()
        /// A hit. However fast you hit, the disk inside lights up at most 3 times a second; the number keeps counting.
        func strike(_ now: Double, _ n: Int, fill: Bool) { if now - struck > 0.6 { taken = 0 }; taken += n; harm.string = "-\(min(999, taken))"; if fill, now - first > 0.36 { first = now }; struck = now }
        static func write(_ t: CATextLayer, _ size: CGFloat) { t.font = UIFont(name: "WinkMono-Bold", size: size) ?? UIFont.monospacedSystemFont(ofSize: size, weight: .bold); t.fontSize = size; t.alignmentMode = .center; t.contentsScale = 3; t.foregroundColor = UIColor(white: 0.95, alpha: 1).cgColor; t.shadowOpacity = 1; t.shadowRadius = 2; t.shadowOffset = .zero }
        private let kind: Kind, dark = CAShapeLayer(), main = CAShapeLayer(), back = CAShapeLayer(), left = CAShapeLayer(), icon = CAShapeLayer(), text = CATextLayer(), box = CALayer()
        private var at = CGPoint.zero, r = 0.0, fresh = true, shown = ""
        static let hot = UIColor(red: 1, green: 0.18, blue: 0.2, alpha: 1).cgColor, ink = UIColor(white: 0.95, alpha: 1).cgColor, green = UIColor(red: 0.33, green: 0.88, blue: 0.5, alpha: 1).cgColor, amber = UIColor(red: 1, green: 0.8, blue: 0.25, alpha: 1).cgColor, blue = UIColor(red: 0.42, green: 0.78, blue: 1, alpha: 1).cgColor
        init(_ kind: Kind) {
            self.kind = kind
            for l in [dark, main, back, left, icon] { l.fillColor = nil; root.addSublayer(l) }
            let scope = kind != .player
            dark.strokeColor = UIColor(white: 0, alpha: scope ? 0.84 : 0.75).cgColor; dark.lineWidth = scope ? 11 : 9
            if scope { dark.fillColor = UIColor(white: 0, alpha: 0.18).cgColor }
            main.strokeColor = kind == .player ? Self.hot : Self.ink; main.lineWidth = kind == .player ? 4.5 : 1.3
            if kind == .player { main.shadowColor = Self.hot; main.shadowRadius = 7; main.shadowOpacity = 0.9; main.shadowOffset = .zero }
            back.strokeColor = UIColor(white: 1, alpha: 0.33).cgColor; back.lineWidth = 4; left.strokeColor = [.player, .reload, .hide].contains(kind) ? Self.ink : kind.tint; left.lineWidth = 4
            icon.lineWidth = 2; icon.lineJoin = .round; icon.strokeColor = Self.ink
            box.backgroundColor = UIColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 0.8).cgColor; box.borderColor = UIColor(white: 1, alpha: 0.35).cgColor; box.borderWidth = 1; box.cornerRadius = 3; box.isHidden = true
            text.font = UIFont(name: "WinkMono-SemiBold", size: 13) ?? UIFont.monospacedSystemFont(ofSize: 13, weight: .semibold); text.fontSize = 13; text.alignmentMode = .center; text.contentsScale = 3; text.foregroundColor = Self.ink; text.isHidden = true
            disk.fillColor = Self.hot; disk.opacity = 0; harm.opacity = 0; Self.write(harm, 17); root.addSublayer(disk); root.addSublayer(harm)
            chip.fillColor = nil; chip.strokeColor = Self.hot; chip.lineWidth = 8; chip.opacity = 0; root.addSublayer(chip)
            Self.write(last, 18); last.string = "LAST HIT"; last.backgroundColor = Self.hot; last.foregroundColor = UIColor.black.cgColor; last.shadowOpacity = 0; last.cornerRadius = 3; last.isHidden = true; root.addSublayer(last)
            root.addSublayer(box); root.addSublayer(text)
        }
        /// life: how much is left, 0 to 1, for the circles that wait to be shot. An opponent has pieces instead, one for each hit they can still take from you: left of all their life, and what one hit of yours bites off.
        /// next: what your next bullet takes. If that is enough, the circle says so.
        func set(_ to: CGPoint, _ size: Double, on: Bool, sure: Bool = true, shield: Bool = false, wall: Bool = false, life: Double? = nil, left amount: Int? = nil, of all: Int = 100, bite: Int = 25, next: Int = 0, label: String = "", style: Int = 0, glide: Int = 1, now: Double, calm: Bool) {
            if fresh { fresh = false; at = to; r = calm || kind == .player ? size : size * 1.25 }          // new circles close in. Not an opponent's: that one is always exactly as large as what you can hit
            // Only trembles of a pixel or two are smoothed: anything more, and the circle is on the light in the same picture.
            let f = kind == .player && !calm && glide > 0 ? min(1, (glide == 2 ? 0.18 : 0.4) + hypot(to.x - at.x, to.y - at.y) / (glide == 2 ? 40 : 6)) : 1
            at.x += (to.x - at.x) * f; at.y += (to.y - at.y) * f; r += (size - r) * (calm || kind == .player ? 1 : 0.45)
            let off = now - missed, slipping = kind == .player && off < 0.16, hit = now - struck, lit = now - first
            root.position = slipping && !calm ? CGPoint(x: at.x + sin(off * 78) * 4 * (1 - off / 0.16), y: at.y) : at             // a miss: it shakes its head
            let circle = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
            dark.path = circle; main.path = circle
            let scope = kind != .player, outer = scope ? r * 0.72 : r + 11
            if kind == .player {
                main.lineWidth = hit < 0.13 ? 9 : wall ? on ? 8 : 6 : shield ? 3 : on ? 7 : 4.5
                main.strokeColor = wall ? Self.blue : shield ? Self.ink : Self.hot; main.shadowOpacity = shield ? 0 : 0.9
                main.lineDashPattern = wall ? nil : shield ? [3, 7] : sure ? nil : [NSNumber(value: r * 1.2), NSNumber(value: r * 0.37)]          // four strokes until the next flash proves it, then closed
                if style == 1 { main.lineWidth = hit < 0.13 ? 5 : on ? 3.5 : 2; main.shadowOpacity = 0; dark.lineWidth = main.lineWidth + 2.5 } else { dark.lineWidth = 9 }
                if style == 2, !shield {                                                       // four corners instead of a ring
                    let q = CGMutablePath(), l = r * 0.5
                    for (sx, sy) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] { q.move(to: CGPoint(x: sx * (r - l), y: sy * r)); q.addLine(to: CGPoint(x: sx * r, y: sy * r)); q.addLine(to: CGPoint(x: sx * r, y: sy * (r - l))) }
                    main.path = q; dark.path = q; if !sure { main.lineDashPattern = [4, 6] }
                }
                main.fillColor = style != 2 && on && !shield ? UIColor(red: 1, green: 0.16, blue: 0.18, alpha: 0.09).cgColor : nil
                // A hit: the circle fills up from the middle, and the damage rises out of it.
                let fill = r * (calm ? 1 : min(1, 0.25 + lit / 0.1 * 0.75)); disk.path = CGPath(ellipseIn: CGRect(x: -fill, y: -fill, width: 2 * fill, height: 2 * fill), transform: nil)
                disk.opacity = Float(max(0, min(0.5, 0.5 * (1 - (lit - 0.1) / 0.18)))); harm.opacity = Float(max(0, min(1, 1 - (hit - 0.35) / 0.25)))
                harm.frame = CGRect(x: -40, y: -r - 32 - (calm ? 0 : min(1, hit / 0.6) * 10), width: 80, height: 22)          // above the circle, not on their face
            }
            let bar = (life != nil || amount != nil) && !shield
            if kind == .player { pieces(bar ? amount : nil, all, max(1, bite), next, outer, wall, now, calm) }          // while their shield is up, the pieces are what is left of it
            back.isHidden = !bar; left.isHidden = !bar
            if bar, let life {
                func arcs(_ part: Double) -> CGPath {
                    let p = CGMutablePath()
                    if part > 0 { p.addArc(center: .zero, radius: outer, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * part, clockwise: false) }
                    return p
                }
                back.path = arcs(1); left.path = arcs(life)
            }
            if scope {
                let k = r / 46, p = UIBezierPath(), tint = kind == .reload ? on ? Self.hot : Self.ink : kind.tint
                func go(_ pts: [(Double, Double)], _ close: Bool) { for (i, q) in pts.enumerated() { let c = CGPoint(x: q.0 * k, y: q.1 * k); i == 0 ? p.move(to: c) : p.addLine(to: c) }; if close { p.close() } }
                if kind == .life { go([(-5, -16), (5, -16), (5, -5), (16, -5), (16, 5), (5, 5), (5, 16), (-5, 16), (-5, 5), (-16, 5), (-16, -5), (-5, -5)], true) } else if kind == .bang { go([(4, -20), (-11, 3), (-2, 3), (-4, 20), (11, -3), (2, -3)], true) } else if kind == .cat { go([(-17, -14), (-3, -14), (-3, 14), (-17, 14)], true); go([(3, -14), (17, -14), (17, 14), (3, 14)], true); go([(-12, 9), (-8, 9)], false); go([(8, 9), (12, 9)], false) } else if kind == .shield { go([(0, -20), (16, -14), (15, 3), (9, 13), (0, 20), (-9, 13), (-15, 3), (-16, -14)], true) } else if kind == .hide { go([(-19, 0), (-10, 8), (0, 11), (10, 8), (19, 0), (10, -8), (0, -11), (-10, -8)], true); go([(-15, 17), (15, -17)], false) } else { go([(-9, 15), (-9, -5), (-8, -13), (-5, -19), (5, -19), (8, -13), (9, -5), (9, 15)], true); for y in [8.0, 1, -6] { go([(-9, y), (9, y)], false) } }
                icon.path = p.cgPath; icon.strokeColor = tint; main.strokeColor = tint
            }
            box.isHidden = label.isEmpty; text.isHidden = label.isEmpty
            if !label.isEmpty {
                let w = Double(label.count) * 8.5 + 14, y = r + (scope ? 14 : 20)
                if shown != label { shown = label; text.string = label }
                box.frame = CGRect(x: -w / 2, y: y, width: w, height: 22); text.frame = CGRect(x: -w / 2, y: y + 3, width: w, height: 18)
            }
        }
        /// The life around an opponent. Every hit breaks one piece off, which flies away in red. White, then yellow from half on, then red: the next hit knocks them out. Nothing here blinks.
        private func pieces(_ amount: Int?, _ all: Int, _ bite: Int, _ next: Int, _ far: Double, _ wall: Bool, _ now: Double, _ calm: Bool) {
            guard let amount else { chip.opacity = 0; last.isHidden = true; had = -1; return }
            let n = max(1, (all + bite - 1) / bite), has = min(n, (max(0, amount) + bite - 1) / bite), final = !wall && amount > 0 && amount <= next
            let wide = 2 * .pi / Double(n), gap = n == 1 ? 0 : min(0.16, wide * 0.3)
            func ring(_ a: Int, _ b: Int, _ radius: Double) -> CGPath {
                let p = CGMutablePath()
                for i in a..<max(a, b) { let s = -.pi / 2 + gap / 2 + Double(i) * wide; p.move(to: CGPoint(x: cos(s) * radius, y: sin(s) * radius)); p.addArc(center: .zero, radius: radius, startAngle: s, endAngle: s + wide - gap, clockwise: false) }
                return p
            }
            if wall != armour { armour = wall; had = -1 }          // the shield's pieces and those of their life are not the same ones
            if had >= 0, has < had { chips = (now - chips.at < 0.3 ? max(chips.from, had) : had, has, now) }
            had = has
            left.lineWidth = 6; back.lineWidth = 3
            back.path = ring(0, n, far); left.path = ring(0, has, far)
            left.strokeColor = wall ? Self.blue : final ? Self.hot : amount * 2 <= all ? Self.amber : Self.ink
            let q = (now - chips.at) / 0.45
            chip.opacity = Float(max(0, 1 - q * q)); if q < 1 { chip.strokeColor = wall ? Self.blue : Self.hot; chip.lineWidth = 8 - 4 * q; chip.path = ring(chips.to, min(n, chips.from), far + (calm ? 2 : 2 + 14 * (1 - (1 - q) * (1 - q)))) }
            last.isHidden = !final
            if final { main.fillColor = UIColor(red: 1, green: 0.16, blue: 0.18, alpha: 0.2).cgColor; last.frame = CGRect(x: -51, y: -r - 42, width: 102, height: 23); harm.frame.origin.y -= 22 }
        }
    }
}

struct FieldView: UIViewRepresentable {
    let game: Game
    func makeUIView(context: Context) -> Field { Field(game) }
    func updateUIView(_ v: Field, context: Context) {}
}
