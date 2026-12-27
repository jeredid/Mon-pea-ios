import SwiftUI
import WebKit

/// Une seule page web pour tous les onglets non natifs : deux pages ouvertes en même temps pourraient écraser leurs saisies.
@MainActor @Observable final class WebHost: NSObject, WKNavigationDelegate, WKUIDelegate {
    @ObservationIgnored let view: WKWebView
    @ObservationIgnored private var page = "wl"
    @ObservationIgnored private var base: URL?
    @ObservationIgnored private var ready = false
    private(set) var failed = false

    static let css = """
    @media(max-width:759px){nav,body::after{display:none!important}
    body{padding-top:calc(env(safe-area-inset-top,0px) + 6px)!important;padding-bottom:calc(env(safe-area-inset-bottom,0px) + 14px)!important}
    #modal{padding-bottom:calc(env(safe-area-inset-bottom,0px) + 28px)!important}}
    """
    override init() {
        let c = WKWebViewConfiguration(), js = "(()=>{const s=document.createElement('style');s.textContent=`\(Self.css)`;document.head.appendChild(s);window.refit&&refit()})()"
        c.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        view = WKWebView(frame: .zero, configuration: c)
        super.init()
        view.navigationDelegate = self; view.uiDelegate = self
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.isOpaque = false; view.backgroundColor = .clear
        view.allowsLinkPreview = false
    }
    func show(_ p: String, _ b: URL) {
        page = p
        if base != b || failed || !ready { base = b; failed = false; ready = false; view.load(URLRequest(url: URL(string: b.absoluteString + "/#" + p)!, timeoutInterval: 10)) }
        else { go() }
    }
    func reset() { base = nil }
    private func go() { view.evaluateJavaScript("if(curT!=='\(page)'){closeAsset();const d=document.getElementById('bDlg');if(d&&d.open)d.close();showTab('\(page)')}") }

    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { ready = true; go() }
    func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { fail(e) }
    func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { fail(e) }
    private func fail(_ e: Error) { if (e as NSError).code != NSURLErrorCancelled { failed = true } }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { ready = false; w.reload() }
    // Les liens vers l'extérieur (actualités) s'ouvrent dans Safari
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url, u.scheme == "https" { UIApplication.shared.open(u) }
        return nil
    }
}

struct WebPage: View {
    let page: String
    @Environment(WebHost.self) private var web
    @Environment(Store.self) private var store
    @State private var shown = false
    var body: some View {
        ZStack {
            Fond()
            if web.failed || (store.base == nil && store.error != nil) {
                ContentUnavailableView {
                    Label("Le NAS ne répond pas.", systemImage: "wifi.exclamationmark")
                } actions: { Button("Réessayer") { Task { await store.refresh(); open() } }.buttonStyle(.glassProminent) }
            } else if shown { Hote(web: web.view).ignoresSafeArea() }
        }
        .onAppear { shown = true; open() }
        .onDisappear { shown = false }
        .onChange(of: store.base) { if shown { open() } }
    }
    private func open() { if let b = store.base { web.show(page, b) } }
}

/// Accueille la page partagée dans l'onglet affiché
private struct Hote: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> UIView { let v = UIView(); poser(v); return v }
    func updateUIView(_ v: UIView, context: Context) { if web.superview == nil { poser(v) } }
    private func poser(_ v: UIView) {
        web.removeFromSuperview(); web.frame = v.bounds; web.autoresizingMask = [.flexibleWidth, .flexibleHeight]; v.addSubview(web)
    }
}
