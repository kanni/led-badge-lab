import SwiftUI
import UniformTypeIdentifiers

/// The designs the user kept: open, rename, share, delete, and bring in from a file.
struct DesignsSheet: View {
    let model: LabModel
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var renaming: KeptDesign?
    @State private var newName = ""
    @State private var deleting: KeptDesign?
    @State private var isImporting = false
    @State private var importProblem = false

    private var shown: [KeptDesign] {
        search.isEmpty ? model.kept : model.kept.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    /// Moving only makes sense while the whole list shows.
    private var move: ((IndexSet, Int) -> Void)? {
        guard search.isEmpty else { return nil }
        return { source, destination in model.moveKept(from: source, to: destination) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(shown) { item in
                    row(item)
                }
                .onDelete { offsets in
                    // A swipe all the way deletes at once, as in Mail. The row's menu asks first.
                    model.removeKept(offsets.map { shown[$0].id })
                }
                .onMove(perform: move)
            }
            .overlay {
                if model.kept.isEmpty {
                    ContentUnavailableView {
                        Label("No Designs Yet", systemImage: "square.stack")
                    } description: {
                        Text("Keep the design you are working on to find it here again.")
                    } actions: {
                        Button("Keep This Design") { model.keep() }
                    }
                } else if shown.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .navigationTitle("My Designs")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .automatic))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button {
                            model.keep()
                        } label: {
                            Label("Keep This Design", systemImage: "bookmark")
                        }
                        Button {
                            isImporting = true
                        } label: {
                            Label("Import Design File…", systemImage: "square.and.arrow.down")
                        }
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    if !model.kept.isEmpty {
                        EditButton()
                    }
                }
            }
            .alert("Rename Design", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) { renaming = nil }
                Button("Rename") {
                    if let item = renaming { model.rename(item.id, to: newName) }
                    renaming = nil
                }
            }
            .confirmationDialog(deleting.map { "Delete “\($0.name)”?" } ?? "",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible) {
                Button("Delete Design", role: .destructive) {
                    if let item = deleting { model.removeKept([item.id]) }
                    deleting = nil
                }
            } message: {
                Text("This cannot be undone.")
            }
            .alert("This File Is Not a Design", isPresented: $importProblem) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Choose a design file that was shared from LED Lab. Badge Magic files hold finished frames and cannot be edited here.")
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let allowed = url.startAccessingSecurityScopedResource()
                defer { if allowed { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url),
                      model.importDesign(from: data, fileName: url.deletingPathExtension().lastPathComponent) else {
                    importProblem = true
                    return
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func kindText(_ d: Design) -> String {
        switch d.kind {
        case .pattern: return "Pattern, \(d.ls.count) layer\(d.ls.count > 1 ? "s" : "")"
        case .solid: return "3D, \(d.o.solid.name)"
        case .text: return "Text, \(d.x.pixelFont.name)"
        }
    }

    private func row(_ item: KeptDesign) -> some View {
        Button {
            model.open(item)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                LEDThumbnail(frame: model.thumbnails.frame(for: item.id.uuidString) { item.design })
                    .frame(width: 112)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name.isEmpty ? "Design" : item.name)
                        .foregroundStyle(Color.primary)
                    Text(kindText(item.design))
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                model.removeKept([item.id])
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                begin(renaming: item)
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            .tint(.gray)
        }
        .contextMenu {
            Button {
                model.open(item)
                dismiss()
            } label: {
                Label("Open", systemImage: "arrow.up.forward.square")
            }
            Button {
                begin(renaming: item)
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            ShareLink(item: SharedDesignFile(name: Export.fileName(item.name), design: item.design),
                      preview: SharePreview(item.name.isEmpty ? "Design" : item.name)) {
                Label("Share Design File…", systemImage: "square.and.arrow.up")
            }
            Divider()
            Button(role: .destructive) {
                deleting = item
            } label: {
                Label("Delete…", systemImage: "trash")
            }
        }
    }

    private func begin(renaming item: KeptDesign) {
        newName = item.name
        renaming = item
    }
}
