import CoreVideo

/// A bright spot. Position in a 360 x 640 picture, area in squares of 4 x 4 of its pixels.
struct Light { var x: Double, y: Double, area: Int, big = false }

/// Finds every bright spot in a picture. The same steps as find() and core() in next/tracker.js.
final class Finder {
    private let w = 90, h = 160, big = 60, white: UInt8 = 246
    private var g = [UInt8](repeating: 0, count: 90 * 160), seen = [UInt8](repeating: 0, count: 90 * 160)
    private var stack: [Int] = [], out: [Light] = []

    func find(_ picture: CVPixelBuffer) -> [Light] {
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(picture, 0) else { return [] }
        return find(base.assumingMemoryBound(to: UInt8.self), CVPixelBufferGetWidthOfPlane(picture, 0), CVPixelBufferGetHeightOfPlane(picture, 0), CVPixelBufferGetBytesPerRowOfPlane(picture, 0))
    }

    /// Brightness values, row by row.
    func find(_ p: UnsafePointer<UInt8>, _ width: Int, _ height: Int, _ row: Int) -> [Light] {
        let s = min(width / w, height / h)
        guard s > 0 else { return [] }
        var counts = [Int](repeating: 0, count: 256)
        g.withUnsafeMutableBufferPointer { g in
            for y in 0..<h {
                for x in 0..<w {
                    var top: UInt8 = 0
                    for j in 0..<s { let line = p + (y * s + j) * row + x * s; for i in 0..<s where line[i] > top { top = line[i] } }
                    g[y * w + x] = top
                    counts[Int(top)] += 1
                }
            }
        }
        for i in 0..<seen.count { seen[i] = 0 }
        var middle = 0, sum = 0
        while true { sum += counts[middle]; if sum >= w * h / 2 { break }; middle += 1 }
        let limit = UInt8(min(250, max(200, middle + 45)))
        out.removeAll(keepingCapacity: true)
        for s in 0..<(w * h) where g[s] >= limit && seen[s] == 0 {
            var sx = 0, sy = 0, area = 0
            stack.append(s); seen[s] = 1
            while let p = stack.popLast() {
                area += 1; sx += p % w; sy += p / w
                around(p, 2) { q in if seen[q] == 0 && g[q] >= limit { seen[q] = 1; stack.append(q) } }
            }
            if area <= big { add(sx, sy, area, false) } else if Double(area) < Double(w * h) * 0.6 { core(s) }
        }
        return Array(out.sorted { $0.area > $1.area }.prefix(16))
    }

    /// A big bright patch: only a flash or a lamp burns out to pure white, so keep just those parts.
    private func core(_ start: Int) {
        var cells = [start], n = 0
        seen[start] = 2
        while n < cells.count { around(cells[n], 2) { q in if seen[q] == 1 { seen[q] = 2; cells.append(q) } }; n += 1 }
        for c in cells where g[c] >= white && seen[c] != 3 {
            var sx = 0, sy = 0, area = 0
            stack.append(c); seen[c] = 3
            while let p = stack.popLast() {
                area += 1; sx += p % w; sy += p / w
                around(p, 1) { q in if seen[q] == 2 && g[q] >= white { seen[q] = 3; stack.append(q) } }
            }
            if area > 1 { add(sx, sy, area, true) }
        }
    }
    private func add(_ sx: Int, _ sy: Int, _ area: Int, _ big: Bool) {
        out.append(Light(x: (Double(sx) / Double(area) + 0.5) * 4, y: (Double(sy) / Double(area) + 0.5) * 4, area: area, big: big))
    }
    @inline(__always) private func around(_ p: Int, _ r: Int, _ each: (Int) -> Void) {
        let x = p % w, y = p / w
        for b in max(0, y - r)...min(h - 1, y + r) { for a in max(0, x - r)...min(w - 1, x + r) { each(b * w + a) } }
    }
}
