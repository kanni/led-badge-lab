import SwiftUI
import UIKit

/// Keeping, sharing and copying what the badge would show.
struct ShareSheet: View {
    let model: LabModel
    @Environment(\.ledTint) private var tint

    init(model: LabModel) {
        self.model = model
    }

    private var fileName: String {
        Export.fileName(model.exportName)
    }

    var body: some View {
        PanelSheet(title: "SHARE", name: "Share", detents: [.medium]) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    keepRow
                    badgeMagicRow
                    designRow
                    copyRow
                    editorRow
                    notice
                }
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 14)
            }
        }
    }

    /// A key with one line below it that says what it does.
    private func row<Key: View>(_ note: String, @ViewBuilder key: () -> Key) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            key()
                .frame(height: 44)
            Text(note)
                .font(Panel.text(11, weight: .regular))
                .foregroundStyle(Panel.dim)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private var keepRow: some View {
        row("Keeps everything that shows, with all its layers, in the Library.") {
            PanelActionKey(title: "KEEP IN MY DESIGNS", name: "Keep in My Designs", symbol: "bookmark") {
                model.keep()
            }
        }
    }

    private var badgeMagicRow: some View {
        row("The finished frames, for the Badge Magic app.") {
            PanelShareKey(title: "SHARE BADGE MAGIC FILE", name: "Share Badge Magic File",
                          item: BadgeMagicFile(name: fileName, json: model.sharedBadgeMagicJSON),
                          preview: fileName)
        }
    }

    private var designRow: some View {
        row("The design itself. LED Lab opens it again with Import in My Designs.") {
            PanelShareKey(title: "SHARE DESIGN FILE", name: "Share Design File",
                          item: SharedDesignFile(name: fileName, art: model.art),
                          preview: fileName)
        }
    }

    private var copyRow: some View {
        row("The Badge Magic file as text on the clipboard.") {
            PanelActionKey(title: "COPY JSON", name: "Copy JSON", symbol: "doc.on.doc") {
                UIPasteboard.general.string = model.badgeMagicJSON()
                model.say("Copied")
            }
        }
    }

    private var editorRow: some View {
        row("Paste it in the web badge editor under Import JSON.") {
            PanelActionKey(title: "COPY FOR WEB BADGE EDITOR", name: "Copy for Web Badge Editor", symbol: "doc.on.clipboard") {
                UIPasteboard.general.string = model.editorCode()
                model.say("Copied. Paste it in the web badge editor under Import JSON.")
            }
        }
    }

    /// The confirmation of the last key, which the main screen shows behind the sheet.
    @ViewBuilder
    private var notice: some View {
        if !model.notice.isEmpty {
            Label(model.notice, systemImage: "checkmark")
                .font(Panel.text(11, weight: .medium))
                .foregroundStyle(Panel.lit(tint))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }
}
