import SwiftUI
import ScreenCaptureKit
import AVFoundation

struct MainView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            background
            VStack(spacing: 10) {
                header
                ModePicker(mode: $model.settings.mode, disabled: model.isRecording || model.isBusy)
                if model.settings.mode == .link {
                    LinkPanel(link: model.link)
                    banners
                } else {
                    if model.settings.mode == .screen { ScreenSourceBar() } else { AudioSourceBar() }
                    StageView()
                    banners
                    ResultCard()
                }
                RecentList()
            }
            .padding(16)
            .animation(J.spring, value: model.phase)
            .animation(J.spring, value: model.settings.mode)

            if model.showSettings {
                SettingsView()
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            }
        }
        .frame(width: 380)
        .task { await model.refreshCatalog() }
    }

    private var background: some View {
        ZStack {
            J.paper2
            RadialGradient(colors: [J.sagePale, J.sagePale.opacity(0)], center: .topLeading, startRadius: 0, endRadius: 320)
            RadialGradient(colors: [J.redPale, J.redPale.opacity(0)], center: .bottomTrailing, startRadius: 0, endRadius: 260)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack {
            Wordmark(size: 25)
            Spacer()
            StatusChip(text: statusText, tone: statusTone)
            Button { withAnimation(J.spring) { model.showSettings = true } } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(J.sageDark)
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .help("Settings")
        }
        .frame(height: 34)
    }

    private var statusText: String {
        switch model.phase {
        case .idle: return "ready"
        case .preparing: return "starting"
        case .countdown: return "get ready"
        case .recording: return "recording"
        case .processing: return model.settings.mode == .audio && model.settings.autoTrim ? "trimming" : "finishing"
        case .review:
            if let t = model.take, let r = t.clipboardRange, r == t.start...t.end { return "on clipboard" }
            return "review"
        case .saving: return "saving"
        case .saved: return "saved"
        case .error: return "needs attention"
        }
    }

    private var statusTone: StatusChip.Tone {
        switch model.phase {
        case .recording: return .live
        case .countdown, .preparing, .error: return .red
        default: return .sage
        }
    }

    private var permissionAction: (() -> Void)? {
        guard let hint = model.permissionHint else { return nil }
        return {
            if hint == .screen { Permissions.openScreenSettings() } else { Permissions.openMicSettings() }
        }
    }

    @ViewBuilder private var banners: some View {
        if let m = model.message {
            Banner(text: m, isError: true,
                   actionTitle: model.permissionHint == nil ? nil : "open settings",
                   action: permissionAction,
                   onClose: { model.dismissBanner() })
        } else if let n = model.notice {
            Banner(text: n, isError: false, onClose: { model.dismissBanner() })
        }
    }
}

// MARK: mode picker

