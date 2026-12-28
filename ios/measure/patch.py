"""Makes the measuring copy of the app out of the real one: python3 patch.py <ios folder copy>. Every change must fit exactly, or it stops.
What it changes: time stands still, states can be set from outside, and texts and icons can be asked where they are. What is drawn stays the same."""
import re, shutil, sys, pathlib
root = pathlib.Path(sys.argv[1]); src = root / "WinkDuel"; here = pathlib.Path(__file__).parent
files = {}
def get(n): files.setdefault(n, (src / n).read_text()); return files[n]
def sub(n, a, b, times=1):
    s = get(n); c = s.count(a)
    if c != times: sys.exit(f"{n}: {c} instead of {times} times: {a[:90]}")
    files[n] = s.replace(a, b)
def rex(n, a, b, least=1):
    s, c = re.subn(a, b, get(n))
    if c < least: sys.exit(f"{n}: not found: {a[:90]}")
    files[n] = s
# states can be set
rex("Game.swift", r"private\(set\) var", "var"); rex("Link.swift", r"private\(set\) var", "var")
sub("Link.swift", "fileprivate let endpoint", "let endpoint")
files["Game.swift"] += (here / "Stages.swift").read_text()
sub("App.swift", "Root(game: game)", "BoothRoot(game: game)")
S = "Screens.swift"
sub(S, "@StateObject private var finder = Finder()", "@ObservedObject private var finder = Booth.finder")
sub(S, "@State private var tab = 0", "@State private var tab = Booth.tab")
sub(S, "@State private var patient = false", "private var patient: Bool { get { Booth.patient } nonmutating set {} }")
sub(S, "private var battery: Int? { let d", "private var battery: Int? { if Booth.model.n >= 0 { return Booth.battery }; let d")
sub(S, 'switch n.object as? String { case "x": cross();', 'switch n.object as? String { case "ask": asking = true; case "x": cross();')
sub(S, "c.isPressed ?", "(c.isPressed || Booth.pressed) ?", 2)
# time stands still
sub(S, "Self.stamp.string(from: t.date)", '(t.date > .distantPast ? "2026-01-01 12:00:00" : "")')
sub(S, "(s.end - clockMs()) / Game.fuse", "Booth.left")
sub("Scene.swift", "let t = CACurrentMediaTime().truncatingRemainder(dividingBy: 540)", "let t = 3.0")
sub("Lens.swift", "v.t = Float(CACurrentMediaTime().truncatingRemainder(dividingBy: 97))", "v.t = 3")
sub("Preview.swift", "max(0, c.date.timeIntervalSince(t.at)).truncatingRemainder(dividingBy: Self.long)", "c.date > .distantPast ? Booth.moment : Self.long")
F = "Field.swift"
sub(F, "sway = calm ? (0, 0) :", "sway = calm || Booth.model.n >= 0 ? (0, 0) :")
sub(F, "go(&redness, 0, 0.7)", "go(&redness, Booth.hurt, 0.7)"); sub(F, "go(&hurtness, 0, 0.45)", "go(&hurtness, Booth.hurt, 0.45)")
sub(F, "let dazzled = now < blindTo && !out", "let dazzled = (now < blindTo || g.blind) && !out")
sub(F, "if g.lens.free, let t = g.lens.take() {", "if g.lens.free, g.lens.take() != nil { let t = 1000.0")
sub(F, "g.look(t, width: w, height: h) { px, py in Lens.bend(CGPoint(x: px * k - s.0 * h / 2, y: py * k + s.1 * h / 2), h) }", "_ = (w, h, k, s)")
sub(F, "g.lens.look.ghost = [", "g.lens.haunt(); g.lens.look.ghost = [")
sub(F, "let since = now - markAt, hold", "markBig = Booth.mark == 2; let since = Booth.mark > 0 ? 0.09 : 9.0, hold")
sub(F, "let gone = now - missAt", "let gone = Booth.miss ? 0.1 : 9.0")
sub(F, "hit = now - struck, lit = now - first", "hit = Booth.strike ? 0.14 : 9.0, lit = Booth.strike ? 0.1 : 9.0; if Booth.strike { harm.string = \"-25\" }")
sub("Rehearsal.swift", "Rehearsal.hasPartner ? Rehearsal.partnerLit :", "true ? Booth.lamp :"); sub("Rehearsal.swift", "Int(sin(now / 700) * 95)", "0")
# without anything on it, for the pictures behind
sub(S, "}.padding(.horizontal, 24).padding(.bottom, 14).frame(maxWidth: 540)\n        }", "}.padding(.horizontal, 24).padding(.bottom, 14).frame(maxWidth: 540).opacity(Booth.bare ? 0 : 1)\n        }")
sub(S, "Hud(game: game).allowsHitTesting(false)", "Hud(game: game).allowsHitTesting(false).opacity(Booth.bare ? 0 : 1)")
sub(S, "}.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.trailing, 10).padding(.top, 4)", "}.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.trailing, 10).padding(.top, 4).opacity(Booth.bare ? 0 : 1)")
sub(F, "dot.isHidden = !g.fighting || dazzled", "dot.isHidden = !g.fighting || dazzled || Booth.bare")
# texts and icons know what they are
sub(S, '{ .custom("WinkMono-\\(weight)", fixedSize: size) }', '{ let f = Font.custom("WinkMono-\\(weight)", fixedSize: size); Fonts.known[f] = (weight, Double(size)); return f }')
sub(S, 'prompt: Text("Optional")', 'prompt: SwiftUI.Text("Optional")')
sub(S, "message: { Text(", "message: { SwiftUI.Text(")
sub(S, "transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.176, d: 1, tx: 0, ty: 0))", "environment(\\.lean, true).transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.176, d: 1, tx: 0, ty: 0))")
rex(S, r"\.tracking\(", ".tracked(", 3)
rex(S, r"\.font\(\.system\(size: (\d+), weight: (\.\w+)\)\)", r".font(.sys(\1, \2))", 5)
sub("Preview.swift", "on.draw(Text(l)", "on.draw(SwiftUI.Text(l)")
sub("Preview.swift", 'Button("Hide", action: close)', 'Button(action: close) { Text("Hide") }')
for n in ("Lab.swift", "Sounds.swift"): sub(n, 'Button("Done", action: close)', 'Button(action: close) { Text("Done") }')
sub("Lab.swift", "@State private var group = Opt.Group.match", "@State private var group = Booth.group"); sub("Lab.swift", "@State private var tried: Try?", "@State private var tried: Try? = Booth.tried")
sub("Sounds.swift", "@State private var part = Sounds.Part.gun", "@State private var part = Booth.part")
# how long a restart of the sound really took, and whether the Mac itself was late
sub("Sound.swift", "for i in 0..<12 { self.play(", "up = (CACurrentMediaTime() - from) * 1000; for i in 0..<12 { let due = CACurrentMediaTime() + Double(i) * 0.05; self.queue.asyncAfter(deadline: .now() + Double(i) * 0.05) { late = max(late, (CACurrentMediaTime() - due) * 1000) }; self.play(")
sub("Sound.swift", "var heard = -1.0", "var heard = -1.0, late = 0.0, up = 0.0")
sub("Sound.swift", "let h = heard; DispatchQueue.main", 'let h = heard; Rehearsal.note(String(format: "PLUG heard %.0f, engine %@ after %.0f, sound queue late by up to %.0f, now %.0f, dull %.0f Hz", h, self.engine.isRunning ? "on" : "off", up, late, (CACurrentMediaTime() - from) * 1000, self.dull.bands[0].frequency)); DispatchQueue.main')
files = {n: s for n, s in files.items() if (n == "Sound.swift") == ("--sound" in sys.argv)}
for n, s in files.items(): (src / n).write_text(s)
if "--sound" not in sys.argv: shutil.copy(here / "Booth.swift", src / "Booth.swift")
print("changed:", ", ".join(sorted(files)))
