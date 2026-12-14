import Foundation

enum Mode: String, Codable, CaseIterable, Identifiable {
    case audio, screen, link
    var id: String { rawValue }
    var title: String { rawValue }
    var blurb: String {
        switch self {
        case .audio: return "record sound from your Mac, your mic, or both"
        case .screen: return "video of your screen + sound"
        case .link: return "YouTube / Instagram link → wav, mp3, mp4, mov"
        }
    }

    // Older versions had a separate "sample" mode; it is now part of audio.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Mode(rawValue: raw) ?? .audio
    }
}

/// What "system audio" means in audio mode: everything, or one app. (`device` is only read from old settings.)
enum AudioSourceKind: String, Codable { case system, app, device }

struct AudioSourceChoice: Codable, Equatable {
    var kind: AudioSourceKind = .system
    var appBundleID: String? = nil
    var appName: String? = nil
    var deviceID: String? = nil
    var deviceName: String? = nil
}

enum ScreenTargetKind: String, Codable { case display, window, area }

/// Where an audio recording goes when it's done.
enum AudioDestination: String, Codable {
    /// only jesterec's clip folder + the clipboard: paste or drag it, nothing lands in your audio folder
    case clipboard
    /// saved in the audio folder (and copied too if that setting is on)
    case folder
}

enum VideoCodecChoice: String, Codable, CaseIterable { case h264, hevc }
enum ContainerChoice: String, Codable, CaseIterable { case mov, mp4 }
enum ResolutionChoice: String, Codable, CaseIterable { case full, half }

struct Settings: Codable, Equatable {
    var mode: Mode = .audio
    /// bumped when defaults change in a way old settings need moving to
    var schema = Settings.currentSchema

    // sources
    var audioSource = AudioSourceChoice()
    /// audio mode: record what the Mac plays (everything or one app)
    var audioUseSystem = true
    /// audio mode: record the microphone too (or only the mic when system is off)
    var audioUseMic = false
    var screenTarget: ScreenTargetKind = .display
    var displayID: UInt32? = nil
    var lastAreaRect: CodableRect? = nil

    // trimming (audio mode)
    var autoTrim = true
    var sensitivity: Double = 50
    var preRollMs: Double = 30
    var postRollMs: Double = 250

    // audio format
    var bitDepth = 24
    var sampleRate = 48000
    var stereo = true

    // audio files
    var autoSave = true
    var audioDestination: AudioDestination = .folder
    var copyAudioToClipboard = true
    /// add detected tempo and key to sample names, e.g. Sample_014_92bpm_Am.wav
    var tagBpmKey = false
    var audioFolder = Settings.defaultAudioFolder
    var samplePrefix = "Sample"

    // microphone (shared by audio and screen mode; nil = the Mac's default mic)
    var micDeviceID: String? = nil
    var micDeviceName: String? = nil
    /// all videos (screen recordings, mp4/mov downloads)
    var videoFolder = Settings.defaultVideoFolder

    // screen recording
    var recordSystemAudio = true
    var recordMicrophone = false
    var fps = 60
    var codec: VideoCodecChoice = .hevc
    var container: ContainerChoice = .mov
    var resolution: ResolutionChoice = .full
    var showCursor = true
    var showClicks = false
    var countdown = 3
    var copyVideoToClipboard = false
    var screenPrefix = "Screen"

    // link mode
    var linkFormat: LinkFormat = .wav
    var videoMaxHeight = 1080          // 0 = best available
    var mp3Bitrate = 320
    var cookieBrowser: CookieBrowser = .off
    var copyLinkToClipboard = true

    static let currentSchema = 2

