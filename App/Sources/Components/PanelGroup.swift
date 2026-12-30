import SwiftUI

/// The scrolling part of a screen behind the main panel: groups below each other on the panel,
/// no wider than the controls can use.
struct PanelScroll<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 14)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

/// A recessed box with controls. Unlike `SettingsGroup`, the caption and the note can be left out,
/// and the caption can carry a small key at its right end.
struct PanelGroup<Content: View, Accessory: View>: View {
    private let title: String
    private let note: String
    private let content: Content
    private let accessory: Accessory

    init(_ title: String = "", note: String = "",
         @ViewBuilder content: () -> Content, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.note = note
        self.content = content()
        self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty {
                HStack(alignment: .bottom, spacing: 8) {
                    PanelCaption(title: title)
                    Spacer(minLength: 0)
                    accessory
                }
            }
            content
                .padding(10)
                .frame(maxWidth: .infinity)
                .panelWell()
            if !note.isEmpty {
                PanelNote(text: note)
            }
        }
    }
}

extension PanelGroup where Accessory == EmptyView {
    init(_ title: String = "", note: String = "", @ViewBuilder content: () -> Content) {
        self.init(title, note: note, content: content, accessory: { EmptyView() })
    }
}

/// The small lettering above a group.
struct PanelCaption: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(Panel.text(10))
            .foregroundStyle(Panel.dim)
            .lineLimit(1)
            .padding(.leading, 4)
            .accessibilityLabel(Text(title))
            .accessibilityAddTraits(.isHeader)
    }
}

/// One sentence below a group.
struct PanelNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Panel.text(11, weight: .regular))
            .foregroundStyle(Panel.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}
