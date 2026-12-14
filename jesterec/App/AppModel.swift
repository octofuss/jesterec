import SwiftUI
import AVFoundation
import ScreenCaptureKit
import Carbon.HIToolbox

/// One audio take waiting for review / saving.
struct Take {
    var channels: [[Float]]
    var sampleRate: Double
    var mode: Mode
    var sourceLabel: String
    var start: Int
    var end: Int
    var autoStart: Int
    var autoEnd: Int
    var overview: [Float]
    var silent: Bool
    var trimmed: Bool
    var stereo: Bool
    var savedURL: URL?
    var savedRange: ClosedRange<Int>?
    var backup: [URL] = []
    /// detected tempo / key of the current selection (when the setting is on)
    var musical: Musical.Result?
    /// the selection that's currently on the clipboard as a clip (clipboard-only mode)
    var clipboardRange: ClosedRange<Int>?

    var frames: Int { channels.first?.count ?? 0 }
    var selectionSeconds: Double { Double(end - start) / sampleRate }
    var dirty: Bool { savedRange.map { $0 != start...end } ?? false }
}

enum Phase: Equatable { case idle, preparing, countdown, recording, processing, review, saving, saved, error }

@MainActor
final class AppModel: ObservableObject {
    @Published var settings: Settings { didSet { if settings != oldValue { settings.save() } } }
    @Published var phase: Phase = .idle
    @Published var message: String?          // something went wrong
    @Published var notice: String?           // worth knowing
    @Published var permissionHint: PermissionHint?
    @Published var elapsed: Double = 0
    @Published var live: [Float] = []        // min/max pairs, newest last
    @Published var levels: (system: Float, mic: Float) = (0, 0)
    @Published var take: Take?
    @Published var playhead: Int?
    @Published var library: [LibraryItem] = Library.load()
    @Published var lastSaved: LibraryItem?
    @Published var lastCopied = false
    @Published var catalog = CaptureCatalog()
    @Published var devices: [InputDevice] = []
    @Published var selectedWindowID: CGWindowID?
    @Published var showSettings = false
    @Published var linkText = ""
    @Published var recentQuery = ""
    @Published var recentFavoritesOnly = false
    @Published var linkPartOnly = false
    @Published var linkFrom = ""
    @Published var linkTo = ""
    let link = LinkConverter()

    enum PermissionHint { case screen, mic }

    private var capture: AudioCapture?
    private var recorder: TakeRecorder?
    private var screen: ScreenRecorder?
    private var tick: Timer?
    private var startedAt = Date()
    private var player: AVAudioPlayer?
    private var playTimer: Timer?
    private var hotKeys: [HotKey] = []
    /// last rendered clip, reused while the selection and format don't change
    private var clipCache: (range: ClosedRange<Int>, key: String, url: URL)?
    static let liveColumns = 150

