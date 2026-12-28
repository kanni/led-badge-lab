import Foundation
import WebKit

/// Serves the bundled page as ledlab://app/index.html.
/// A fixed address gives the page a fixed origin, so its localStorage survives restarts and updates.
final class LabSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "ledlab"
    static let page = URL(string: "ledlab://app/index.html")!

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let url = urlSchemeTask.request.url ?? Self.page
        guard url.path == Self.page.path,
              let file = Bundle.main.url(forResource: "index", withExtension: "html"),
              let html = try? Data(contentsOf: file) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let headers = [
            "Content-Type": "text/html; charset=utf-8",
            "Content-Length": String(html.count),
            "Cache-Control": "no-store",
            // The page is one file. This keeps it from loading or contacting anything else.
            "Content-Security-Policy": "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:"
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
            urlSchemeTask.didFailWithError(URLError(.badServerResponse))
            return
        }
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(html)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        // Each request is answered in full above, so there is nothing to stop.
    }
}
