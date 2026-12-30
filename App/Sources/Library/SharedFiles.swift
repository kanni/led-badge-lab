import SwiftUI
import UniformTypeIdentifiers

/// A Badge Magic file for the share sheet.
struct BadgeMagicFile: Transferable {
    let name: String
    let json: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            Data(file.json.utf8)
        }
        .suggestedFileName { $0.name }
    }
}

/// A design with all its layers as a file, to keep elsewhere or to pass on.
struct SharedDesignFile: Transferable {
    let name: String
    let art: Composition

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            DesignFile.data(for: file.art)
        }
        .suggestedFileName { $0.name }
    }
}
