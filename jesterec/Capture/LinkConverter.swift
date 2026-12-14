import Foundation
import AppKit

enum LinkFormat: String, Codable, CaseIterable, Identifiable {
    case wav, mp3, mp4, mov
    var id: String { rawValue }
    var isAudio: Bool { self == .wav || self == .mp3 }
    var kindLabel: String { isAudio ? "audio" : "video" }
}

enum CookieBrowser: String, Codable, CaseIterable, Identifiable {
    case off, safari, chrome, firefox, brave, arc, edge
    var id: String { rawValue }
    var title: String { self == .off ? "don’t sign in" : rawValue.capitalized }
    /// yt-dlp's name for the browser (Arc stores Chrome-style cookies)
    var ytdlpName: String? {
        switch self {
        case .off: return nil
        case .arc: return "chrome"
        default: return rawValue
        }
    }
}

/// Converts YouTube / Instagram share links with yt-dlp + ffmpeg (run directly, never through a shell).
/// Everything happens on this Mac: no server, no website.
@MainActor
final class LinkConverter: ObservableObject {
    enum State: Equatable {
        case idle
        case working(progress: Double?, stage: String)
        case done(URL)
        case failed(String)
    }

    struct Tools: Equatable {
        var ytdlp: URL?
        var ffmpeg: URL?
        var brew: URL?
        var ytdlpVersion: String?
        var ready: Bool { ytdlp != nil && ffmpeg != nil }
        var ytdlpFromBrew: Bool { ytdlp?.path.contains("/homebrew/") == true || ytdlp?.path.hasPrefix("/usr/local/") == true }
    }

    @Published var state: State = .idle
    @Published var tools = Tools()
    @Published var setupBusy = false
    @Published var setupLog = ""

    private var process: Process?
    private var cancelled = false
    private var lastFile: URL?

    static let searchDirs = ["/opt/homebrew/bin", "/usr/local/bin", "/opt/local/bin",
                             NSHomeDirectory() + "/.local/bin",
                             NSHomeDirectory() + "/Library/Application Support/jesterec/bin"]

    // MARK: tools

    func detectTools() async {
        func find(_ name: String) -> URL? {
            for d in Self.searchDirs {
                let p = (d as NSString).appendingPathComponent(name)
                if FileManager.default.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
            }
            return nil
        }
        var t = Tools(ytdlp: find("yt-dlp"), ffmpeg: find("ffmpeg"), brew: find("brew"))
        if let y = t.ytdlp {
            let r = await ProcessRunner.run(y, ["--version"], env: Self.env, onLine: { _ in })
            t.ytdlpVersion = r.status == 0 ? r.lastLines.last?.trimmingCharacters(in: .whitespaces) : nil
        }
        tools = t
    }

    static var env: [String: String] {
        var e = ProcessInfo.processInfo.environment
        let extra = searchDirs.joined(separator: ":")
        e["PATH"] = extra + ":" + (e["PATH"] ?? "/usr/bin:/bin")
        e["HOMEBREW_NO_ENV_HINTS"] = "1"
        return e
    }

    /// One click: `brew install yt-dlp ffmpeg` (only offered when Homebrew is installed).
    func installWithBrew() async {
        guard let brew = tools.brew else { return }
        setupBusy = true
        setupLog = "installing yt-dlp and ffmpeg… (this can take a few minutes)"
        let r = await ProcessRunner.run(brew, ["install", "yt-dlp", "ffmpeg"], env: Self.env) { [weak self] line in
            Task { @MainActor in self?.setupLog = line }
        }
        setupBusy = false
        await detectTools()
        setupLog = tools.ready ? "installed ✓" : "Homebrew couldn’t install them: \(r.lastLines.last ?? "unknown error")"
    }

    /// YouTube changes often; updating yt-dlp fixes most "it stopped working" problems.
    func updateYtDlp() async {
        guard let y = tools.ytdlp else { return }
        setupBusy = true
        setupLog = "updating yt-dlp…"
        let r: ProcessRunner.Result
        if tools.ytdlpFromBrew, let brew = tools.brew {
            r = await ProcessRunner.run(brew, ["upgrade", "yt-dlp"], env: Self.env) { [weak self] line in Task { @MainActor in self?.setupLog = line } }
        } else {
            r = await ProcessRunner.run(y, ["-U"], env: Self.env) { [weak self] line in Task { @MainActor in self?.setupLog = line } }
        }
        setupBusy = false
        await detectTools()
        setupLog = r.status == 0 ? "yt-dlp is up to date (\(tools.ytdlpVersion ?? "?"))" : "Update failed: \(r.lastLines.last ?? "unknown error")"
    }

    static let homebrewInstallCommand = "/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""
    static let toolsInstallCommand = "brew install yt-dlp ffmpeg"

    // MARK: links

    enum Site { case youtube, instagram }

