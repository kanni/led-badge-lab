import SwiftUI
import UIKit

/// What is set once and then left alone: the LED color, the app icon and how to send.
struct SettingsSheet: View {
    let model: LabModel
    @Environment(\.dismiss) private var dismiss
    // Opens in full. Pulled down to half, it shows the preview in the chosen color.
    @State private var detent = PresentationDetent.large

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("LED Color", selection: Binding(get: { model.ledTint }, set: { model.setLEDTint($0) })) {
                        ForEach(LEDTint.allCases) { tint in
                            HStack(spacing: 12) {
                                LEDSwatch(tint: tint)
                                Text(tint.name)
                            }
                            .tag(tint)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("LED Color")
                } footer: {
                    Text("This only changes how the app draws the badge. The LEDs on the badge keep their own color.")
                }

                AppIconSection()

                Section {
                    Picker("Sending", selection: Binding(get: { model.careful }, set: { model.setCareful($0) })) {
                        Text("Fast").tag(false)
                        Text("Careful").tag(true)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Sending")
                } footer: {
                    Text("Careful is slower. Use it if the badge shows garbled frames.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
    }
}

/// A dot in the color of a lit LED. The edge keeps white visible on a white row.
private struct LEDSwatch: View {
    let tint: LEDTint
    @ScaledMetric(relativeTo: .body) private var side = 22.0

    var body: some View {
        Circle()
            .fill(tint.on)
            .overlay { Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1) }
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

/// The app icons. The system knows which one is in use, so it is asked again after every change.
/// Only a tap on an icon switches it, because the system shows a message each time.
private struct AppIconSection: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var design = AppIconChoice.main.design
    @State private var current: AppIconChoice?
    @State private var canSwitch = true
    @State private var hasLoaded = false
    @State private var isSwitching = false
    @State private var hasFailed = false

    var body: some View {
        Section {
            designPicker
                .onAppear {
                    // Only once: scrolling back to this row must not undo the choice of a design.
                    guard !hasLoaded else { return }
                    hasLoaded = true
                    canSwitch = UIApplication.shared.supportsAlternateIcons
                    refresh()
                    if let current = current { design = current.design }
                }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 3),
                      spacing: 12) {
                ForEach(AppIconChoice.choices(in: design)) { choice in
                    AppIconTile(choice: choice, isSelected: choice == current) { use(choice) }
                }
            }
            .padding(.vertical, 6)
            .disabled(!canSwitch)
            .alert("The App Icon Was Not Changed", isPresented: $hasFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The system did not accept the new icon. Try again in a moment.")
            }
        } header: {
            Text("App Icon")
        } footer: {
            Text(canSwitch ? "Choose a design, then tap a color to use that icon." : "The app icon cannot be changed on this device.")
        }
    }

    /// Segments do not grow with the text size, so very large text gets a menu.
    @ViewBuilder
    private var designPicker: some View {
        let picker = Picker("Icon Design", selection: $design) {
            ForEach(AppIconDesign.allCases) { Text($0.name).tag($0) }
        }
        if typeSize.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private func refresh() {
        current = AppIconChoice(alternateName: UIApplication.shared.alternateIconName)
    }

    private func use(_ choice: AppIconChoice) {
        guard UIApplication.shared.supportsAlternateIcons, choice != current, !isSwitching else { return }
        isSwitching = true
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(choice.alternateName)
            } catch {
                hasFailed = true
            }
            isSwitching = false
            refresh()
        }
    }
}

/// One app icon with the name of its color. A ring and a checkmark show the one in use.
private struct AppIconTile: View {
    let choice: AppIconChoice
    let isSelected: Bool
    let action: () -> Void

    /// The size and the corners of an icon on the Home Screen.
    private static let side: CGFloat = 60
    private static let corner: CGFloat = 13.5

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(choice.previewName)
                    .resizable()
                    .frame(width: Self.side, height: Self.side)
                    .clipShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: Self.corner + 4.5, style: .continuous)
                                .strokeBorder(.tint, lineWidth: 2.5)
                                .padding(-4.5)
                        }
                    }
                HStack(spacing: 3) {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .foregroundStyle(.tint)
                    }
                    Text(choice.color.name)
                        .foregroundStyle(.primary)
                }
                .font(.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .lineLimit(1)
                .minimumScaleFactor(0.5) // Large text on a narrow iPhone.
            }
            .padding(4)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(choice.design.name) \(choice.color.name) App Icon")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
