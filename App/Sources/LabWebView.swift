import SwiftUI
import UIKit
import WebKit

struct LabWebView: UIViewRepresentable {
    let sender: BadgeSender

    func makeCoordinator() -> WebBridge {
        WebBridge(sender: sender)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(LabSchemeHandler(), forURLScheme: LabSchemeHandler.scheme)
        configuration.userContentController.add(WeakMessageHandler(context.coordinator), name: WebBridge.name)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        let background = UIColor(named: "PageBackground")
        webView.isOpaque = false // No white flash before the page is drawn.
        webView.backgroundColor = background
        webView.scrollView.backgroundColor = background
        webView.navigationDelegate = context.coordinator
        #if DEBUG
        if #available(iOS 16.4, *) {
            webView.isInspectable = true
        }
        #endif
        context.coordinator.webView = webView
        webView.load(URLRequest(url: LabSchemeHandler.page))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}

/// WebKit keeps its message handler alive. This link keeps that from holding on to the bridge.
@MainActor
final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WebBridge?

    init(_ target: WebBridge) {
        self.target = target
        super.init()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.receive(message)
    }
}