    /// Accepts youtube.com, youtu.be, music.youtube.com, m.youtube.com, instagram.com links.
    static func site(of text: String) -> Site? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased() else { return nil }
        if host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com") { return .youtube }
        if host == "instagram.com" || host.hasSuffix(".instagram.com") { return .instagram }
        return nil
    }

    // MARK: convert

    func cancel() {
        cancelled = true
        process?.terminate()
    }

    /// "42", "0:42", "1:02:30", "0:42.5" → seconds
    static func parseTime(_ text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var total = 0.0
        for (i, p) in parts.enumerated() {
            guard let v = Double(p), v >= 0 else { return nil }
            if i > 0 && v >= 60 { return nil }        // 0:75 isn't a time
            total = total * 60 + v
        }
        return total
    }

    static func stamp(_ s: Double) -> String {
        let t = Int(s.rounded(.down))
        return t >= 3600 ? String(format: "%dh%02dm%02ds", t / 3600, (t / 60) % 60, t % 60) : String(format: "%dm%02ds", t / 60, t % 60)
    }

    /// Returns the saved file, or nil if it failed or was cancelled (state says why).
    /// `range` (seconds) downloads only that part of the video.
    func convert(link: String, format: LinkFormat, settings s: Settings, range: ClosedRange<Double>? = nil) async -> URL? {
        guard let ytdlp = tools.ytdlp, let ffmpeg = tools.ffmpeg else {
            state = .failed("Link mode needs yt-dlp and ffmpeg. Set them up below.")
            return nil
        }
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.site(of: link) != nil else {
            state = .failed("That doesn’t look like a YouTube or Instagram link.")
            return nil
        }
        let folder = (s.folder(for: format) as NSString).expandingTildeInPath
        do { try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true) } catch {
            state = .failed("Couldn’t create the folder \(FileStore.displayPath(folder)).")
            return nil
        }

        var args = ["--no-playlist", "--newline", "--progress", "--no-colors", "--no-overwrites", "--no-mtime",
                    "--ffmpeg-location", ffmpeg.deletingLastPathComponent().path,
                    "--progress-template", "download:JPROG %(progress._percent_str)s",
                    "--print", "after_move:JFILE %(filepath)s", "--no-simulate",
                    "-o", folder + "/%(title).80B [%(id)s]" + (range.map { " \(Self.stamp($0.lowerBound))-\(Self.stamp($0.upperBound))" } ?? "") + ".%(ext)s"]
        let h = s.videoMaxHeight
        let videoFormat = h > 0
            ? "bv*[vcodec^=avc1][height<=\(h)]+ba[acodec^=mp4a]/b[ext=mp4][height<=\(h)]/bv*[height<=\(h)]+ba/b[height<=\(h)]/b"
            : "bv*[vcodec^=avc1]+ba[acodec^=mp4a]/b[ext=mp4]/bv*+ba/b"
        switch format {
        case .wav: args += ["-x", "--audio-format", "wav", "--postprocessor-args", "ExtractAudio:-ar \(s.sampleRate)"]
        case .mp3: args += ["-x", "--audio-format", "mp3", "--audio-quality", "\(s.mp3Bitrate)K"]
        case .mp4: args += ["-f", videoFormat, "--merge-output-format", "mp4"]
        case .mov: args += ["-f", videoFormat, "--merge-output-format", "mp4", "--remux-video", "mov"]
        }
        if let r = range {
            args += ["--download-sections", String(format: "*%.3f-%.3f", r.lowerBound, r.upperBound)]
            if !format.isAudio { args += ["--force-keyframes-at-cuts"] }   // exact cut points for video
        }
        if let b = s.cookieBrowser.ytdlpName { args += ["--cookies-from-browser", b] }
        args += ["--", link] // everything after "--" is only ever treated as a link

        cancelled = false
        state = .working(progress: nil, stage: "looking up the link…")
        lastFile = nil
        let result = await ProcessRunner.run(ytdlp, args, env: Self.env, started: { [weak self] p in
            Task { @MainActor in self?.process = p }
        }, onLine: { [weak self] line in
            Task { @MainActor in
                guard let self else { return }
                if line.hasPrefix("JPROG") {
                    let pct = Double(line.dropFirst(5).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "")) ?? 0
                    self.state = pct >= 99.9 ? .working(progress: nil, stage: format.isAudio ? "converting to \(format.rawValue)…" : "finishing the video…")
                                             : .working(progress: pct / 100, stage: "downloading…")
                } else if line.hasPrefix("JFILE ") {
                    self.lastFile = URL(fileURLWithPath: String(line.dropFirst(6)).trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
        })
        process = nil
        // let the last line handlers land
        try? await Task.sleep(nanoseconds: 80_000_000)

        if cancelled {
            state = .idle
            return nil
        }
        // (if the file already exists, yt-dlp reports that file and nothing is overwritten)
        if result.status == 0, let url = lastFile ?? result.lastLines.last(where: { $0.hasPrefix("JFILE ") }).map({ URL(fileURLWithPath: String($0.dropFirst(6))) }),
           FileManager.default.fileExists(atPath: url.path) {
            state = .done(url)
            return url
        }
        state = .failed(Self.explain(result.errorLines.last ?? result.lastLines.last ?? "unknown error", cookie: s.cookieBrowser))
        return nil
    }

    /// yt-dlp's errors → what to actually do.
    static func explain(_ raw: String, cookie: CookieBrowser) -> String {
        let e = raw.replacingOccurrences(of: "ERROR: ", with: "")
        let l = e.lowercased()
        if l.contains("sign in to confirm") || l.contains("not a bot") {
            return "YouTube wants a signed-in browser for this one. In settings › link, pick the browser you’re signed into YouTube with, then try again."
        }
        if l.contains("login required") || l.contains("rate-limit") || l.contains("requested content is not available") || (l.contains("instagram") && l.contains("login")) {
            return cookie == .off
                ? "Instagram needs you to be signed in for this link. In settings › link, pick the browser you use Instagram in, then try again."
                : "Instagram refused the request. Make sure you’re signed in to Instagram in \(cookie.title), then try again in a minute."
        }
        if l.contains("private") { return "That post or video is private." }
        if l.contains("video unavailable") || l.contains("not available") { return "That video isn’t available (removed, region-locked or age-restricted)." }
        if l.contains("unsupported url") { return "That link isn’t a video or post yt-dlp understands." }
        if l.contains("unable to download") || l.contains("http error") || l.contains("unable to extract") {
            return "The download failed. YouTube and Instagram change often, so updating yt-dlp (settings › link) usually fixes this. Details: \(e.prefix(160))"
        }
        if l.contains("no space") { return "Your disk is full." }
        if l.contains("cookies") && l.contains("keychain") { return "macOS blocked reading your browser’s sign-in. Allow the keychain prompt, or pick another browser in settings." }
        return String(e.prefix(220))
    }
}

