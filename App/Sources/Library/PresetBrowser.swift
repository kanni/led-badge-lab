import SwiftUI
import UIKit

/// The overview of everything that can be loaded. Shown as a sheet; the badge preview stays visible at its top.
struct PresetBrowser: View {
    let model: LabModel
    @State private var tab: BrowserTab
    /// False while the app is not in front, so that nothing plays then.
    @State private var isActive = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: LabModel) {
        self.model = model
        _tab = State(initialValue: BrowserTab(kind: model.design.kind))
    }

    var body: some View {
        VStack(spacing: 0) {
            BrowserTop(model: model, tab: $tab, isActive: isActive) {
                dismiss()
            }
            Rectangle()
                .fill(Color.black.opacity(0.6))
                .frame(height: 1)
            BrowserList(model: model, tab: tab, isActive: isActive, moves: !reduceMotion)
                .id(tab)
        }
        .background(Panel.background.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Panel.background)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            isActive = false
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            isActive = true
        }
    }
}

/// The part that does not scroll: the live badge, the title with the RANDOM and DONE keys, and the three tabs.
private struct BrowserTop: View {
    let model: LabModel
    @Binding var tab: BrowserTab
    let isActive: Bool
    let done: () -> Void
    @Environment(\.ledTint) private var tint
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        VStack(spacing: 8) {
            LEDPreview(model: model, isActive: isActive)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: verticalSizeClass == .compact ? 280 : 460)
            titleRow
                .frame(height: 40)
            tabRow
                .frame(height: 38)
        }
        .padding(.horizontal, 10)
        .padding(.top, 18)
        .padding(.bottom, 8)
    }

    private var loadedName: String {
        let name: String = model.design.name
        if !name.isEmpty { return name }
        switch model.design.kind {
        case .pattern: return "My pattern"
        case .solid: return "My shape"
        case .text: return "My text"
        }
    }

    private var titleRow: some View {
        HStack(spacing: Panel.keySpacing) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ALL PRESETS")
                    .font(Panel.text(12))
                    .foregroundStyle(Panel.label)
                    .lineLimit(1)
                    .accessibilityLabel(Text("All Presets"))
                    .accessibilityAddTraits(.isHeader)
                Text(model.isThinking ? "LOOKING" : loadedName)
                    .font(Panel.mono(11, weight: .medium))
                    .foregroundStyle(Panel.lit(tint))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityLabel(Text("Loaded"))
                    .accessibilityValue(Text(loadedName))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            headerKey("RANDOM", name: "Random Design", width: 72) {
                model.surprise()
            }
            .disabled(model.isThinking)
            headerKey("DONE", name: "Done", width: 64, action: done)
        }
    }

    private func headerKey(_ title: String, name: String, width: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Panel.text(11))
                .foregroundStyle(Panel.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 4)
        }
        .buttonStyle(PanelKeyStyle())
        .frame(width: width)
        .accessibilityLabel(Text(name))
        .accessibilityShowsLargeContentViewer {
            Text(name)
        }
    }

    private var tabRow: some View {
        HStack(spacing: Panel.keySpacing) {
            ForEach(BrowserTab.allCases) { item in
                tabKey(item)
            }
        }
    }

    private func tabKey(_ item: BrowserTab) -> some View {
        let isOn: Bool = item == tab
        return Button {
            tab = item
        } label: {
            Text(item.title)
                .font(Panel.text(11))
                .foregroundStyle(isOn ? Panel.lit(tint) : Panel.label)
                .lineLimit(1)
        }
        .buttonStyle(PanelKeyStyle(isLit: isOn))
        .accessibilityLabel(Text(item.name))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Text(item.name)
        }
    }
}