struct ModePicker: View {
    @Binding var mode: Mode
    let disabled: Bool
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Mode.allCases) { m in
                Button { withAnimation(J.spring) { mode = m } } label: {
                    VStack(spacing: 1) {
                        Text(m.title).font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundStyle(mode == m ? J.ink : J.ink2)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background {
                        if mode == m {
                            Squircle(J.rSM - 2)
                                .fill(J.paper)
                                .shadow(color: J.ink.opacity(0.10), radius: 2, y: 1)
                                .overlay(Squircle(J.rSM - 2).strokeBorder(J.sageSoft))
                                .matchedGeometryEffect(id: "thumb", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Squircle(J.rSM).fill(J.paper2))
        .overlay(Squircle(J.rSM).strokeBorder(J.hairline))
        .disabled(disabled)
        .opacity(disabled ? 0.6 : 1)
        .help(mode.blurb)
    }
}

// MARK: source bars

private struct SourceLabel: View {
    let icon: String
    let kind: String
    let name: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(J.sageDark)
                .frame(width: 32, height: 32)
                .background(Squircle(J.rSM).fill(J.sagePale))
            VStack(alignment: .leading, spacing: 0) {
                Text(kind.uppercased()).font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(J.ink3)
                Text(name).font(.system(size: 13, weight: .semibold)).foregroundStyle(J.ink).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(J.ink3)
        }
        .padding(.vertical, 7).padding(.leading, 8).padding(.trailing, 12)
        .background(Squircle(J.rMD).fill(J.paper.opacity(0.75)))
        .overlay(Squircle(J.rMD).strokeBorder(J.paper, lineWidth: 1))
        .shadow(color: J.ink.opacity(0.05), radius: 4, y: 2)
        .contentShape(Squircle(J.rMD))
    }
}

/// Audio mode: what to record. Like screen mode: system audio and/or the mic.
struct AudioSourceBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let src = model.settings.audioSource
        VStack(spacing: 8) {
            JMenu(width: 320) {
                switch src.kind {
                case .app: SourceLabel(icon: "app.dashed", kind: "system audio · one app", name: src.appName ?? "app")
                default: SourceLabel(icon: "speaker.wave.2", kind: "system audio", name: "everything your Mac plays")
                }
            } content: {
                JMenuItem(title: "everything", subtitle: "all the sound your Mac plays", systemImage: "speaker.wave.2", checked: src.kind != .app) {
                    model.settings.audioSource = AudioSourceChoice(kind: .system)
                    model.settings.audioUseSystem = true
                }
                JMenuGroup(title: "only one app", subtitle: src.kind == .app ? src.appName : nil, systemImage: "app.dashed", startOpen: src.kind == .app) {
                    if model.catalog.apps.isEmpty {
                        Text("no apps with windows open").font(.system(size: 12)).foregroundStyle(J.ink3).padding(8)
                    }
                    ForEach(model.catalog.apps, id: \.processID) { app in
                        JMenuItem(title: app.applicationName, checked: src.kind == .app && src.appBundleID == app.bundleIdentifier) {
                            model.settings.audioSource = AudioSourceChoice(kind: .app, appBundleID: app.bundleIdentifier, appName: app.applicationName)
                            model.settings.audioUseSystem = true
                        }
                    }
                }
                JMenuDivider()
                JMenuItem(title: "refresh list", systemImage: "arrow.clockwise", keepOpen: true) { Task { await model.refreshCatalog() } }
            }
            .opacity(model.settings.audioUseSystem ? 1 : 0.45)

            HStack(spacing: 6) {
                ToggleChip(title: "system audio", systemImage: "speaker.wave.2", offImage: "speaker.slash", on: $model.settings.audioUseSystem)
                ToggleChip(title: "mic", systemImage: "mic", offImage: "mic.slash", on: $model.settings.audioUseMic)
                    .help(model.settings.micDeviceName ?? "default microphone")
                if model.settings.audioUseMic { MicPicker().transition(.scale.combined(with: .opacity)) }
                Spacer()
                DestinationPicker()
            }
            .animation(J.spring, value: model.settings.audioUseMic)
        }
        .disabled(model.isRecording || model.isBusy)
    }
}

/// Audio mode, picked before recording: keep takes on the clipboard only, or save them to the folder.
struct DestinationPicker: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let clip = model.settings.audioDestination == .clipboard
        JMenu(width: 270) {
            HStack(spacing: 4) {
                Image(systemName: clip ? "doc.on.clipboard" : "folder").font(.system(size: 10.5, weight: .semibold))
                Text(clip ? "clipboard" : "folder").font(.system(size: 12, weight: .semibold))
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold))
            }
            .foregroundStyle(J.sageDark)
            .padding(.horizontal, 10).frame(height: 28)
            .background(Capsule().fill(J.paper))
            .overlay(Capsule().strokeBorder(J.hairline))
        } content: {
            JMenuHeader(text: "when a recording ends")
            JMenuItem(title: "clipboard only", subtitle: "ready to ⌘V or drag into your DAW, not saved to a folder",
                      systemImage: "doc.on.clipboard", checked: clip) {
                model.settings.audioDestination = .clipboard
            }
            JMenuItem(title: "save to folder", subtitle: "kept in \(FileStore.displayPath(model.settings.audioFolder))",
                      systemImage: "folder", checked: !clip) {
                model.settings.audioDestination = .folder
            }
        }
        .help(clip ? "Recordings go to the clipboard only. Press save on one to keep it in your folder."
                   : "Recordings are saved to your audio folder.")
    }
}

/// Small chevron next to the mic chip: which microphone or input device to use.
struct MicPicker: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        JMenu(width: 260) {
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(J.sageDark)
                .frame(width: 26, height: 26).background(Circle().fill(J.sagePale))
        } content: {
            JMenuHeader(text: "microphone or input")
            JMenuItem(title: "default microphone", systemImage: "mic", checked: model.settings.micDeviceID == nil) {
                model.settings.micDeviceID = nil
                model.settings.micDeviceName = nil
            }
            ForEach(model.devices) { d in
                JMenuItem(title: d.name, systemImage: "mic", checked: model.settings.micDeviceID == d.id) {
                    model.settings.micDeviceID = d.id
                    model.settings.micDeviceName = d.name
                }
            }
        }
        .help("Pick which microphone, audio interface or loopback device to use")
    }
}