/// Runs a command-line tool directly (no shell) and streams its output lines.
enum ProcessRunner {
    struct Result { var status: Int32; var lastLines: [String]; var errorLines: [String] }

    static func run(_ exe: URL, _ args: [String], env: [String: String],
                    started: ((Process) -> Void)? = nil,
                    onLine: @escaping (String) -> Void) async -> Result {
        await withCheckedContinuation { (cont: CheckedContinuation<Result, Never>) in
            let p = Process()
            p.executableURL = exe
            p.arguments = args
            p.environment = env
            let out = Pipe()
            p.standardOutput = out
            p.standardError = out
            let collector = LineCollector(onLine: onLine)
            out.fileHandleForReading.readabilityHandler = { h in
                let data = h.availableData
                if data.isEmpty { h.readabilityHandler = nil } else { collector.feed(data) }
            }
            p.terminationHandler = { proc in
                out.fileHandleForReading.readabilityHandler = nil
                if let rest = try? out.fileHandleForReading.readToEnd() { collector.feed(rest) }
                collector.flush()
                cont.resume(returning: Result(status: proc.terminationStatus, lastLines: collector.tail, errorLines: collector.errors))
            }
            do {
                try p.run()
                started?(p)
            } catch {
                cont.resume(returning: Result(status: -1, lastLines: ["Couldn’t start \(exe.lastPathComponent): \(error.localizedDescription)"], errorLines: []))
            }
        }
    }
}

/// Splits a byte stream into lines (handles \r progress updates too). Thread-safe.
final class LineCollector {
    private var buffer = Data()
    private let lock = NSLock()
    private let onLine: (String) -> Void
    private(set) var tail: [String] = []
    private(set) var errors: [String] = []

    init(onLine: @escaping (String) -> Void) { self.onLine = onLine }

    func feed(_ data: Data) {
        lock.lock()
        buffer.append(data)
        var lines: [String] = []
        while let i = buffer.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
            let lineData = buffer[buffer.startIndex..<i]
            buffer.removeSubrange(buffer.startIndex...i)
            if let s = String(data: lineData, encoding: .utf8), !s.isEmpty { lines.append(s) }
        }
        for l in lines { record(l) }
        lock.unlock()
        lines.forEach(onLine)
    }

    func flush() {
        lock.lock()
        let rest = String(data: buffer, encoding: .utf8) ?? ""
        buffer.removeAll()
        if !rest.isEmpty { record(rest) }
        lock.unlock()
        if !rest.isEmpty { onLine(rest) }
    }

    private func record(_ l: String) {
        tail.append(l)
        if tail.count > 40 { tail.removeFirst(tail.count - 40) }
        if l.hasPrefix("ERROR") { errors.append(l) }
    }
}
