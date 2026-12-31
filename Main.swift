// Vencord for iOS (unofficial): Discord's web app with Vencord in it, as Vendroid does on Android. GPL-3.0.
import SwiftUI
import WebKit

let discord = ["stable": "https://discord.com", "ptb": "https://ptb.discord.com", "canary": "https://canary.discord.com"]
let set = UserDefaults.standard
func isDiscord(_ h: String?) -> Bool { guard let h = h?.lowercased() else { return false }; return h == "discord.com" || h.hasSuffix(".discord.com") }

/// Vencord's two files: the ones that came with the app, or newer ones from Vencord's own releases.
enum Bundle_ {
    static let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("vencord")
    static func read(_ n: String) -> String {
        if let s = try? String(contentsOf: dir.appendingPathComponent(n), encoding: .utf8), !s.isEmpty { return s }
        return (try? String(contentsOf: Bundle.main.bundleURL.appendingPathComponent(n), encoding: .utf8)) ?? ""
    }
    /// The first line is "// Vencord 39263b0".
    static func version(_ js: String) -> String { js.prefix(100).split(separator: "\n").first?.split(separator: " ").last.map(String.init) ?? "?" }
    struct Bad: LocalizedError { let errorDescription: String? }
    static func get(_ u: String) async throws -> Data {
        var r = URLRequest(url: URL(string: u)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30); r.setValue("vencord-ios", forHTTPHeaderField: "User-Agent")
        let (d, a) = try await URLSession.shared.data(for: r); let c = (a as? HTTPURLResponse)?.statusCode ?? 0
        guard c == 200 else { throw Bad(errorDescription: "GitHub answered \(c)") }; return d
    }
    /// True if a newer version was stored; it is used from the next reload on.
    static func update() async throws -> Bool {
        let repo = "Vendicated/Vencord", j = try JSONSerialization.jsonObject(with: await get("https://api.github.com/repos/\(repo)/releases/tags/devbuild")) as? [String: Any]
        guard let new = (j?["name"] as? String)?.split(separator: " ").last.map(String.init) else { throw Bad(errorDescription: "GitHub's answer made no sense") }
        if new == version(read("browser.js")) { return false }
        let from = "https://github.com/\(repo)/releases/download/devbuild/", js = try await get(from + "browser.js"), css = try await get(from + "browser.css")
        guard js.count > 200_000, css.count > 1000, let s = String(data: js, encoding: .utf8), version(s) == new else { throw Bad(errorDescription: "The download was incomplete") }
        let fm = FileManager.default, tmp = dir.appendingPathExtension("new"); try? fm.removeItem(at: tmp); try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        try js.write(to: tmp.appendingPathComponent("browser.js")); try css.write(to: tmp.appendingPathComponent("browser.css")); try? fm.removeItem(at: dir); try fm.moveItem(at: tmp, to: dir); return true
    }
}

final class Page: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply {
    static weak var now: Page?
    var web: WKWebView!, looks: NSKeyValueObservation?, light = true, died = Date.distantPast
    let bare: URLSession = { let c = URLSessionConfiguration.ephemeral; c.httpShouldSetCookies = false; c.httpCookieAcceptPolicy = .never; c.timeoutIntervalForRequest = 30; return URLSession(configuration: c) }()
    override var preferredStatusBarStyle: UIStatusBarStyle { light ? .lightContent : .darkContent }