struct ScreenSourceBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 8) {
            JMenu(width: 330) {
                SourceLabel(icon: targetIcon, kind: targetKind, name: targetName)
            } content: {
                JMenuHeader(text: "whole screen")
                ForEach(model.catalog.displays, id: \.displayID) { d in
                    JMenuItem(title: displayName(d), systemImage: "display",
                              checked: model.settings.screenTarget == .display && model.catalog.display(id: model.settings.displayID)?.displayID == d.displayID) {
                        model.settings.screenTarget = .display
                        model.settings.displayID = d.displayID
                    }
                }
                JMenuDivider()
                JMenuGroup(title: "one window", subtitle: model.settings.screenTarget == .window ? windowName : nil, systemImage: "macwindow",
                           startOpen: model.settings.screenTarget == .window) {
                    if model.catalog.windows.isEmpty {
                        Text("no windows found").font(.system(size: 12)).foregroundStyle(J.ink3).padding(8)
                    }
                    ForEach(model.catalog.windows, id: \.windowID) { w in
                        JMenuItem(title: CaptureCatalog.windowTitle(w),
                                  checked: model.settings.screenTarget == .window && model.selectedWindowID == w.windowID) {
                            model.settings.screenTarget = .window
                            model.selectedWindowID = w.windowID
                        }
                    }
                }
                JMenuItem(title: "drag an area", subtitle: "you draw it when you press record", systemImage: "rectangle.dashed",
                          checked: model.settings.screenTarget == .area) {
                    model.settings.screenTarget = .area
                }
                JMenuDivider()
                JMenuItem(title: "refresh list", systemImage: "arrow.clockwise", keepOpen: true) { Task { await model.refreshCatalog() } }
            }

            HStack(spacing: 6) {
                ToggleChip(title: "system audio", systemImage: "speaker.wave.2", offImage: "speaker.slash", on: $model.settings.recordSystemAudio)
                ToggleChip(title: model.settings.recordMicrophone ? (model.settings.micDeviceName ?? "mic") : "mic",
                           systemImage: "mic", offImage: "mic.slash", on: $model.settings.recordMicrophone)
                if model.settings.recordMicrophone {
                    MicPicker().transition(.scale.combined(with: .opacity))
                }
                Spacer()
                Text("\(model.settings.fps) fps")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(J.ink3)
            }
            .animation(J.spring, value: model.settings.recordMicrophone)
        }
        .disabled(model.isRecording || model.isBusy)
    }

    private var windowName: String? {
        guard let id = model.selectedWindowID, let w = model.catalog.windows.first(where: { $0.windowID == id }) else { return nil }
        return CaptureCatalog.windowTitle(w)
    }
    private var targetIcon: String {
        switch model.settings.screenTarget { case .display: return "display"; case .window: return "macwindow"; case .area: return "rectangle.dashed" }
    }
    private var targetKind: String {
        switch model.settings.screenTarget { case .display: return "whole screen"; case .window: return "one window"; case .area: return "an area" }
    }
    private var targetName: String {
        switch model.settings.screenTarget {
        case .display:
            return model.catalog.display(id: model.settings.displayID).map(displayName) ?? "main display"
        case .window:
            return windowName ?? "pick a window"
        case .area:
            return "you drag it when you press record"
        }
    }
    private func displayName(_ d: SCDisplay) -> String {
        let main = d.displayID == CGMainDisplayID()
        return "\(main ? "main display" : "display") · \(d.width)×\(d.height)"
    }
}

