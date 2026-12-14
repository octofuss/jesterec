import Foundation

/// Recently saved files (samples, takes, screen recordings). Only a list of paths is kept;
/// the files themselves live wherever you saved them.
struct LibraryItem: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case sample, audio, screen, link }

    var isAudioFile: Bool { ["wav", "mp3", "m4a", "aiff", "aif", "flac"].contains(url.pathExtension.lowercased()) }
    var id = UUID()
    var kind: Kind
    var path: String
    var duration: Double
    var created: Date
    var format: String
    /// optional so libraries saved before favourites existed still load
    var favorite: Bool? = nil

    var isFavorite: Bool { favorite ?? false }

    var url: URL { URL(fileURLWithPath: path) }
    var name: String { url.lastPathComponent }
    var exists: Bool { FileManager.default.fileExists(atPath: path) }
}

enum Library {
    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("jesterec", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("library.json")
    }

    static func load() -> [LibraryItem] {
        guard let data = try? Data(contentsOf: fileURL),
              let items = try? JSONDecoder().decode([LibraryItem].self, from: data) else { return [] }
        return items.filter { $0.exists }
    }

    static func save(_ items: [LibraryItem]) {
        let keep = Array(items.prefix(60))
        if let data = try? JSONEncoder().encode(keep) { try? data.write(to: fileURL, options: .atomic) }
    }
}