    override func viewDidLoad() {
        super.viewDidLoad(); Page.now = self
        let dark = UIColor(red: 0.10, green: 0.10, blue: 0.12, alpha: 1); view.backgroundColor = dark
        let c = WKWebViewConfiguration(); c.allowsInlineMediaPlayback = true; c.mediaTypesRequiringUserActionForPlayback = []; let v = UIDevice.current.systemVersion
        c.applicationNameForUserAgent = "Version/\(v) Mobile/15E148 Safari/604.1"       // what Safari adds
        c.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "app")
        web = WKWebView(frame: .zero, configuration: c); web.navigationDelegate = self; web.uiDelegate = self; web.isOpaque = false; web.backgroundColor = dark
        web.scrollView.bounces = false; web.scrollView.contentInsetAdjustmentBehavior = .never; web.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(web); let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([web.topAnchor.constraint(equalTo: safe.topAnchor), web.leftAnchor.constraint(equalTo: safe.leftAnchor), web.rightAnchor.constraint(equalTo: safe.rightAnchor), web.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)])
        looks = web.observe(\.underPageBackgroundColor) { [weak self] w, _ in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard let self, let c = w.underPageBackgroundColor, c.getRed(&r, green: &g, blue: &b, alpha: &a), a > 0.99 else { return }
            self.view.backgroundColor = c; self.light = r * 0.3 + g * 0.6 + b * 0.1 < 0.5; self.setNeedsStatusBarAppearanceUpdate()
        }
        let e = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(edge)); e.edges = .left; view.addGestureRecognizer(e); web.scrollView.panGestureRecognizer.require(toFail: e)
        start()
        if set.object(forKey: "auto") as? Bool ?? true { Task { _ = try? await Bundle_.update() } }
    }
    /// (Re)loads Discord with the present settings and the present Vencord.
    func start() {
        let u = web.configuration.userContentController; u.removeAllUserScripts()
        func add(_ s: String) { u.addUserScript(WKUserScript(source: s, injectionTime: .atDocumentStart, forMainFrameOnly: true)) }
        func own(_ n: String) -> String { (try? String(contentsOf: Bundle.main.bundleURL.appendingPathComponent(n), encoding: .utf8)) ?? "" }
        add(own("before.js")); if !set.bool(forKey: "safe") { add(Bundle_.read("browser.js")) }
        let css = String(data: try! JSONEncoder().encode(Bundle_.read("browser.css")), encoding: .utf8)!
        add(own("after.js").replacingOccurrences(of: "\"@CSS@\"", with: css))
        web.customUserAgent = set.bool(forKey: "desktop") ? "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(UIDevice.current.systemVersion) Safari/605.1.15" : nil
        web.load(URLRequest(url: URL(string: discord[set.string(forKey: "branch") ?? "stable"]! + "/channels/@me")!))
    }
    @objc func edge(_ g: UIGestureRecognizer) { if g.state == .began { web.evaluateJavaScript("window.VencordMobile?.onBackPress()") } }
    override var canBecomeFirstResponder: Bool { true }
    override func motionEnded(_ m: UIEvent.EventSubtype, with e: UIEvent?) { if m == .motionShake { settings() } }
    func settings() { guard presentedViewController == nil else { return }; present(UIHostingController(rootView: Settings()), animated: true) }
    func say(_ t: String, _ a: [UIAlertAction], field: String? = nil) -> UIAlertController {
        let c = UIAlertController(title: nil, message: t, preferredStyle: .alert); if let f = field { c.addTextField { $0.text = f } }; a.forEach(c.addAction)
        var top: UIViewController = self; while let p = top.presentedViewController { top = p }; top.present(c, animated: true); return c
    }

    // What the page may ask of the app.
    func userContentController(_: WKUserContentController, didReceive m: WKScriptMessage, replyHandler reply: @escaping (Any?, String?) -> Void) {
        guard m.frameInfo.isMainFrame, isDiscord(m.frameInfo.securityOrigin.host), let b = m.body as? [String: Any] else { return reply(nil, "not allowed") }
        switch b["op"] as? String {
        case "settings": settings(); reply(nil, nil)
        case "open": if let s = b["url"] as? String, let u = URL(string: s), ["https", "http"].contains(u.scheme) { UIApplication.shared.open(u) }; reply(nil, nil)
        case "css": guard presentedViewController == nil else { return reply(nil, nil) }; present(UIHostingController(rootView: Editor(text: b["text"] as? String ?? "") { reply($0, nil) }), animated: true)
        case "fetch":
            // Public https addresses only, never the home network.
            guard let s = b["url"] as? String, let u = URL(string: s), u.scheme == "https", let h = u.host, h.contains("."), !h.contains(":"), !h.hasSuffix(".local"), h.rangeOfCharacter(from: .letters) != nil else { return reply(nil, "not allowed") }
            var r = URLRequest(url: u); r.httpMethod = b["method"] as? String ?? "GET"; r.httpBody = (b["body"] as? String)?.data(using: .utf8); for (k, v) in b["headers"] as? [String: String] ?? [:] { r.setValue(v, forHTTPHeaderField: k) }
            Task { @MainActor in
                do {
                    let (d, a) = try await bare.data(for: r); guard let a = a as? HTTPURLResponse, d.count < 30_000_000 else { return reply(nil, "too big") }
                    var hs: [String: String] = [:]; for (k, v) in a.allHeaderFields { if let k = k as? String, let v = v as? String, !["set-cookie", "content-encoding", "content-length"].contains(k.lowercased()) { hs[k] = v } }
                    reply(["status": a.statusCode, "headers": hs, "body": d.base64EncodedString()] as [String: Any], nil)
                } catch { reply(nil, error.localizedDescription) }
            }
        default: reply(nil, "unknown")
        }
    }

    // Discord stays here, everything else opens in Safari.
    func webView(_: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler go: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = a.request.url, a.targetFrame?.isMainFrame ?? false else { return go(.allow) }
        if (u.scheme == "https" && isDiscord(u.host)) || u.absoluteString == "about:blank" { return go(.allow) }
        go(.cancel); if ["https", "http", "mailto"].contains(u.scheme) { UIApplication.shared.open(u) }
    }
    func webView(_ w: WKWebView, createWebViewWith _: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures _: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url, ["https", "http", "mailto"].contains(u.scheme) { UIApplication.shared.open(u) }; return nil
    }
    func webView(_: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError e: Error) {
        let n = e as NSError; if n.code == NSURLErrorCancelled || (n.domain == "WebKitErrorDomain" && n.code == 102) { return }
        _ = say("Can't reach Discord.\n\(e.localizedDescription)", [UIAlertAction(title: "Try again", style: .default) { _ in self.start() }])
    }
    func webViewWebContentProcessDidTerminate(_: WKWebView) {
        if Date().timeIntervalSince(died) > 20 { died = Date(); web.reload() } else { _ = say("Discord keeps stopping.", [UIAlertAction(title: "Try again", style: .default) { _ in self.start() }, UIAlertAction(title: "App settings", style: .default) { _ in self.settings() }]) }
    }
    func webView(_: WKWebView, requestMediaCapturePermissionFor o: WKSecurityOrigin, initiatedByFrame _: WKFrameInfo, type _: WKMediaCaptureType, decisionHandler go: @escaping (WKPermissionDecision) -> Void) { go(isDiscord(o.host) ? .grant : .deny) }
    func webView(_: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame _: WKFrameInfo, completionHandler d: @escaping () -> Void) { _ = say(m, [UIAlertAction(title: "OK", style: .default) { _ in d() }]) }
    func webView(_: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame _: WKFrameInfo, completionHandler d: @escaping (Bool) -> Void) { _ = say(m, [UIAlertAction(title: "Cancel", style: .cancel) { _ in d(false) }, UIAlertAction(title: "OK", style: .default) { _ in d(true) }]) }
    func webView(_: WKWebView, runJavaScriptTextInputPanelWithPrompt m: String, defaultText t: String?, initiatedByFrame _: WKFrameInfo, completionHandler d: @escaping (String?) -> Void) {
        weak var c: UIAlertController?; c = say(m, [UIAlertAction(title: "Cancel", style: .cancel) { _ in d(nil) }, UIAlertAction(title: "OK", style: .default) { _ in d(c?.textFields?.first?.text) }], field: t ?? "")
    }
}

