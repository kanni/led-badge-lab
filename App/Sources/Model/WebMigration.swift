import Foundation
import WebKit

/// Version 2 of this app was a web page that kept its designs in the web view's storage.
/// This opens an empty page at the same address in a web view that is never shown, reads that
/// storage once, and hands the result over. It is the only place where the app uses a web view.
final class WebMigration: NSObject, WKURLSchemeHandler, WKNavigationDelegate {
    private static let doneKey = "webStorageMigrated"
    private static let triesKey = "webStorageMigrationTries"
    private static let scheme = "ledlab"
    private static let page = URL(string: "ledlab://app/index.html")!

    private var webView: WKWebView?
    private var completion: ((AppState?) -> Void)?
    private var timeout: DispatchWorkItem?

    static var isNeeded: Bool {
        let defaults = UserDefaults.standard
        return !defaults.bool(forKey: doneKey) && defaults.integer(forKey: triesKey) < 3
    }

    /// Calls back on the main thread, with nil if there was nothing to take over.
    func run(completion: @escaping (AppState?) -> Void) {
        let defaults = UserDefaults.standard
        defaults.set(defaults.integer(forKey: Self.triesKey) + 1, forKey: Self.triesKey)
        self.completion = completion

        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(self, forURLScheme: Self.scheme)
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        webView.navigationDelegate = self
        self.webView = webView

        let timeout = DispatchWorkItem { [weak self] in self?.finish(nil, done: false) }
        self.timeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: timeout)
        webView.load(URLRequest(url: Self.page))
    }

    private func finish(_ state: AppState?, done: Bool) {
        guard let completion = completion else { return }
        self.completion = nil
        timeout?.cancel()
        timeout = nil
        webView?.navigationDelegate = nil
        webView = nil
        if done { UserDefaults.standard.set(true, forKey: Self.doneKey) }
        completion(state)
    }

    // MARK: WKURLSchemeHandler

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let html = Data("<!DOCTYPE html><html><head><meta charset=\"utf-8\"></head><body></body></html>".utf8)
        let headers = [
            "Content-Type": "text/html; charset=utf-8",
            "Content-Length": String(html.count),
            "Cache-Control": "no-store"
        ]
        guard let url = urlSchemeTask.request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
            urlSchemeTask.didFailWithError(URLError(.badServerResponse))
            return
        }
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(html)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let script = """
        (function(){try{return JSON.stringify({main:localStorage.getItem('led-lab-1'),\
        pace:localStorage.getItem('ledlab-pace'),ui:localStorage.getItem('ledlab-ui')})}catch(e){return ''}})()
        """
        webView.evaluateJavaScript(script) { [weak self] result, _ in
            guard let self = self else { return }
            guard let text = result as? String, !text.isEmpty,
                  let values = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
                self.finish(nil, done: false)
                return
            }
            let state = LegacyImport.state(main: values["main"] as? String, pace: values["pace"] as? String,
                                           ui: values["ui"] as? String)
            self.finish(state, done: true)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(nil, done: false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(nil, done: false)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        finish(nil, done: false)
    }
}
