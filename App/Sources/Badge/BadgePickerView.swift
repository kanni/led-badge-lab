import SwiftUI

/// Shown when it is not clear which badge to use.
struct BadgePickerView: View {
    @ObservedObject var sender: BadgeSender

    var body: some View {
        PanelSheet(title: "CHOOSE YOUR BADGE", name: "Choose your badge", detents: [.medium, .large]) {
            ScrollView {
                VStack(alignment: .leading, spacing: Panel.keySpacing) {
                    ForEach(sender.candidates) { candidate in
                        key(candidate)
                            .frame(height: 52)
                    }
                    Text("Sending replaces every message on the badge you choose. Hold your badge close to the phone to tell badges apart.")
                        .font(Panel.text(11, weight: .regular))
                        .foregroundStyle(Panel.dim)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                        .padding(.top, 6)
                    PanelActionKey(title: "CANCEL", name: "Cancel") {
                        sender.cancel()
                    }
                    .frame(height: 44)
                    .padding(.top, 10)
                }
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 14)
            }
        }
    }

    private func key(_ candidate: BadgeSender.Candidate) -> some View {
        let doubt: String = candidate.hasBadgeName ? "" : "May be another kind of device"
        return Button {
            sender.choose(candidate.id)
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(candidate.name)
                        .font(Panel.text(13))
                        .foregroundStyle(Panel.label)
                        .lineLimit(1)
                    if !doubt.isEmpty {
                        Text(doubt)
                            .font(Panel.text(10, weight: .regular))
                            .foregroundStyle(Panel.dim)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Text(candidate.distance.uppercased())
                    .font(Panel.mono(10, weight: .medium))
                    .foregroundStyle(Panel.dim)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
        }
        .buttonStyle(PanelKeyStyle())
        .accessibilityLabel(Text(candidate.name))
        .accessibilityValue(Text(doubt.isEmpty ? candidate.distance : candidate.distance + ". " + doubt))
    }
}