struct ToggleChip: View {
    let title: String
    let systemImage: String
    let offImage: String
    @Binding var on: Bool
    var body: some View {
        Button { withAnimation(J.spring) { on.toggle() } } label: {
            HStack(spacing: 5) {
                Image(systemName: on ? systemImage : offImage).font(.system(size: 11, weight: .semibold))
                Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(on ? J.sageDark : J.ink3)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Capsule().fill(on ? J.sagePale : J.paper))
            .overlay(Capsule().strokeBorder(on ? J.sageSoft : J.hairline))
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: stage

struct StageView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(formatDuration(timerValue))
                    .font(.system(size: 34, weight: .light).monospacedDigit())
                    .foregroundStyle(J.ink)
                    .contentTransition(.numericText())
                Spacer()
                note
            }
            wave
            HStack {
                RoundIconButton(systemName: "xmark", help: "Discard this take", enabled: model.take != nil && model.phase != .saving && !model.isRecording) {
                    model.discardTake()
                }
                .frame(maxWidth: .infinity)
                RecordButton(recording: model.isRecording,
                             arming: model.phase == .preparing || model.phase == .countdown,
                             disabled: [.processing, .saving, .countdown].contains(model.phase)) {
                    model.toggleRecord()
                }
                RoundIconButton(systemName: model.playhead != nil ? "pause.fill" : "play.fill", help: "Preview what will be saved",
                                enabled: model.take != nil && !model.isRecording) {
                    model.togglePreview()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .glassCard()
    }

    private var timerValue: Double {
        if let t = model.take, !model.isRecording { return t.selectionSeconds }
        return model.elapsed
    }

    @ViewBuilder private var note: some View {
        if model.isRecording {
            HStack(spacing: 6) {
                Circle().fill(J.red).frame(width: 7, height: 7)
                Text("REC").font(.system(size: 10.5, weight: .bold)).tracking(0.8)
            }
            .foregroundStyle(J.redDark)
        } else if let t = model.take {
            Text(model.settings.autoTrim ? (t.trimmed ? "silence trimmed" : "no silence found") : "kept whole")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(J.ink3)
        } else {
            Text(hint).font(.system(size: 11.5, weight: .medium)).foregroundStyle(J.ink3)
        }
    }

    private var hint: String {
        switch model.phase {
        case .processing: return model.settings.mode == .audio && model.settings.autoTrim ? "finding the edges…" : "finishing the file…"
        case .preparing: return "starting…"
        case .countdown: return "get ready"
        default: return model.settings.mode == .screen ? "⌥⇧Space from anywhere" : "⌥⇧R from anywhere"
        }
    }

    @ViewBuilder private var wave: some View {
        if let t = model.take, !model.isRecording {
            TrimEditor(take: t, playhead: model.playhead, disabled: model.phase == .saving,
                       onChange: { s, e in model.setTrim(start: s, end: e) },
                       onCommit: { model.stopPreview() },
                       onReset: { model.resetTrim() })
        } else if model.settings.mode == .screen {
            Meters(system: model.settings.recordSystemAudio ? model.levels.system : nil,
                   mic: model.settings.recordMicrophone ? model.levels.mic : nil)
        } else {
            LiveWave(peaks: model.live, active: model.isRecording)
                .overlay {
                    if model.phase == .processing {
                        ProgressView().controlSize(.small).tint(J.sageDark)
                    }
                }
        }
    }
}

// MARK: result card (save / saved / copied)

struct ResultCard: View {
    @EnvironmentObject var model: AppModel
    @State private var copiedNow = false

    var body: some View {
        if let t = model.take, [.review, .saving, .saved].contains(model.phase) {
            audioCard(t)
        } else if model.phase == .saved, let item = model.lastSaved, item.kind == .screen {
            savedCard(name: item.name, meta: "\(formatDuration(item.duration)) · \(item.format)", item: item)
        }
    }

    private func audioCard(_ t: Take) -> some View {
        let s = model.settings
        let saved = model.phase == .saved
        let suffix = s.tagBpmKey ? (t.musical?.nameSuffix ?? "") : ""
        let name = saved ? (t.savedURL?.lastPathComponent ?? "") : ((try? FileStore.nextURL(folder: s.audioFolder, prefix: s.samplePrefix, ext: "wav", suffix: suffix).lastPathComponent) ?? "")
        let musical = s.tagBpmKey ? t.musical?.display.map { " · \($0)" } ?? "" : ""
        let meta = "\(formatDuration(t.selectionSeconds)) · \(s.bitDepth)-bit · \(s.sampleRate == 44100 ? "44.1" : "48") kHz\(s.stereo ? "" : " · mono")\(musical)"
        let clipMode = s.audioDestination == .clipboard
        let onClipboard = t.clipboardRange == t.start...t.end
        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(J.ink3)
                    .help("Drag this card into your DAW or Finder")
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.system(size: 14, weight: .semibold).monospacedDigit()).lineLimit(1).truncationMode(.middle)
                    Text(meta).font(.system(size: 11.5).monospacedDigit()).foregroundStyle(J.ink2).lineLimit(1)
                }
                Spacer(minLength: 4)
                if clipMode && !saved {
                    if onClipboard {
                        Pill(text: "copied", systemImage: "checkmark").overlay(Capsule().strokeBorder(J.sageSoft))
                    } else {
                        Button { model.copyClip() } label: {
                            Text(t.clipboardRange == nil ? "copy" : "copy again")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(J.paper)
                                .padding(.horizontal, 16).frame(height: 34)
                                .background(Capsule().fill(J.sageDark))
                                .shadow(color: J.sageDark.opacity(0.3), radius: 6, y: 2)
                        }
                        .buttonStyle(PressStyle())
                        .help("Put the selected part on the clipboard (not saved to a folder)")
                    }
                    Button { Task { await model.save() } } label: { Pill(text: "save", systemImage: "folder") }
                        .buttonStyle(PressStyle())
                        .disabled(model.phase == .saving)
                        .help("Also keep it in your audio folder")
                } else if saved {
                    Button { if let item = model.lastSaved { model.reveal(item) } } label: { Pill(text: "saved", systemImage: "checkmark") }
                        .buttonStyle(PressStyle()).help("Show in Finder")
                    copyButton
                } else {
                    Button { Task { await model.save() } } label: {
                        Text(model.phase == .saving ? "saving…" : (t.dirty ? "save as new" : "save"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(J.paper)
                            .padding(.horizontal, 18).frame(height: 34)
                            .background(Capsule().fill(J.sageDark))
                            .shadow(color: J.sageDark.opacity(0.3), radius: 6, y: 2)
                    }
                    .buttonStyle(PressStyle())
                    .disabled(model.phase == .saving)
                }
            }
            .glassCard(radius: J.rLG, padding: 12)
            // drag works before saving too: jesterec writes the selected part as a WAV on the spot
            .onDrag { model.dragProvider() }
            if saved {
                whereLine(folder: s.audioFolder)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "hand.draw").font(.system(size: 11))
                    Text(clipMode && onClipboard ? "on your clipboard, ⌘V to paste · or drag the card into your DAW"
                                                 : "drag the card into your DAW, no need to save first")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(J.sageDark)
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func savedCard(name: String, meta: String, item: LibraryItem) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "play.rectangle.fill").font(.system(size: 20)).foregroundStyle(J.sage)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.system(size: 14, weight: .semibold).monospacedDigit()).lineLimit(1)
                    Text(meta).font(.system(size: 11.5).monospacedDigit()).foregroundStyle(J.ink2)
                }
                Spacer()
                Button { model.reveal(item) } label: { Pill(text: "saved", systemImage: "checkmark") }
                    .buttonStyle(PressStyle()).help("Show in Finder")
                copyButton
            }
            .glassCard(radius: J.rLG, padding: 12)
            .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
            whereLine(folder: model.settings.videoFolder)
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    @ViewBuilder private var copyButton: some View {
        if model.lastCopied || copiedNow {
            Pill(text: "copied", systemImage: "checkmark")
                .overlay(Capsule().strokeBorder(J.sageSoft))
        } else {
            Button {
                if let item = model.lastSaved { copiedNow = model.copy(item) }
            } label: {
                Pill(text: "copy", systemImage: "doc.on.doc")
            }
            .buttonStyle(PressStyle())
        }
    }

    private func whereLine(folder: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "folder").font(.system(size: 11))
            Text(FileStore.displayPath(folder))
            if model.lastCopied || copiedNow {
                Text("·").foregroundStyle(J.sage)
                Text("on your clipboard, ⌘V to paste")
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(J.sageDark)
        .onChange(of: model.lastSaved?.id) { _, _ in copiedNow = false }
    }
}

