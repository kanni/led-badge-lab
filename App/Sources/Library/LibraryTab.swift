import SwiftUI
import UniformTypeIdentifiers

/// The Library tab: the user's own designs, and everything the app brings for patterns, 3D shapes and text.
/// The live badge stays at the top, so that a tap on a tile shows at once.
struct LibraryTab: View {
    let model: LabModel
    @State private var isEditing = false
    /// The kept design whose sheet is open.
    @State private var edited: KeptDesign?
    @State private var deleting: KeptDesign?
    @State private var isImporting = false
    @State private var importProblem = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: LabModel) {
        self.model = model
    }

    /// Nothing plays while another tab shows or the app is not in front.
    private var isActive: Bool {
        scenePhase == .active && model.tab == .library
    }

    private var tab: BrowserTab { model.libraryTab }

    private var edits: Bool {
        isEditing && tab == .mine && !model.kept.isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                top
                PanelLine()
                list
            }
            .panelScreen("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    randomButton
                }
            }
        }
        .sheet(item: $edited) { entry in
            KeptDesignSheet(model: model, id: entry.id)
        }
        .confirmationDialog(deleting.map { "Delete “\($0.name)”?" } ?? "",
                            isPresented: isAskingToDelete,
                            titleVisibility: .visible) {
            Button("Delete Design", role: .destructive) {
                if let entry = deleting { model.removeKept([entry.id]) }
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
            importFile(result)
        }
        .onChange(of: model.kept.isEmpty) { _, isEmpty in
            if isEmpty { isEditing = false }
        }
    }

    private var isAskingToDelete: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    private var randomButton: some View {
        Button {
            model.surprise()
        } label: {
            Label("Random Design", systemImage: "dice")
        }
        .disabled(model.isThinking)
    }

    // MARK: The part that stays

    private var top: some View {
        VStack(spacing: 8) {
            PreviewPanel(model: model, isActive: isActive)
            ChoiceKeys(options: tabOptions, selected: tab) { chosen in
                model.libraryTab = chosen
                isEditing = false
            }
            .frame(height: 38)
            if tab == .mine {
                mineKeys
                    .frame(height: 38)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var tabOptions: [ChoiceOption<BrowserTab>] {
        BrowserTab.allCases.map { ChoiceOption(value: $0, title: $0.title, name: $0.name) }
    }

    /// What can be done with the user's own designs as a whole.
    private var mineKeys: some View {
        HStack(spacing: Panel.keySpacing) {
            PanelActionKey(title: "KEEP CURRENT", name: "Keep the Current Design", symbol: "bookmark",
                           hint: "Adds what the badge shows now to My Designs") {
                model.keep()
            }
            PanelActionKey(title: "IMPORT", name: "Import a Design File", symbol: "square.and.arrow.down") {
                isImporting = true
            }
            PanelActionKey(title: edits ? "DONE" : "EDIT", name: edits ? "Done Editing" : "Edit My Designs",
                           isLit: edits, hint: edits ? "" : "Rename, share, reorder or delete designs") {
                isEditing = !edits
            }
            .frame(width: 72)
            .disabled(model.kept.isEmpty)
        }
    }

    // MARK: The part that scrolls

    @ViewBuilder
    private var list: some View {
        if tab == .mine && model.kept.isEmpty {
            emptyNote
        } else {
            BrowserList(model: model, tab: tab, isActive: isActive, moves: !reduceMotion,
                        isEditing: edits,
                        onEdit: { entry in edited = entry },
                        onDelete: { entry in deleting = entry })
                .id(tab)
        }
    }

    private var emptyNote: some View {
        VStack(spacing: 6) {
            Text("NO DESIGNS YET")
                .font(Panel.text(12))
                .foregroundStyle(Panel.label)
                .accessibilityLabel(Text("No designs yet"))
            Text("KEEP CURRENT puts what the badge shows now in this list, with all its layers.")
                .font(Panel.text(12, weight: .regular))
                .foregroundStyle(Panel.dim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 320)
        .padding(.horizontal, 24)
        .padding(.top, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func importFile(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let allowed: Bool = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              model.importDesign(from: data, fileName: url.deletingPathExtension().lastPathComponent) else {
            importProblem = true
            return
        }
        model.say("Imported to My Designs")
    }
}

/// One kept design: rename it, share it, move it to the front of the list, or delete it.
private struct KeptDesignSheet: View {
    let model: LabModel
    let id: UUID
    @State private var name = ""
    @State private var hasLoaded = false
    @State private var isDeleting = false
    @Environment(\.dismiss) private var dismiss

    private var index: Int? {
        model.kept.firstIndex { $0.id == id }
    }

    var body: some View {
        PanelSheet(title: "DESIGN", name: "Design", detents: [.height(300)]) {
            if let index = index {
                content(model.kept[index], at: index)
            }
        }
        .onAppear {
            guard !hasLoaded, let index = index else { return }
            hasLoaded = true
            name = model.kept[index].name
        }
        // A name that was typed but not confirmed with return is kept as well.
        .onDisappear {
            rename()
        }
        .confirmationDialog("Delete “\(name)”?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Delete Design", role: .destructive) {
                model.removeKept([id])
                dismiss()
            }
        } message: {
            Text("This cannot be undone.")
        }
    }

    private func content(_ entry: KeptDesign, at index: Int) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                LEDThumbnail(frame: TileClips.shared.still(for: BrowserCatalog.keptID(id), art: { entry.art }))
                    .frame(width: 120)
                PanelTextField(name: "Name", text: $name) {
                    rename()
                }
                .frame(height: 44)
            }
            HStack(spacing: Panel.keySpacing) {
                PanelShareKey(title: "SHARE", name: "Share Design File",
                              item: SharedDesignFile(name: Export.fileName(entry.name), art: entry.art),
                              preview: entry.name.isEmpty ? "Design" : entry.name)
                PanelActionKey(title: "MOVE TO FRONT", name: "Move to the Front of the List") {
                    model.moveKept(from: IndexSet(integer: index), to: 0)
                }
                .disabled(index == 0)
                PanelActionKey(title: "DELETE", name: "Delete Design", symbol: "trash") {
                    isDeleting = true
                }
            }
            .frame(height: 44)
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 10)
        .padding(.top, 14)
    }

    /// An empty name is not taken: the field shows the name the design keeps.
    private func rename() {
        model.rename(id, to: name)
        if let index = index { name = model.kept[index].name }
    }
}
