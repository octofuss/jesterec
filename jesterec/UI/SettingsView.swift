import SwiftUI
import AppKit

/// Slides over the main view. Every option is saved immediately.
/// Hovering any setting pops up a small tooltip saying what it does, in plain English.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { withAnimation(J.spring) { model.showSettings = false } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)).foregroundStyle(J.sageDark)
                        .frame(width: 32, height: 32).contentShape(Circle())
                }
                .buttonStyle(PressStyle())
                .keyboardShortcut(.escape, modifiers: [])
                Spacer()
                Text("settings").font(J.markItalic(24)).foregroundStyle(J.ink)
                Spacer()
                Color.clear.frame(width: 32, height: 32)
            }
            .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 4)

            ScrollView {
                VStack(spacing: 14) {
                    group("save to") {
                        folderRow("audio folder", $model.settings.audioFolder,
                                  hint: "Every audio file goes here: your recordings, plus wav and mp3 downloads from links. Click to pick another folder or make a new one.")
                        folderRow("video folder", $model.settings.videoFolder,
                                  hint: "Every video goes here: screen recordings, plus mp4 and mov downloads from links. Click to pick another folder or make a new one.")
                    }
                    group("clipboard clips") {
                        ClipsRow()
                    }
                    group("trimming") {
                        toggleRow("trim silence automatically", $model.settings.autoTrim,
                                  hint: "Cuts the dead air at the start and end of an audio recording, so the file begins right when the sound does. Quiet gaps in the middle are kept.")
                        sliderRow("sensitivity", value: $model.settings.sensitivity, range: 0...100, step: 5,
                                  display: model.settings.sensitivity < 34 ? "low" : model.settings.sensitivity < 67 ? "medium" : "high",
                                  enabled: model.settings.autoTrim,
                                  hint: "How quiet a sound can be and still count as sound. Higher keeps soft starts and fading tails. Lower cuts tighter, but might clip a quiet beginning. Medium suits most things.")
                        sliderRow("keep before the sound", value: $model.settings.preRollMs, range: 0...500, step: 10,
                                  display: "\(Int(model.settings.preRollMs)) ms", enabled: model.settings.autoTrim,
                                  hint: "A sliver of time kept just before the sound starts, so the very first hit isn't chopped. 30 ms is plenty for most sounds.")
                        sliderRow("keep after the sound", value: $model.settings.postRollMs, range: 0...2000, step: 50,
                                  display: "\(Int(model.settings.postRollMs)) ms", enabled: model.settings.autoTrim,
                                  hint: "How much is kept after the sound fades out, so reverb and echo tails ring out naturally instead of being cut off.")
                    }
                    group("audio files") {
                        pickerRow("bit depth", $model.settings.bitDepth, [(16, "16-bit"), (24, "24-bit")],
                                  hint: "24-bit keeps more detail in quiet sounds. 16-bit is CD quality and makes smaller files. If unsure, use 24.")
                        pickerRow("sample rate", $model.settings.sampleRate, [(44100, "44.1 kHz"), (48000, "48 kHz")],
                                  hint: "How many slices of sound per second. Match your DAW project: 44.1 kHz is the music standard, 48 kHz is the video standard.")
                        pickerRow("channels", $model.settings.stereo, [(true, "stereo"), (false, "mono")],
                                  hint: "Stereo keeps left and right separate. Mono blends them into one, which halves the file size.")
                        pickerRow("when a recording ends", $model.settings.audioDestination, [(.clipboard, "clipboard"), (.folder, "folder")],
                                  hint: "Clipboard: the recording is ready to paste (⌘V) or drag into your DAW, but isn't saved to your folder, so you can tweak the trim and copy again. Folder: it's saved in your audio folder. You can also switch this on the audio tab.")
                        toggleRow("finish automatically on stop", $model.settings.autoSave,
                                  hint: "On: the moment you press stop, the recording is saved (or copied, in clipboard mode). Off: you trim it first, then press save or copy yourself.")
                        toggleRow("also copy saved files", $model.settings.copyAudioToClipboard,
                                  hint: "In folder mode: after saving, the file is copied too, so you can paste it straight into your DAW or Finder with ⌘V.")
                        toggleRow("add BPM & key to names", $model.settings.tagBpmKey,
                                  hint: "jesterec guesses the tempo and key and adds them to the file name, like Sample_014_92bpm_Am.wav. It's a guess, so check it by ear.")
                        textRow("file names", $model.settings.samplePrefix, suffix: model.settings.tagBpmKey ? "_001_92bpm_Am.wav" : "_001.wav",
                                hint: "The word at the start of every audio file name. Files are numbered after it: Sample_001, Sample_002, and so on.")
                    }
                    group("screen recording") {
                        pickerRow("frame rate", $model.settings.fps, [(24, "24"), (30, "30"), (60, "60")],
                                  hint: "Pictures per second. 60 is the smoothest, 30 makes smaller files, 24 looks like film.")
                        pickerRow("quality", $model.settings.resolution, [(.full, "full"), (.half, "half size")],
                                  hint: "Full records at your screen's real sharpness. Half size makes files about four times smaller.")
                        pickerRow("codec", $model.settings.codec, [(.hevc, "HEVC"), (.h264, "H.264")],
                                  hint: "How the video is compressed. HEVC makes smaller files at the same quality. H.264 plays on everything, including older devices.")
                        pickerRow("file type", $model.settings.container, [(.mov, ".mov"), (.mp4, ".mp4")],
                                  hint: ".mov is Apple's format, best for QuickTime and Final Cut. .mp4 works pretty much everywhere else.")
                        pickerRow("countdown", $model.settings.countdown, [(0, "off"), (3, "3 s"), (5, "5 s")],
                                  hint: "Waits a few seconds after you press record, so you can get ready before it starts.")
                        toggleRow("show the pointer", $model.settings.showCursor,
                                  hint: "Whether your mouse pointer appears in the video.")
                        toggleRow("highlight clicks", $model.settings.showClicks,
                                  hint: "Draws a circle wherever you click. Handy for tutorials.")
                        toggleRow("also copy to clipboard", $model.settings.copyVideoToClipboard,
                                  hint: "After recording, the video file is copied too, so you can paste it anywhere with ⌘V.")
                        textRow("file names", $model.settings.screenPrefix, suffix: "_001.\(model.settings.container.rawValue)",
                                hint: "The word at the start of every screen recording's name. Files are numbered after it: Screen_001, Screen_002, and so on.")
                    }
                    group("link mode") {
                        pickerRow("mp3 quality", $model.settings.mp3Bitrate, [(192, "192"), (256, "256"), (320, "320 kbps")],
                                  hint: "Higher sounds better and makes bigger files. 320 is the best an mp3 can be. (wav downloads are always full quality.)")
                        pickerRow("video quality", $model.settings.videoMaxHeight, [(720, "720p"), (1080, "1080p"), (0, "best")],
                                  hint: "The sharpest picture to download. Best grabs the highest the video has, which can make very large files.")
                        pickerRow("sign in with", $model.settings.cookieBrowser, [(.off, "none"), (.safari, "Safari"), (.chrome, "Chrome")],
                                  hint: "Some Instagram posts and age-restricted YouTube videos only load when you're logged in. This borrows your login from that browser. Leave it on none unless a link fails.")
                        toggleRow("also copy to clipboard", $model.settings.copyLinkToClipboard,
                                  hint: "After a download finishes, the file is copied too, so you can paste it with ⌘V.")
                        row(model.link.tools.ytdlpVersion.map { "yt-dlp \($0)" } ?? "yt-dlp not installed",
                            hint: "yt-dlp is the free tool that does the downloading. YouTube and Instagram change often, so if links start failing, press update.") {
                            Button(model.link.setupBusy ? "updating…" : "update") { Task { await model.link.updateYtDlp() } }
                                .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(J.sageDark)
                                .disabled(model.link.tools.ytdlp == nil || model.link.setupBusy)
                        }
                    }
                    group("permissions") {
                        linkRow("screen & system audio recording",
                                hint: "Opens System Settings, where you allow jesterec to record your screen and the sound your Mac plays.") { Permissions.openScreenSettings() }
                        linkRow("microphone",
                                hint: "Opens System Settings, where you allow jesterec to use your microphone or audio interface.") { Permissions.openMicSettings() }
                    }
                    Button { NSApplication.shared.terminate(nil) } label: {
                        Text("quit jesterec")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(J.redDark)
                            .frame(maxWidth: .infinity).frame(height: 40)
                            .background(Squircle(J.rMD).fill(J.redPale))
                    }
                    .buttonStyle(PressStyle(scale: 0.97))
                    .disabled(model.isRecording)
                    HStack(spacing: 8) {
                        Wordmark(size: 15, color: J.ink2)
                        Text("⌥⇧R audio · ⌥⇧Space video, from anywhere").font(.system(size: 11)).foregroundStyle(J.ink3)
                    }
                    .padding(.top, 4).padding(.bottom, 10)
                }
                .padding(.horizontal, 16).padding(.top, 6)
            }
            .onChange(of: model.settings.trimOptions) { _, _ in Task { await model.retrim() } }
            .onChange(of: model.settings.autoTrim) { _, _ in Task { await model.retrim() } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(J.paper2.ignoresSafeArea())
        .shadow(color: J.ink.opacity(0.15), radius: 20, x: -6)
    }

    // MARK: building blocks

    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: title).padding(.leading, 4)
            VStack(spacing: 0) { content() }
                .background(Squircle(J.rMD).fill(J.paper))
                .overlay(Squircle(J.rMD).strokeBorder(J.hairline))
                .shadow(color: J.ink.opacity(0.04), radius: 3, y: 1)
        }
    }

    /// Hovering this row pops up a tooltip with `text`.
    private func explains<V: View>(_ view: V, _ text: String) -> some View {
        view
            .contentShape(Rectangle())
            .help(text)
    }

    private func row<Trailing: View>(_ label: String, hint text: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        explains(
            HStack(spacing: 12) {
                Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(J.ink)
                Spacer(minLength: 8)
                trailing()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .overlay(alignment: .bottom) { Rectangle().fill(J.hairline).frame(height: 1).padding(.leading, 12) },
            text)
    }

    private func toggleRow(_ label: String, _ value: Binding<Bool>, hint text: String) -> some View {
        row(label, hint: text) { Toggle("", isOn: value).toggleStyle(.switch).labelsHidden().tint(J.sage).controlSize(.small) }
    }

    private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, display: String, enabled: Bool, hint text: String) -> some View {
        explains(
            VStack(spacing: 6) {
                HStack {
                    Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(J.ink)
                    Spacer()
                    Text(display).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(J.sageDark)
                }
                Slider(value: value, in: range, step: step).tint(J.sage).controlSize(.small).disabled(!enabled)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .opacity(enabled ? 1 : 0.45)
            .overlay(alignment: .bottom) { Rectangle().fill(J.hairline).frame(height: 1).padding(.leading, 12) },
            enabled ? text : text + " (Turn on “trim silence automatically” to use this.)")
    }

    private func pickerRow<T: Hashable>(_ label: String, _ value: Binding<T>, _ options: [(T, String)], hint text: String) -> some View {
        row(label, hint: text) {
            Picker("", selection: value) {
                ForEach(options.indices, id: \.self) { i in Text(options[i].1).tag(options[i].0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .frame(maxWidth: options.count > 2 ? 180 : 150)
        }
    }

    private func folderRow(_ label: String, _ value: Binding<String>, hint text: String) -> some View {
        row(label, hint: text) {
            Button {
                if let p = FileStore.chooseFolder(startingAt: value.wrappedValue) { value.wrappedValue = p }
            } label: {
                HStack(spacing: 5) {
                    Text(FileStore.displayPath(value.wrappedValue)).lineLimit(1).truncationMode(.head)
                    Image(systemName: "folder").font(.system(size: 11))
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(J.sageDark)
                .padding(.horizontal, 10).frame(height: 28).frame(maxWidth: 200)
                .background(Squircle(J.rSM).fill(J.paper2))
                .overlay(Squircle(J.rSM).strokeBorder(J.hairline))
            }
            .buttonStyle(PressStyle())
        }
    }

    private func textRow(_ label: String, _ value: Binding<String>, suffix: String, hint text: String) -> some View {
        row(label, hint: text) {
            HStack(spacing: 0) {
                TextField("", text: Binding(
                    get: { value.wrappedValue },
                    set: { value.wrappedValue = String($0.filter { !"/:\\".contains($0) }.prefix(40)) }
                ))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 80)
                Text(suffix).font(.system(size: 12)).foregroundStyle(J.ink3)
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(Squircle(J.rSM).fill(J.paper2))
            .overlay(Squircle(J.rSM).strokeBorder(J.hairline))
        }
    }

    private func linkRow(_ label: String, hint text: String, action: @escaping () -> Void) -> some View {
        row(label, hint: text) {
            Button(action: action) {
                HStack(spacing: 4) { Text("open"); Image(systemName: "arrow.up.right") }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(J.sageDark)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Size of jesterec's clip folder (clipboard-only takes and drags before saving), with a button to clear it.
private struct ClipsRow: View {
    @State private var size: Int64 = 0
    @State private var cleared = false
    @State private var failed = false

    var body: some View {
        HStack(spacing: 12) {
            Text(failed ? "couldn’t clear, try again" : (cleared ? "cleared" : "\(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) used"))
                .font(.system(size: 13, weight: .medium)).foregroundStyle(failed ? J.redDark : J.ink)
            Spacer(minLength: 8)
            Button("show") { NSWorkspace.shared.open(FileStore.clipsDir) }
                .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(J.sageDark)
            Button("move to Trash") {
                do { try FileStore.clearClips(); cleared = true; failed = false } catch { failed = true }
                size = FileStore.clipsSize()
            }
            .buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).foregroundStyle(J.redDark)
            .disabled(size == 0)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .help("Recordings you only copied or dragged (never saved) are kept here, because your DAW may still be using them. Clear them once you've saved or bounced what you need. They go to the Trash, so you can get them back.")
        .onAppear { size = FileStore.clipsSize() }
    }
}
