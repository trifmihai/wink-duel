import CoreMedia
import CoreVideo
import Foundation
import WebKit

/// Only for automatic checks on a Mac, where a simulated iPhone has no camera and no flash. Two simulated iPhones play
/// each other: each one's flash is a file, and each one's camera draws a room with the other one's flash in it.
enum Rehearsal {
    #if targetEnvironment(simulator)
    static let isOn = value("-rehearse") != nil
    static let me = value("-rehearse") ?? "a"
    static func value(_ name: String) -> String? { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: name).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
    static func file(_ who: String) -> String { "/tmp/wink-\(who)" }
    static func flash(_ on: Bool) { FileManager.default.createFile(atPath: file(me), contents: Data((on ? "1" : "0").utf8)) }
    static func prepare(_ web: WKWebView) {
        flash(false)
        guard let path = value("-script"), let text = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        web.configuration.userContentController.addUserScript(WKUserScript(source: text, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        if #available(iOS 16.4, *) { web.isInspectable = true }
    }
    static func note(_ text: String) {
        let path = "/tmp/wink-notes-\(me)"
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        if let f = FileHandle(forWritingAtPath: path) { f.seekToEndOfFile(); f.write(Data((text + "\n").utf8)); f.closeFile() }
    }
    #else
    static let isOn = false
    static func note(_ text: String) {}
    static func prepare(_ web: WKWebView) {}
    #endif
}

#if targetEnvironment(simulator)
final class PretendCamera {
    private let send: (CVPixelBuffer, Double) -> Void
    private let queue = DispatchQueue(label: "pretend", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var pool: CVPixelBufferPool?
    private var room = [UInt8]()
    init(_ send: @escaping (CVPixelBuffer, Double) -> Void) { self.send = send }

    func start() {
        guard timer == nil else { return }
        let w = Camera.width, h = Camera.height
        CVPixelBufferPoolCreate(nil, nil, [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelBufferWidthKey: w, kCVPixelBufferHeightKey: h, kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: Any], kCVPixelBufferMetalCompatibilityKey: true] as CFDictionary, &pool)
        room = (0..<(w * h)).map { i in let x = Double(i % w) / Double(w) - 0.5, y = Double(i / w) / Double(h) - 0.5; let far = max(abs(x) * 1.6, abs(y)); return UInt8(min(190, 40 + 150 * far + (far < 0.12 ? 30 : 0))) }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: .milliseconds(33), leeway: .milliseconds(2))
        t.setEventHandler { [weak self] in self?.picture() }
        t.resume(); timer = t
    }
    func stop() { timer?.cancel(); timer = nil }

    private func picture() {
        guard let pool else { return }
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let p = made else { return }
        let now = CMTimeGetSeconds(CMClockGetTime(CMClockGetHostTimeClock())) * 1000
        let other = Rehearsal.me == "a" ? "b" : "a", on = (try? Data(contentsOf: URL(fileURLWithPath: Rehearsal.file(other)))).map { $0.first == 49 } ?? false
        CVPixelBufferLockBaseAddress(p, [])
        let row = CVPixelBufferGetBytesPerRowOfPlane(p, 0), y = CVPixelBufferGetBaseAddressOfPlane(p, 0)!.assumingMemoryBound(to: UInt8.self), w = Camera.width, h = Camera.height
        room.withUnsafeBufferPointer { r in for j in 0..<h { memcpy(y + j * row, r.baseAddress! + j * w, w) } }
        if on { let cx = 360 + Int(sin(now / 500) * 8), cy = 640; for j in -40...40 { for i in -40...40 { let d = Double(i * i + j * j).squareRoot(); if d < 40 { let v = d < 16 ? 255 : UInt8(255 * (1 - (d - 16) / 24)); let q = (cy + j) * row + cx + i; if y[q] < v { y[q] = v } } } } }
        memset(CVPixelBufferGetBaseAddressOfPlane(p, 1)!, 128, CVPixelBufferGetBytesPerRowOfPlane(p, 1) * h / 2)
        CVPixelBufferUnlockBaseAddress(p, [])
        send(p, now)
    }
}
#endif