struct Settings: View {
    @Environment(\.dismiss) var close
    @AppStorage("desktop") var desktop = false
    @AppStorage("branch") var branch = "stable"
    @AppStorage("auto") var auto = true
    @AppStorage("safe") var safe = false
    @State var state = ""
    @State var busy = false
    @State var version = Bundle_.version(Bundle_.read("browser.js"))
    func reload() { Page.now?.start() }
    var body: some View {
        NavigationView {
            Form {
                Section(footer: Text("Desktop layout shows everything, but small. Changing the Discord version signs you out.")) {
                    Toggle("Desktop layout", isOn: $desktop).onChange(of: desktop) { _ in reload() }
                    Picker("Discord version", selection: $branch) { Text("Stable").tag("stable"); Text("PTB").tag("ptb"); Text("Canary").tag("canary") }.onChange(of: branch) { _ in reload() }
                }
                Section(header: Text("Vencord \(version)"), footer: Text(state)) {
                    Toggle("Update by itself", isOn: $auto)
                    Button("Check for updates") {
                        busy = true; state = "Checking…"
                        Task { @MainActor in do { let n = try await Bundle_.update(); version = Bundle_.version(Bundle_.read("browser.js")); state = n ? "Updated." : "Up to date."; if n { reload() } } catch { state = error.localizedDescription }; busy = false }
                    }.disabled(busy)
                    Button("Go back to the built-in version") { try? FileManager.default.removeItem(at: Bundle_.dir); auto = false; version = Bundle_.version(Bundle_.read("browser.js")); state = "Updates are off now."; reload() }
                }
                Section(footer: Text("If Discord won't start, this shows it without Vencord. Shake the phone to get back here.")) {
                    Toggle("Turn Vencord off", isOn: $safe).onChange(of: safe) { _ in reload() }
                    Button("Reload Discord") { reload(); close() }
                }
                Section(footer: Text("Unofficial. Not made or endorsed by the Vencord team or Discord. Discord's rules don't allow modified clients; use it at your own risk.\n\nBuilt on Vencord by Vendicated and contributors, and modelled on Vendroid. Free software under the GPL 3.0, without any warranty.")) {
                    Link("Vencord", destination: URL(string: "https://github.com/Vendicated/Vencord")!); Link("Vendroid", destination: URL(string: "https://github.com/Vencord/Vendroid")!); Link("License", destination: URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!)
                }
            }.navigationTitle("Vencord for iOS").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { close() } }
        }.navigationViewStyle(.stack)
    }
}
/// For Vencord's QuickCSS.
struct Editor: View {
    @Environment(\.dismiss) var close
    @State var text: String
    let done: (String?) -> Void
    var body: some View {
        NavigationView {
            TextEditor(text: $text).font(.system(size: 14, design: .monospaced)).autocorrectionDisabled().textInputAutocapitalization(.never).padding(.horizontal, 8)
                .navigationTitle("QuickCSS").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { done(nil); close() } }; ToolbarItem(placement: .confirmationAction) { Button("Save") { done(text); close() } } }
        }.navigationViewStyle(.stack).interactiveDismissDisabled()
    }
}

@main final class App: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_: UIApplication, didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds); window!.rootViewController = Page(); window!.makeKeyAndVisible()
        #if TEST
        Task { await steps() }
        #endif
        return true
    }
}
