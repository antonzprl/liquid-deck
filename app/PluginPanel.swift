// The part of the Inspector for a button of an Elgato plugin: install it, or its own settings page.
import SwiftUI
import WebKit

struct PluginSection: View {
    @ObservedObject var s: Studio
    let i: Int, key: Key
    var body: some View {
        let ph = s.plugins, name = key.opts?["pluginName"] ?? key.opts?["plugin"] ?? ""
        if let p = ph?.plugin(key), ph?.action(key) != nil {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(p.name)\(p.author.isEmpty ? "" : " by \(p.author)")").foregroundStyle(.white.opacity(0.6))
                if p.html { Text("This plugin is made as a web page, which Liquid Deck can’t run yet.").foregroundStyle(Color(hex: "#ff9f0a")).fixedSize(horizontal: false, vertical: true) }
                SettingsPage(s: s, ctx: "p\(s.page.id)-\(i)").id("p\(s.page.id)-\(i)")
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(ph?.plugin(key) != nil ? "The installed version of this plugin doesn’t have this action." : "This button needs the Elgato plugin “\(name)”. Install it to use the button: its settings came along.")
                    .foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 16) {
                    Button("Install Plugin…") { s.choosePlugin() }
                    Button("Find It on GitHub") { if let u = URL(string: "https://github.com/search?type=repositories&q=" + ((name + " stream deck plugin").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")) { NSWorkspace.shared.open(u) } }
                        .help("Plugins from Elgato’s Marketplace are locked to Elgato’s app; open ones work here")
                }.buttonStyle(.plain).foregroundStyle(Color(hex: "#64b5ff")).fontWeight(.medium)
            }
        }
    }
}

/// the plugin's own settings page (its "Property Inspector"), connected to the plugin like in Elgato's app
struct SettingsPage: NSViewRepresentable {
    let s: Studio, ctx: String
    @State private var height: CGFloat = 60
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var call = "", opened = false, ctx = "", s: Studio?
        var grow: ((CGFloat) -> Void)?
        func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
            w.evaluateJavaScript(call) { _, e in if let e { log("settings page: \(e.localizedDescription)") } }
            if !opened { opened = true; s?.plugins?.settingsPage(opened: ctx, true) }
        }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { if let h = m.body as? Double { grow?(CGFloat(h)) } }
        /// only its own files and the web; links open in the browser
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler d: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if a.navigationType == .linkActivated, let u = a.request.url, ["http", "https"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u); d(.cancel) } else { d(.allow) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration(), cc = context.coordinator
        // tells the window how tall the page is, so it needs no scrolling of its own
        c.userContentController.addUserScript(WKUserScript(source: "new ResizeObserver(() => webkit.messageHandlers.height.postMessage(document.documentElement.scrollHeight)).observe(document.documentElement)", injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        c.userContentController.add(cc, name: "height")
        let w = WKWebView(frame: .zero, configuration: c)
        w.setValue(false, forKey: "drawsBackground")
        w.navigationDelegate = cc
        cc.ctx = ctx; cc.s = s
        cc.grow = { h in DispatchQueue.main.async { height = max(40, min(900, h)) } }
        if let page = s.plugins?.settingsPage(ctx) { cc.call = page.call; w.loadFileURL(page.url, allowingReadAccessTo: page.root) }
        else { w.loadHTMLString("<body style='font:13px -apple-system;color:#ffffff99;margin:0'>This button has no settings of its own.</body>", baseURL: nil) }
        return w
    }
    func updateNSView(_ w: WKWebView, context: Context) {}
    static func dismantleNSView(_ w: WKWebView, coordinator c: Coordinator) {
        w.configuration.userContentController.removeScriptMessageHandler(forName: "height")
        if c.opened { c.s?.plugins?.settingsPage(opened: c.ctx, false) }
    }
    func sizeThatFits(_ p: ProposedViewSize, nsView: WKWebView, context: Context) -> CGSize? { CGSize(width: p.width ?? 300, height: height) }
}