    init() {
        settings = Settings.load()
        devices = InputDevice.all()
        // ⌥⇧R: audio, ⌥⇧Space: screen video. Each uses that mode's current settings; either one stops a recording.
        hotKeys = [
            HotKey(id: 1, keyCode: kVK_ANSI_R, modifiers: optionKey | shiftKey) { [weak self] in self?.shortcut(.audio) },
            HotKey(id: 2, keyCode: kVK_Space, modifiers: optionKey | shiftKey) { [weak self] in self?.shortcut(.screen) }
        ]
        recoverInterruptedTake()
        NotificationCenter.default.addObserver(forName: AVCaptureDevice.wasConnectedNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.devices = InputDevice.all() }
        }
        NotificationCenter.default.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.devices = InputDevice.all() }
        }
    }

    var isRecording: Bool { phase == .recording }
    var isBusy: Bool { [.preparing, .countdown, .processing, .saving].contains(phase) }

    // MARK: catalog

    func refreshCatalog() async {
        do {
            catalog = try await CaptureCatalog.load()
            if permissionHint == .screen { permissionHint = nil; message = nil }
        } catch {
            permissionHint = .screen
            message = error.localizedDescription
        }
        devices = InputDevice.all()
    }

    // MARK: record / stop

    /// Global shortcut: stop whatever is recording, or switch to `mode` and start recording.
    func shortcut(_ mode: Mode) {
        switch phase {
        case .recording:
            Task { await stop() }
        case .idle, .review, .saved, .error:
            if case .working = link.state { return }   // don't interrupt a link download
            settings.mode = mode
            Task { await start() }
        default:
            break
        }
    }

    func toggleRecord() {
        if settings.mode == .link && phase != .recording { return }
        switch phase {
        case .recording: Task { await stop() }
        case .idle, .review, .saved, .error: Task { await start() }
        default: break
        }
    }

    func start() async {
        stopPreview()
        message = nil; notice = nil; lastCopied = false
        if let t = take, t.savedURL == nil, !t.backup.isEmpty {
            // an unsaved take is about to be replaced: keep its backup so it can still be recovered
            notice = "The previous unsaved take was kept and will come back next time jesterec opens."
        }
        take = nil
        switch settings.mode {
        case .audio: await startAudio()
        case .screen: await startScreen()
        case .link: phase = .idle
        }
    }

    func stop(reason: String? = nil) async {
        guard phase == .recording else { return }
        if screen != nil { await stopScreen(reason: reason) } else { await stopAudio(reason: reason) }
    }

    // MARK: audio mode

    /// What the Mac plays: everything, or one app.
    private func makeSystemCapture() async throws -> (AudioCapture, String) {
        let src = settings.audioSource
        await refreshCatalog()
        guard let display = catalog.display(id: settings.displayID) else { throw JError(message ?? Permissions.screenMessage) }
        if src.kind == .app {
            guard let app = catalog.apps.first(where: { $0.bundleIdentifier == src.appBundleID }) else {
                throw JError("\(src.appName ?? "That app") isn’t open. Open it, or pick another source.")
            }
            return (SystemAudioCapture(target: .app(app), display: display, ownApp: catalog.ownApp) as AudioCapture, app.applicationName)
        }
        return (SystemAudioCapture(target: .everything, display: display, ownApp: catalog.ownApp) as AudioCapture, "system audio")
    }

    /// The chosen microphone (or audio interface / loopback device), or the Mac's default one.
    private func makeMicCapture() throws -> (AudioCapture, String) {
        let list = InputDevice.all()
        let chosen = settings.micDeviceID.flatMap { id in list.first { $0.id == id } }
        let fallbackID = AVCaptureDevice.default(for: .audio)?.uniqueID
        guard let dev = chosen ?? list.first(where: { $0.id == fallbackID }) ?? list.first else {
            throw JError("No microphone or input device is connected.")
        }
        return (DeviceAudioCapture(deviceID: dev.id, sampleRate: 48000) as AudioCapture, dev.name)
    }

    private func makeAudioCapture() async throws -> (AudioCapture, String) {
        switch (settings.audioUseSystem, settings.audioUseMic) {
        case (true, true):
            let (sys, sysName) = try await makeSystemCapture()
            let (mic, micName) = try makeMicCapture()
            return (MixedAudioCapture(sys, mic) as AudioCapture, "\(sysName) + \(micName)")
        case (true, false):
            return try await makeSystemCapture()
        case (false, true):
            return try makeMicCapture()
        case (false, false):
            throw JError("Turn on system audio, the mic, or both, then press record.")
        }
    }

    private func startAudio() async {
        phase = .preparing
        do {
            let (cap, label) = try await makeAudioCapture()
            let rec = try TakeRecorder(sampleRate: cap.sampleRate, mode: settings.mode, sourceLabel: label)
            Self.wire(cap, to: rec, model: self)
            capture = cap
            recorder = rec
            try await cap.start()
            live = []
            elapsed = 0
            startedAt = Date()
            phase = .recording
            startTicking()
        } catch {
            capture = nil
            recorder?.discardBackup()
            recorder = nil
            fail(error)
        }
    }

    private func stopAudio(reason: String?) async {
        phase = .processing
        stopTicking()
        await capture?.stop()
        capture = nil
        guard let rec = recorder else { phase = .idle; return }
        recorder = nil
        let channels = rec.finish()
        let backup = [rec.rawURL, rec.metaURL]
        if let w = rec.writeError { notice = w }
        await prepareTake(channels: channels, sampleRate: rec.meta.sampleRate, mode: rec.meta.mode,
                          label: rec.meta.sourceLabel, backup: backup, note: reason)
    }

    /// Analyse off the main thread, then show the take for review (and auto-save if on).
    /// `autoFinish: false` skips auto save/copy (used when you open a file just to trim it).
    private func prepareTake(channels: [[Float]], sampleRate: Double, mode: Mode, label: String, backup: [URL], note: String?, autoFinish: Bool = true) async {
        guard let frames = channels.first?.count, frames > 0 else {
            backup.forEach { try? FileManager.default.removeItem(at: $0) }
            phase = .error
            message = "Nothing was recorded. Check that sound was playing and the source is right."
            return
        }
        let trimOn = settings.autoTrim
        let opts = settings.trimOptions
        let result = await Task.detached(priority: .userInitiated) { () -> (TrimResult, [Float], Bool) in
            let r = Silence.detect(channels, sampleRate: sampleRate, options: opts)
            return (r, AudioMath.overview(channels, buckets: 600), !AudioMath.isDualMono(channels))
        }.value
        let (r, ov, stereo) = result
        let s = trimOn ? r.start : 0
        let e = trimOn ? r.end : frames
        take = Take(channels: channels, sampleRate: sampleRate, mode: mode, sourceLabel: label,
                    start: s, end: e, autoStart: s, autoEnd: e, overview: ov, silent: r.silent,
                    trimmed: trimOn && r.trimmed, stereo: stereo, backup: backup)
        if settings.tagBpmKey {
            let sr = sampleRate, s0 = s, e0 = e
            let found = await Task.detached(priority: .utility) {
                Musical.analyze(AudioMath.slice(channels, start: s0, end: e0, sampleRate: sr), sampleRate: sr)
            }.value
            take?.musical = found
        }
        phase = .review
        if r.silent {
            notice = "This take is silent. Was the sound playing and the right source picked?"
            return
        }
        if let note { notice = note }
        guard settings.autoSave && autoFinish else { return }
        if settings.audioDestination == .clipboard { copyClip() } else { await save() }
    }

    // MARK: clips (clipboard only, and dragging before saving)

    /// A WAV of exactly what's selected right now: the saved file if it matches, otherwise a clip in
    /// jesterec's clip folder (never your audio folder). Fast enough to run when a drag starts.
    func currentAudioFile() throws -> URL {
        guard let t = take else { throw JError("There's nothing recorded yet.") }
        if let u = t.savedURL, t.savedRange == t.start...t.end, FileManager.default.fileExists(atPath: u.path) { return u }
        let s = settings
        let key = "\(s.bitDepth)|\(s.sampleRate)|\(s.stereo)|\(s.samplePrefix)|\(s.tagBpmKey)"
        if let c = clipCache, c.range == t.start...t.end, c.key == key, FileManager.default.fileExists(atPath: c.url.path) { return c.url }
        var out = AudioMath.slice(t.channels, start: t.start, end: t.end, sampleRate: t.sampleRate)
        if !s.stereo { out = AudioMath.mono(out) }
        out = try AudioMath.resample(out, from: t.sampleRate, to: Double(s.sampleRate))
        let data = try WAV.encode(out, sampleRate: s.sampleRate, bitDepth: s.bitDepth)
        let suffix = s.tagBpmKey ? (t.musical?.nameSuffix ?? "") : ""
        let name = (try? FileStore.nextURL(folder: s.audioFolder, prefix: s.samplePrefix, ext: "wav", suffix: suffix).lastPathComponent) ?? "\(s.samplePrefix).wav"
        let url = FileStore.clipURL(name)
        try data.write(to: url, options: .atomic)
        clipCache = (t.start...t.end, key, url)
        return url
    }

    /// What a drag out of the result card carries: the real file, so DAWs and Finder take it like any WAV.
    func dragProvider() -> NSItemProvider {
        do {
            let url = try currentAudioFile()
            return NSItemProvider(contentsOf: url) ?? NSItemProvider()
        } catch {
            message = "Couldn’t prepare the file for dragging: \(error.localizedDescription)"
            return NSItemProvider()
        }
    }

    /// Clipboard-only mode: put the current selection on the clipboard without saving it to your folder.
    func copyClip() {
        guard take != nil else { return }
        stopPreview()
        do {
            let url = try currentAudioFile()
            guard Clipboard.copy(url) else { message = "Couldn’t put the clip on the clipboard."; return }
            take?.clipboardRange = take.map { $0.start...$0.end }
            lastCopied = true
            if !library.contains(where: { $0.path == url.path }), let t = take {
                addToLibrary(LibraryItem(kind: .sample, path: url.path, duration: t.selectionSeconds, created: Date(),
                                         format: "\(settings.bitDepth)-bit WAV · clipboard"))
            }
        } catch {
            message = "Couldn’t make the clip: \(error.localizedDescription)"
        }
    }

    /// Re-run trimming after a settings change.
    func retrim() async {
        guard var t = take else { return }
        let opts = settings.trimOptions
        let channels = t.channels, sr = t.sampleRate
        let r = await Task.detached { Silence.detect(channels, sampleRate: sr, options: opts) }.value
        let on = settings.autoTrim
        t.autoStart = on ? r.start : 0
        t.autoEnd = on ? r.end : t.frames
        t.start = t.autoStart
        t.end = t.autoEnd
        t.trimmed = on && r.trimmed
        take = t
        if phase == .saved { phase = .review }
    }

    func setTrim(start: Int, end: Int) {
        guard var t = take else { return }
        let minGap = Int(t.sampleRate * 0.01)
        t.start = max(0, min(start, t.frames - minGap))
        t.end = min(t.frames, max(end, t.start + minGap))
        take = t
        if phase == .saved && t.dirty { phase = .review }
    }

    func resetTrim() {
        guard let t = take else { return }
        stopPreview()
        setTrim(start: t.autoStart, end: t.autoEnd)
    }

    func save() async {
        guard let t = take, phase == .review || phase == .saved else { return }
        stopPreview()
        phase = .saving
        let s = settings
        do {
            let rendered = try await Task.detached(priority: .userInitiated) { () throws -> (Data, Musical.Result?) in
                var out = AudioMath.slice(t.channels, start: t.start, end: t.end, sampleRate: t.sampleRate)
                let musical = s.tagBpmKey ? Musical.analyze(out, sampleRate: t.sampleRate) : nil
                if !s.stereo { out = AudioMath.mono(out) }
                out = try AudioMath.resample(out, from: t.sampleRate, to: Double(s.sampleRate))
                return (try WAV.encode(out, sampleRate: s.sampleRate, bitDepth: s.bitDepth), musical)
            }.value
            let data = rendered.0
            let url = try FileStore.nextURL(folder: s.audioFolder, prefix: s.samplePrefix, ext: "wav", suffix: rendered.1?.nameSuffix ?? "")
            try FileStore.writeNew(data, to: url)
            let item = LibraryItem(kind: .sample, path: url.path, duration: t.selectionSeconds,
                                   created: Date(), format: "\(s.bitDepth)-bit WAV")
            addToLibrary(item)
            var nt = t
            nt.musical = rendered.1
            nt.savedURL = url
            nt.savedRange = t.start...t.end
            nt.backup.forEach { try? FileManager.default.removeItem(at: $0) }
            nt.backup = []
            take = nt
            lastSaved = item
            lastCopied = s.copyAudioToClipboard && Clipboard.copy(url)
            phase = .saved
        } catch {
            phase = .review
            message = error.localizedDescription
        }
    }

    func discardTake() {
        stopPreview()
        take?.backup.forEach { try? FileManager.default.removeItem(at: $0) }
        take = nil
        notice = nil; message = nil
        phase = .idle
    }

    // MARK: preview

    func togglePreview() {
        if player != nil { stopPreview(); return }
        guard let t = take else { return }
        let slice = AudioMath.slice(t.channels, start: t.start, end: t.end, sampleRate: t.sampleRate)
        guard let data = try? WAV.encode(slice, sampleRate: Int(t.sampleRate), bitDepth: 16),
              let p = try? AVAudioPlayer(data: data) else { return }
        player = p
        p.play()
        playTimer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let p = self.player, let t = self.take else { return }
                if !p.isPlaying { self.stopPreview(); return }
                self.playhead = t.start + Int(p.currentTime * t.sampleRate)
            }
        }
    }

    func stopPreview() {
        playTimer?.invalidate(); playTimer = nil
        player?.stop(); player = nil
        playhead = nil
    }

    // MARK: screen mode

    private func screenTarget() async throws -> ScreenTarget? {
        await refreshCatalog()
        guard let display = catalog.display(id: settings.displayID) else { throw JError(message ?? Permissions.screenMessage) }
        switch settings.screenTarget {
        case .display:
            return .display(display)
        case .window:
            guard let id = selectedWindowID, let w = catalog.windows.first(where: { $0.windowID == id }) else {
                throw JError("Pick a window to record from the menu first.")
            }
            return .window(w)
        case .area:
            guard let sel = await AreaSelector.shared.select() else { return nil }
            guard let d = catalog.displays.first(where: { $0.displayID == sel.displayID }) else { return .display(display) }
            settings.lastAreaRect = CodableRect(sel.rect)
            return .area(d, sel.rect)
        }
    }

    private func startScreen() async {
        phase = .preparing
        do {
            guard let target = try await screenTarget() else { phase = .idle; return }
            let s = settings
            let url = try FileStore.nextURL(folder: s.videoFolder, prefix: s.screenPrefix, ext: s.container.rawValue)
            if s.countdown > 0 {
                phase = .countdown
                _ = await Countdown.run(seconds: s.countdown)
            }
            let rec = ScreenRecorder()
            Self.wire(rec, model: self)
            screen = rec
            let opts = ScreenOptions(systemAudio: s.recordSystemAudio, microphone: s.recordMicrophone, micDeviceID: s.micDeviceID,
                                     fps: s.fps, codec: s.codec, container: s.container, resolution: s.resolution,
                                     showCursor: s.showCursor, showClicks: s.showClicks)
            try await rec.start(target: target, options: opts, ownApp: catalog.ownApp, ownWindows: catalog.ownWindows, to: url)
            elapsed = 0
            startedAt = Date()
            phase = .recording
            startTicking()
        } catch {
            screen = nil
            fail(error)
        }
    }

    private func stopScreen(reason: String?) async {
        phase = .processing
        stopTicking()
        guard let rec = screen else { phase = .idle; return }
        screen = nil
        do {
            guard let url = try await rec.stop(), FileManager.default.fileExists(atPath: url.path) else {
                throw JError("The recording file wasn’t created.")
            }
            let duration = (try? await AVURLAsset(url: url).load(.duration).seconds) ?? elapsed
            let s = settings
            let item = LibraryItem(kind: .screen, path: url.path, duration: duration.isFinite ? duration : elapsed, created: Date(),
                                   format: "\(s.codec == .hevc ? "HEVC" : "H.264") \(s.container.rawValue.uppercased())")
            addToLibrary(item)
            lastSaved = item
            lastCopied = s.copyVideoToClipboard && Clipboard.copy(url)
            notice = reason
            phase = .saved
        } catch {
            fail(error)
        }
    }

    // Callbacks that fire on capture threads are created outside the main actor on purpose.
    nonisolated private static func wire(_ cap: AudioCapture, to rec: TakeRecorder, model: AppModel) {
        cap.onBuffer = { [weak rec] l, r in rec?.append(l, r) }
        cap.onEnded = { [weak model] reason in Task { @MainActor in await model?.stop(reason: reason) } }
    }

    nonisolated private static func wire(_ rec: ScreenRecorder, model: AppModel) {
        rec.onEnded = { [weak model] reason in Task { @MainActor in await model?.stop(reason: reason) } }
    }

    // MARK: ticking (timer, live waveform, meters)

    private func startTicking() {
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.onTick() }
        }
    }

    private func stopTicking() { tick?.invalidate(); tick = nil; levels = (0, 0) }

    private func onTick() {
        if let rec = recorder {
            elapsed = rec.seconds
            let fresh = rec.drainLive()
            if !fresh.isEmpty {
                var l = live + fresh
                if l.count > Self.liveColumns * 2 { l.removeFirst(l.count - Self.liveColumns * 2) }
                live = l
            }
        } else if let scr = screen {
            elapsed = Date().timeIntervalSince(startedAt)
            let lv = scr.drainLevels()
            // smooth fall-off so meters don't flicker
            levels = (max(lv.system, levels.system * 0.82), max(lv.mic, levels.mic * 0.82))
        }
    }

    // MARK: library

    private func addToLibrary(_ item: LibraryItem) {
        library.insert(item, at: 0)
        Library.save(library)
    }

    func copy(_ item: LibraryItem) -> Bool {
        guard item.exists else { message = "\(item.name) was moved or deleted."; return false }
        return Clipboard.copy(item.url)
    }

    func toggleFavorite(_ item: LibraryItem) {
        guard let i = library.firstIndex(where: { $0.id == item.id }) else { return }
        library[i].favorite = !library[i].isFavorite
        Library.save(library)
    }

    /// What the recent list shows: search by name, optionally favourites only.
    var visibleLibrary: [LibraryItem] {
        let q = recentQuery.trimmingCharacters(in: .whitespaces).lowercased()
        return library.filter { item in
            (!recentFavoritesOnly || item.isFavorite) && (q.isEmpty || item.name.lowercased().contains(q) || item.format.lowercased().contains(q))
        }
    }

    func reveal(_ item: LibraryItem) { if item.exists { FileStore.revealInFinder(item.url) } }

    func remove(_ item: LibraryItem, trashFile: Bool) {
        if trashFile, item.exists {
            do {
                try FileStore.trash(item.url)
            } catch {
                message = "Couldn’t move \(item.name) to the Trash."
                return
            }
        }
        library.removeAll { $0.id == item.id }
        Library.save(library)
        if lastSaved?.id == item.id { lastSaved = nil }
    }

    func openFolder() {
        switch settings.mode {
        case .screen: FileStore.openFolder(settings.videoFolder)
        case .link: FileStore.openFolder(settings.folder(for: settings.linkFormat))
        case .audio: FileStore.openFolder(settings.audioFolder)
        }
    }

    // MARK: link mode

    func convertLink() async {
        if case .working = link.state { link.cancel(); return }
        message = nil; notice = nil; lastCopied = false
        let s = settings
        var range: ClosedRange<Double>?
        if linkPartOnly {
            guard let a = LinkConverter.parseTime(linkFrom), let b = LinkConverter.parseTime(linkTo) else {
                link.state = .failed("Times look like 0:42 or 1:02:30. Check the from and to boxes.")
                return
            }
            guard b > a else { link.state = .failed("The end time needs to be after the start time."); return }
            range = a...b
        }
        guard let url = await link.convert(link: linkText, format: s.linkFormat, settings: s, range: range) else { return }
        let duration = (try? await AVURLAsset(url: url).load(.duration).seconds) ?? 0
        let item = LibraryItem(kind: .link, path: url.path, duration: duration.isFinite ? duration : 0, created: Date(),
                               format: s.linkFormat.rawValue.uppercased())
        addToLibrary(item)
        lastSaved = item
        lastCopied = s.copyLinkToClipboard && Clipboard.copy(url)
    }

    /// Opens a downloaded (or any saved) audio file in the trim editor as a new sample.
    func trimAsSample(_ url: URL) async {
        stopPreview()
        do {
            let loaded = try await Task.detached(priority: .userInitiated) { try AudioFileLoader.load(url) }.value
            settings.mode = .audio
            await prepareTake(channels: loaded.channels, sampleRate: loaded.sampleRate, mode: .audio,
                              label: url.deletingPathExtension().lastPathComponent, backup: [], note: nil, autoFinish: false)
        } catch {
            message = "Couldn’t open \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    // MARK: recovery + errors

    private func recoverInterruptedTake() {
        guard let r = TakeRecorder.recoverAll().first else { return }
        Task {
            await prepareTake(channels: r.channels, sampleRate: r.meta.sampleRate, mode: r.meta.mode, label: r.meta.sourceLabel,
                              backup: [r.rawURL, r.metaURL],
                              note: "Recovered a take that was interrupted (jesterec or your Mac quit while recording).")
        }
    }

    private func fail(_ error: Error) {
        stopTicking()
        let text = error.localizedDescription
        if text == Permissions.screenMessage || text.hasPrefix("macOS says permission is on") { permissionHint = .screen }
        if text == Permissions.micMessage { permissionHint = .mic }
        message = text
        phase = .error
    }

    func dismissBanner() {
        message = nil
        notice = nil
        permissionHint = nil
        if phase == .error { phase = take == nil ? .idle : .review }
    }
}