    /// every audio file: recordings and wav/mp3 downloads
    static var defaultAudioFolder: String {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0].appendingPathComponent("jesterAudio").path
    }
    /// every video file: screen recordings and mp4/mov downloads
    static var defaultVideoFolder: String {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0].appendingPathComponent("jesterVideo").path
    }

    /// Where a link download of this format goes.
    func folder(for format: LinkFormat) -> String { format.isAudio ? audioFolder : videoFolder }

    var trimOptions: TrimOptions {
        TrimOptions(marginDb: Silence.margin(fromSensitivity: sensitivity), preRollMs: preRollMs, postRollMs: postRollMs)
    }

    // MARK: persistence
    private static let key = "jesterec.settings.v1"

    static func load() -> Settings {
        guard let data = UserDefaults.standard.data(forKey: key) else { return Settings() }
        // decode leniently so new settings get their defaults
        var s = (try? JSONDecoder().decode(Settings.self, from: data)) ?? Settings()
        if s.schema < 2 {
            // 1.2: one folder for all audio, one for all video, both in Downloads
            s.audioFolder = defaultAudioFolder
            s.videoFolder = defaultVideoFolder
            s.schema = currentSchema
            s.save()
        }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Settings.key) }
    }
}

// Lenient decoding: any missing key keeps its default (so updates never wipe your settings).
extension Settings {
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: AnyKey.self)
        func v<T: Decodable>(_ k: String, _ cur: T) -> T {
            if let decoded = try? c.decodeIfPresent(T.self, forKey: AnyKey(k)) { return decoded }
            return cur
        }
        mode = v("mode", mode)
        schema = v("schema", 1)   // settings saved before 1.2 have no schema
        audioSource = v("audioSource", audioSource)
        audioUseSystem = v("audioUseSystem", audioUseSystem)
        audioUseMic = v("audioUseMic", audioUseMic)
        videoFolder = v("videoFolder", videoFolder)
        screenTarget = v("screenTarget", screenTarget)
        displayID = v("displayID", displayID)
        lastAreaRect = v("lastAreaRect", lastAreaRect)
        autoTrim = v("autoTrim", autoTrim)
        sensitivity = v("sensitivity", sensitivity)
        preRollMs = v("preRollMs", preRollMs)
        postRollMs = v("postRollMs", postRollMs)
        bitDepth = v("bitDepth", bitDepth)
        sampleRate = v("sampleRate", sampleRate)
        stereo = v("stereo", stereo)
        autoSave = v("autoSave", autoSave)
        audioDestination = v("audioDestination", audioDestination)
        copyAudioToClipboard = v("copyAudioToClipboard", copyAudioToClipboard)
        tagBpmKey = v("tagBpmKey", tagBpmKey)
        audioFolder = v("audioFolder", audioFolder)
        samplePrefix = v("samplePrefix", samplePrefix)
        recordSystemAudio = v("recordSystemAudio", recordSystemAudio)
        recordMicrophone = v("recordMicrophone", recordMicrophone)
        micDeviceID = v("micDeviceID", micDeviceID)
        micDeviceName = v("micDeviceName", micDeviceName)
        fps = v("fps", fps)
        codec = v("codec", codec)
        container = v("container", container)
        resolution = v("resolution", resolution)
        showCursor = v("showCursor", showCursor)
        showClicks = v("showClicks", showClicks)
        countdown = v("countdown", countdown)
        copyVideoToClipboard = v("copyVideoToClipboard", copyVideoToClipboard)
        screenPrefix = v("screenPrefix", screenPrefix)
        linkFormat = v("linkFormat", linkFormat)
        videoMaxHeight = v("videoMaxHeight", videoMaxHeight)
        mp3Bitrate = v("mp3Bitrate", mp3Bitrate)
        cookieBrowser = v("cookieBrowser", cookieBrowser)
        copyLinkToClipboard = v("copyLinkToClipboard", copyLinkToClipboard)

        // Before 1.2, "input device" was its own audio source. Now it's the mic switch.
        if audioSource.kind == .device {
            audioUseSystem = false
            audioUseMic = true
            micDeviceID = audioSource.deviceID
            micDeviceName = audioSource.deviceName
            audioSource = AudioSourceChoice(kind: .system)
        }
    }
}

struct AnyKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(_ s: String) { stringValue = s }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

struct CodableRect: Codable, Equatable {
    var x: Double, y: Double, w: Double, h: Double
    init(_ r: CGRect) { x = r.origin.x; y = r.origin.y; w = r.width; h = r.height }
    var rect: CGRect { CGRect(x: x, y: y, width: w, height: h) }
}
