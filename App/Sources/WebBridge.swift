import UIKit
import WebKit

/// Connects the page to the phone.
///
/// The page posts {id, cmd, ...} to the message handler "ledlab". The app answers by calling
/// window.__ledLabEvent({id, type, message, code}), where type is "status" any number of times
/// and then "done" or "error" once.
@MainActor
final class WebBridge: NSObject, WKNavigationDelegate {
    static let name = "ledlab"

    weak var webView: WKWebView?
    private let sender: BadgeSender
    private var sendID: Int?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    init(sender: BadgeSender) {
        self.sender = sender
        super.init()
        sender.onEvent = { [weak self] event in
            self?.handle(event)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
    }

    // MARK: From the page

    func receive(_ message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              let webView = webView, message.webView === webView,
              webView.url?.scheme == LabSchemeHandler.scheme,
              let body = message.body as? [String: Any],
              let id = body["id"] as? Int,
              let command = body["cmd"] as? String else { return }

        switch command {
        case "send":
            send(body["data"] as? String ?? "", careful: body["careful"] as? Bool ?? false, id: id)
        case "cancel":
            sender.cancel()
            reply(id, "done")
        case "copy":
            UIPasteboard.general.string = body["text"] as? String ?? ""
            reply(id, "done")
        case "save":
            share(body["text"] as? String ?? "", named: body["name"] as? String ?? "", id: id)
        case "settings":
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
            reply(id, "done")
        default:
            reply(id, "error", "This version of the app does not know that command.")
        }
    }

    // MARK: To the page

    private func reply(_ id: Int, _ type: String, _ message: String = "", code: String = "") {
        let event: [String: Any] = ["id": id, "type": type, "message": message, "code": code]
        guard let data = try? JSONSerialization.data(withJSONObject: event),
              let json = String(data: data, encoding: .utf8) else { return }
        webView?.evaluateJavaScript("window.__ledLabEvent&&window.__ledLabEvent(\(json));0", completionHandler: nil)
    }

    // MARK: Sending

    private func send(_ base64: String, careful: Bool, id: Int) {
        guard !sender.isBusy else {
            reply(id, "error", "The badge is still busy with the last pattern.", code: "busy")
            return
        }
        guard let data = Data(base64Encoded: base64) else {
            reply(id, "error", "The badge data is not valid, so nothing was sent.", code: "invalid")
            return
        }
        sendID = id
        UIApplication.shared.isIdleTimerDisabled = true // Keep the screen on while sending.
        _ = sender.start([UInt8](data), careful: careful)
    }

    private func handle(_ event: BadgeSender.Event) {
        guard let id = sendID else { return }
        switch event {
        case .status(let message):
            reply(id, "status", message)
        case .done(let message):
            sendEnded()
            reply(id, "done", message)
        case .failed(let code, let message):
            sendEnded()
            reply(id, "error", message, code: code)
        }
    }

    private func sendEnded() {
        sendID = nil
        UIApplication.shared.isIdleTimerDisabled = false
        endBackgroundTask()
    }

    // MARK: Background

    @objc private func appDidEnterBackground() {
        guard sender.isBusy else { return }
        guard sender.isUsingBadge else {
            sender.stopForBackground()
            return
        }
        // iOS usually allows about 30 seconds, which is enough for most patterns.
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Send to badge") { [weak self] in
            self?.sender.stopForBackground()
            self?.endBackgroundTask()
        }
        if backgroundTask == .invalid {
            sender.stopForBackground()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        let task = backgroundTask
        backgroundTask = .invalid
        UIApplication.shared.endBackgroundTask(task)
    }

    // MARK: Saving

    private func share(_ text: String, named name: String, id: Int) {
        guard let webView = webView, var presenter = webView.window?.rootViewController else {
            reply(id, "error", "The share sheet could not open.")
            return
        }
        while let next = presenter.presentedViewController, !next.isBeingDismissed {
            presenter = next
        }
        if presenter is UIActivityViewController {
            reply(id, "error", "The share sheet is already open.")
            return
        }
        let cleaned = name.components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: "-")
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(cleaned.isEmpty || cleaned.hasPrefix(".") ? "Function.json" : cleaned)
        do {
            try Data(text.utf8).write(to: file, options: .atomic)
        } catch {
            reply(id, "error", error.localizedDescription)
            return
        }

        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        sheet.completionWithItemsHandler = { [weak self] activity, completed, _, error in
            if completed {
                self?.reply(id, "done")
            } else if let error = error {
                self?.reply(id, "error", error.localizedDescription)
            } else if activity == nil {
                self?.reply(id, "error", "Not saved.", code: "cancelled")
            }
            // Otherwise one choice was cancelled and the sheet is still open.
        }
        // iPad shows the sheet as a popover and needs to know where.
        sheet.popoverPresentationController?.sourceView = webView
        sheet.popoverPresentationController?.sourceRect = CGRect(x: webView.bounds.midX, y: webView.bounds.midY, width: 0, height: 0)
        sheet.popoverPresentationController?.permittedArrowDirections = []
        presenter.present(sheet, animated: true)
    }

    // MARK: WKNavigationDelegate

    /// iOS can stop the page's process to free memory. Load it again. Its settings are stored.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        sender.cancel()
        webView.load(URLRequest(url: LabSchemeHandler.page))
    }
}
