import AppKit

/// Selettore di cartelle (solo directory) o di un singolo file.
@MainActor
enum FolderPicker {
    static func choose(multiple: Bool, prompt: String) -> [String] {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.allowsMultipleSelection = multiple
        p.prompt = prompt
        guard p.runModal() == .OK else { return [] }
        return p.urls.map(\.path)
    }

    /// Un solo file (solo file, non cartelle: per le cartelle c'è `choose`).
    static func chooseFile(prompt: String) -> String? {
        let p = NSOpenPanel()
        p.canChooseDirectories = false
        p.canChooseFiles = true
        p.allowsMultipleSelection = false
        p.prompt = prompt
        guard p.runModal() == .OK else { return nil }
        return p.urls.first?.path
    }
}
