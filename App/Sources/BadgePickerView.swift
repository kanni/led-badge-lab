import SwiftUI

/// Shown when it is not clear which badge to use.
struct BadgePickerView: View {
    @ObservedObject var sender: BadgeSender

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(sender.candidates) { candidate in
                        Button {
                            sender.choose(candidate.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(candidate.name)
                                        .foregroundColor(.primary)
                                    if !candidate.hasBadgeName {
                                        Text("May be another kind of device")
                                            .font(.footnote)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                Spacer()
                                Text(candidate.distance)
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text("Sending replaces every message on the badge you choose. Hold your badge close to the phone to tell badges apart.")
                }
            }
            .navigationTitle("Choose your badge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        sender.cancel()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
