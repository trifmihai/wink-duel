import CoreMedia
import UIKit
import WebKit

/// The rules, circles, menus and sounds are the web game (next/), shown on top of the camera picture.
/// This class connects the two: the page asks for the camera, the flash and vibration, and gets every light the camera sees.
final class GameController: UIViewController, WKScriptMessageHandler, WKScriptMessageHandlerWithReply, WKNavigationDelegate, WKUIDelegate {
    static let home = URL(string: "https://trifmihai.github.io/wink-duel/next/")!
    private let lens = Lens()
    private let camera = Camera()
    private let torch = Torch()
    private let haptics = Haptics()
    private var web: WKWebView!
    private var busy = false                    // the page is still working on the last picture
    private var brightness: CGFloat?
    private var red = false

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        lens.view.frame = view.bounds
        lens.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(lens.view)

        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.addUserScript(WKUserScript(source: "window.WINK_APP={v:1}", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "wink")
        config.userContentController.add(self, name: "winkView")
        web = WKWebView(frame: view.bounds, configuration: config)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = self
        web.uiDelegate = self
        view.addSubview(web)

        camera.onPicture = { [weak self] picture, lights, taken in self?.seen(picture, lights, taken) }
        for (name, away) in [(UIApplication.willResignActiveNotification, true), (UIApplication.didBecomeActiveNotification, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.moved(away: away) }
        }
        if Rehearsal.isOn { Rehearsal.prepare(web); loadCopy() } else {
            web.load(URLRequest(url: Self.home, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 8))
        }
    }

    // MARK: the page

    /// The copy of the game inside the app, for when the website can't be reached.
    private func loadCopy() {
        guard let folder = Bundle.main.url(forResource: "web", withExtension: nil) else { return }
        web.loadFileURL(folder.appendingPathComponent("next/index.html"), allowingReadAccessTo: folder)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled, webView.url?.isFileURL != true { loadCopy() }
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if response.isForMainFrame, let http = response.response as? HTTPURLResponse, http.statusCode >= 400 { loadCopy(); return .cancel }
        return .allow
    }
    /// Only the game itself may open here. Nothing else gets near the camera and the flash.
    private func trusted(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.isFileURL || (url.scheme == "https" && url.host == Self.home.host && url.path.hasPrefix("/wink-duel/"))
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        trusted(action.request.url) || action.request.url?.scheme == "about" ? .allow : .cancel
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { stop(); webView.reload() }
    func webView(_ webView: WKWebView, requestDeviceOrientationAndMotionPermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.grant)
    }

    // MARK: what the page asks for

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, trusted(web.url), let v = message.body as? [NSNumber], v.count == 12 else { return }
        lens.look = v.map(\.floatValue)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, trusted(web.url), let m = message.body as? [String: Any], let kind = m["k"] as? String else { return replyHandler(nil, "refused") }
        switch kind {
        case "camera":
            torch.level = (m["level"] as? NSNumber)?.floatValue ?? torch.level
            busy = false
            camera.start { [weak self] result in
                guard let self else { return }
                switch result {
                case .failure(let error): replyHandler(["error": error.rawValue], nil)
                case .success(let focal):
                    self.torch.device = self.camera.device
                    self.lens.running = true
                    UIApplication.shared.isIdleTimerDisabled = true
                    self.haptics.start()
                    replyHandler(["w": Camera.width, "h": Camera.height, "focal": focal], nil)
                }
            }
        case "stop": stop(); replyHandler(true, nil)
        case "torch": torch.set((m["on"] as? NSNumber)?.boolValue ?? false) { did in replyHandler(did, nil) }
        case "level": torch.level = (m["level"] as? NSNumber)?.floatValue ?? torch.level; replyHandler(true, nil)
        case "haptic": haptics.play(m["kind"] as? String ?? ""); replyHandler(true, nil)
        case "red": glow((m["on"] as? NSNumber)?.boolValue ?? false); replyHandler(true, nil)
        case "note": Rehearsal.note(m["text"] as? String ?? ""); replyHandler(true, nil)
        default: replyHandler(nil, "unknown")
        }
    }

    /// While you're out the page is solid red. Full screen brightness makes it light up your face.
    private func glow(_ on: Bool) {
        guard on != red else { return }
        red = on
        if on { brightness = UIScreen.main.brightness; UIScreen.main.brightness = 1 } else if let b = brightness { UIScreen.main.brightness = b; brightness = nil }
    }
    private func stop() {
        torch.set(false) { _ in }
        camera.stop()
        lens.running = false
        glow(false)
        UIApplication.shared.isIdleTimerDisabled = false
    }
    private func moved(away: Bool) {
        if away { glow(false); torch.set(false) { _ in } } else { haptics.start() }
    }

    // MARK: what the camera sees

    /// Called on the camera's queue.
    private func seen(_ picture: CVPixelBuffer, _ lights: [Light], _ taken: Double) {
        lens.show(picture)
        let list = lights.map { String(format: "%.2f,%.2f,%d,%d", $0.x, $0.y, $0.area, $0.big ? 1 : 0) }.joined(separator: ",")
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.busy else { return }      // never let pictures pile up: a late circle is worse than a skipped picture
            self.busy = true
            let sent = CMTimeGetSeconds(CMClockGetTime(CMClockGetHostTimeClock())) * 1000
            self.web.evaluateJavaScript("window.WINK_FRAME&&WINK_FRAME(\(taken),\(sent),[\(list)]);0") { _, _ in self.busy = false }
        }
    }
}