// MARK: recent

struct RecentList: View {
    @EnvironmentObject var model: AppModel
    @State private var confirming: UUID?
    @State private var copied: UUID?
    @StateObject private var player = MiniPlayer()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                SectionLabel(text: "recent")
                searchField
                Button { withAnimation(J.spring) { model.recentFavoritesOnly.toggle() } } label: {
                    Image(systemName: model.recentFavoritesOnly ? "star.fill" : "star")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(model.recentFavoritesOnly ? J.redDark : J.ink3)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(model.recentFavoritesOnly ? J.redPale : Color.clear))
                }
                .buttonStyle(PressStyle())
                .help(model.recentFavoritesOnly ? "Show everything" : "Show favourites only")
                Button { model.openFolder() } label: {
                    Image(systemName: "folder").font(.system(size: 12, weight: .semibold)).foregroundStyle(J.sageDark)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(PressStyle())
                .help("Open the folder")
            }
            .padding(.horizontal, 4)

            let items = model.visibleLibrary
            if model.library.isEmpty {
                Text("Things you record appear here. Drag them straight into your DAW.")
                    .font(.system(size: 12)).foregroundStyle(J.ink3)
                    .padding(.vertical, 10).padding(.horizontal, 4)
            } else if items.isEmpty {
                Text(model.recentFavoritesOnly && model.recentQuery.isEmpty ? "No favourites yet. Tap ☆ on a sample to keep it here." : "Nothing matches “\(model.recentQuery)”.")
                    .font(.system(size: 12)).foregroundStyle(J.ink3)
                    .padding(.vertical, 10).padding(.horizontal, 4)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(items.prefix(40)) { item in row(item) }
                    }
                }
                .frame(maxHeight: 230)
            }
        }
        .padding(.top, 4)
    }

    private var searchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(J.ink3)
            TextField("search recent files", text: $model.recentQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
            if !model.recentQuery.isEmpty {
                Button { model.recentQuery = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(J.ink3) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9).frame(height: 26)
        .background(Capsule().fill(J.paper))
        .overlay(Capsule().strokeBorder(J.hairline))
        .frame(maxWidth: .infinity)
        .help("Filter your recent files by name, like “92bpm”, “Am” or “Screen”")
    }

    private func row(_ item: LibraryItem) -> some View {
        HStack(spacing: 8) {
            Button {
                if item.isAudioFile { player.toggle(item.url) } else { model.reveal(item) }
            } label: {
                Image(systemName: !item.isAudioFile ? "play.rectangle" : (player.playing == item.url ? "pause.fill" : "play.fill"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(player.playing == item.url ? J.paper : J.sageDark)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(player.playing == item.url ? J.sageDark : J.sagePale))
            }
            .buttonStyle(PressStyle())
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).lineLimit(1).truncationMode(.middle)
                Text("\(formatDuration(item.duration)) · \(item.format) · \(item.created.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11).monospacedDigit()).foregroundStyle(J.ink3).lineLimit(1)
            }
            Spacer(minLength: 2)
            if confirming == item.id {
                Button("remove") { confirming = nil; model.remove(item, trashFile: false) }
                    .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(J.ink2)
                    .padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(J.paper)).overlay(Capsule().strokeBorder(J.hairline))
                Button("move to Trash") { confirming = nil; model.remove(item, trashFile: true) }
                    .buttonStyle(.plain).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(J.paper)
                    .padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(J.redDark))
            } else {
                Button { model.toggleFavorite(item) } label: {
                    Image(systemName: item.isFavorite ? "star.fill" : "star")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(item.isFavorite ? J.red : J.ink3)
                        .frame(width: 24, height: 26).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .help(item.isFavorite ? "Remove from favourites" : "Add to favourites")
                if item.isAudioFile {
                    iconButton("scissors", help: "Trim into a sample") { Task { await model.trimAsSample(item.url) } }
                }
                iconButton(copied == item.id ? "checkmark" : "doc.on.doc", help: "Copy to clipboard") {
                    if model.copy(item) {
                        copied = item.id
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if copied == item.id { copied = nil } }
                    }
                }
                iconButton("magnifyingglass", help: "Show in Finder") { model.reveal(item) }
                iconButton("trash", help: "Remove") { confirming = item.id }
            }
        }
        .padding(.vertical, 6).padding(.horizontal, 7)
        .background(Squircle(J.rTile).fill(confirming == item.id ? J.redPale : (model.lastSaved?.id == item.id && model.phase == .saved ? J.sagePale.opacity(0.9) : Color.clear)))
        .contentShape(Squircle(J.rTile))
        // drag the actual file into Logic, Ableton, FL Studio, Finder…
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .help("Drag into your DAW")
    }

    private func iconButton(_ name: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 12, weight: .medium)).foregroundStyle(J.ink3)
                .frame(width: 24, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(help)
    }
}

@MainActor
final class MiniPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var playing: URL?
    private var player: AVAudioPlayer?

    func toggle(_ url: URL) {
        if playing == url { stop(); return }
        stop()
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.delegate = self
        p.play()
        player = p
        playing = url
    }

    func stop() { player?.stop(); player = nil; playing = nil }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}
