import AppKit
import UniformTypeIdentifiers

/// Sequential, never-overwriting file names in a chosen folder, plus Finder / clipboard helpers.
enum FileStore {
    /// Next free `<prefix>_NNN.<ext>` in `folder`. Scans what's really on disk, so numbering survives
    /// restarts and files added by hand, and never overwrites.
    static func nextURL(folder: String, prefix: String, ext: String, suffix: String = "") throws -> URL {
        let dir = URL(fileURLWithPath: (folder as NSString).expandingTildeInPath, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        let escaped = NSRegularExpression.escapedPattern(for: prefix)
        let re = try NSRegularExpression(pattern: "^\(escaped)_(\\d+)(?:_[^.]*)?\\.[A-Za-z0-9]+$", options: [.caseInsensitive])
        var maxN = 0
        for name in names {
            let range = NSRange(name.startIndex..., in: name)
            if let m = re.firstMatch(in: name, range: range), let r = Range(m.range(at: 1), in: name), let n = Int(name[r]) {
                maxN = max(maxN, n)
            }
        }
        var n = maxN + 1
        while true {
            let tail = suffix.isEmpty ? "" : "_" + suffix
            let url = dir.appendingPathComponent(String(format: "%@_%03d%@.%@", prefix, n, tail, ext))
            if !FileManager.default.fileExists(atPath: url.path) { return url }
            n += 1
        }
    }

    /// Writes without ever replacing an existing file.
    static func writeNew(_ data: Data, to url: URL) throws {
        guard !FileManager.default.fileExists(atPath: url.path) else { throw JError("A file with that name already exists.") }
        do {
            try data.write(to: url, options: [.withoutOverwriting])
        } catch let e as NSError where e.domain == NSCocoaErrorDomain && e.code == NSFileWriteOutOfSpaceError {
            throw JError("Your disk is full, so the file couldn’t be saved. The take is still here; free some space and press save again.")
        } catch let e as NSError where e.domain == NSCocoaErrorDomain && e.code == NSFileWriteNoPermissionError {
            throw JError("jesterec isn’t allowed to write to that folder. Pick another folder in settings.")
        }
    }

    static func revealInFinder(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    // MARK: clips (clipboard-only audio and drag-before-save)

    /// jesterec's own folder for audio that isn't saved to your audio folder. Kept until you clear it,
    /// because a DAW may still be pointing at a clip you dragged in.
    static var clipsDir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("jesterec/Clips", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// A fresh place for a clip called `name` (each clip gets its own subfolder, so names never clash).
    static func clipURL(_ name: String) -> URL {
        let dir = clipsDir.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }

    static func clipsSize() -> Int64 {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: clipsDir, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in e {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    /// Moves every clip to the Trash (recoverable), leaving an empty clips folder.
    static func clearClips() throws {
        let fm = FileManager.default
        for item in (try? fm.contentsOfDirectory(at: clipsDir, includingPropertiesForKeys: nil)) ?? [] {
            try fm.trashItem(at: item, resultingItemURL: nil)
        }
    }

    static func openFolder(_ path: String) {
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    /// Moves to the Trash (recoverable), never a permanent delete.
    static func trash(_ url: URL) throws { try FileManager.default.trashItem(at: url, resultingItemURL: nil) }

    @MainActor
    static func chooseFolder(startingAt path: String) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Use folder"
        panel.directoryURL = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        NSApp.activate(ignoringOtherApps: true)
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    static func displayPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}

/// Puts files on the clipboard exactly like Finder's Copy, so ⌘V pastes the file itself.
enum Clipboard {
    @discardableResult
    static func copy(_ url: URL) -> Bool {
        let pb = NSPasteboard.general
        pb.clearContents()
        return pb.writeObjects([url as NSURL])
    }
}
