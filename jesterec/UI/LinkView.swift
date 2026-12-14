import SwiftUI
import AppKit

/// link mode: paste a YouTube / Instagram link, pick wav · mp3 · mp4 · mov, convert.
struct LinkPanel: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var link: LinkConverter
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 10) {
            if !link.tools.ready { ToolsSetupCard(link: link) }
            inputCard
            resultCard
        }
        .task {
            await link.detectTools()
            prefillFromClipboard()
        }
    }

    // MARK: input

    private var site: LinkConverter.Site? { LinkConverter.site(of: model.linkText) }
    private var working: Bool { if case .working = link.state { return true }; return false }

    private var inputCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: siteIcon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(site == nil ? J.ink3 : J.sageDark)
                    .frame(width: 32, height: 32)
                    .background(Squircle(J.rSM).fill(J.sagePale))
                TextField("paste a YouTube or Instagram link", text: $model.linkText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .focused($fieldFocused)
                    .onSubmit { Task { await model.convertLink() } }
                    .disabled(working)
                if model.linkText.isEmpty {
                    Button { paste() } label: {
                        Label("paste", systemImage: "doc.on.clipboard").font(.system(size: 12, weight: .semibold)).foregroundStyle(J.sageDark)
                    }
                    .buttonStyle(.plain)
                } else if !working {
                    Button { model.linkText = ""; link.state = .idle } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(J.ink3)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.leading, 6).padding(.trailing, 12).padding(.vertical, 6)
            .background(Squircle(J.rMD).fill(J.paper))
            .overlay(Squircle(J.rMD).strokeBorder(fieldFocused ? J.sage : J.hairline, lineWidth: fieldFocused ? 1.5 : 1))

            if !model.linkText.isEmpty && site == nil {
                Text("Only YouTube and Instagram links are supported.")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(J.redDark)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            FormatPicker(format: $model.settings.linkFormat, disabled: working)

            HStack(spacing: 6) {
                if model.settings.linkFormat.isAudio {
                    infoChip(model.settings.linkFormat == .wav
                             ? "\(model.settings.sampleRate == 44100 ? "44.1" : "48") kHz wav"
                             : "\(model.settings.mp3Bitrate) kbps mp3")
                } else {
                    JMenu(width: 230) {
                        infoChip("up to \(qualityName)", chevron: true)
                    } content: {
                        JMenuHeader(text: "video quality")
                        ForEach(Self.qualities.indices, id: \.self) { i in
                            let q = Self.qualities[i]
                            JMenuItem(title: q.name, systemImage: "film", checked: model.settings.videoMaxHeight == q.height) {
                                model.settings.videoMaxHeight = q.height
                            }
                        }
                    }
                }
                JMenu(width: 270) {
                    infoChip(model.settings.cookieBrowser == .off ? "not signed in" : "signed in via \(model.settings.cookieBrowser.title)", chevron: true)
                } content: {
                    JMenuHeader(text: "use the sign-in from")
                    ForEach(CookieBrowser.allCases) { b in
                        JMenuItem(title: b.title, systemImage: b == .off ? "person.crop.circle.badge.xmark" : "person.crop.circle",
                                  checked: model.settings.cookieBrowser == b) {
                            model.settings.cookieBrowser = b
                        }
                    }
                    Text("Some Instagram posts and some YouTube videos need you to be signed in.")
                        .font(.system(size: 11)).foregroundStyle(J.ink3).padding(8).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }

            HStack(spacing: 6) {
                ToggleChip(title: model.linkPartOnly ? "part" : "whole video", systemImage: "scissors", offImage: "film",
                           on: $model.linkPartOnly)
                    .help(model.linkPartOnly ? "Only the part between the two times is downloaded" : "Tap to download only a part")
                if model.linkPartOnly {
                    timeField("from", $model.linkFrom, placeholder: "0:42")
                    Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold)).foregroundStyle(J.ink3)
                    timeField("to", $model.linkTo, placeholder: "0:58")
                        .transition(.opacity)
                }
                Spacer()
            }
            .animation(J.spring, value: model.linkPartOnly)
            .disabled(working)

            HStack {
                statusText
                Spacer()
                ConvertButton(working: working, progress: progress,
                              enabled: (site != nil && link.tools.ready) || working) {
                    Task { await model.convertLink() }
                }
            }
        }
        .glassCard()
    }

    private static let qualities: [(height: Int, name: String)] = [(720, "720p"), (1080, "1080p"), (2160, "4K"), (0, "best available")]

    private func timeField(_ label: String, _ text: Binding<String>, placeholder: String) -> some View {
        let valid = text.wrappedValue.isEmpty || LinkConverter.parseTime(text.wrappedValue) != nil
        return HStack(spacing: 5) {
            Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(J.ink3)
                .lineLimit(1).fixedSize()
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .frame(width: 50)
        }
        .padding(.horizontal, 9).frame(height: 28)
        .fixedSize()
        .background(Squircle(J.rSM).fill(J.paper))
        .overlay(Squircle(J.rSM).strokeBorder(valid ? J.hairline : J.red, lineWidth: valid ? 1 : 1.5))
    }

    private var qualityName: String {
        switch model.settings.videoMaxHeight { case 720: return "720p"; case 1080: return "1080p"; case 2160: return "4K"; default: return "best" }
    }

    private var siteIcon: String {
        switch site { case .youtube: return "play.rectangle"; case .instagram: return "camera"; case nil: return "link" }
    }

    private var progress: Double? {
        if case .working(let p, _) = link.state { return p }
        return nil
    }

    @ViewBuilder private var statusText: some View {
        switch link.state {
        case .idle:
            VStack(alignment: .leading, spacing: 2) {
                Text(site == .youtube ? "YouTube link" : site == .instagram ? "Instagram link" : "ready")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(J.ink)
                Text("saves to \(FileStore.displayPath(model.settings.folder(for: model.settings.linkFormat)))")
                    .font(.system(size: 11)).foregroundStyle(J.ink3)
            }
        case .working(let p, let stage):
            VStack(alignment: .leading, spacing: 2) {
                Text(stage).font(.system(size: 13, weight: .semibold)).foregroundStyle(J.ink)
                Text(p.map { "\(Int($0 * 100))%" } ?? "tap ■ to cancel")
                    .font(.system(size: 11).monospacedDigit()).foregroundStyle(J.ink3)
            }
        case .done:
            Label("done", systemImage: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(J.sageDark)
        case .failed(let why):
            Text(why).font(.system(size: 11.5, weight: .medium)).foregroundStyle(J.redDark)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func infoChip(_ text: String, chevron: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(text).lineLimit(1)
            if chevron { Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)) }
        }
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(J.sageDark)
        .padding(.horizontal, 10).frame(height: 26)
        .background(Capsule().fill(J.sagePale))
    }

    // MARK: result

    @ViewBuilder private var resultCard: some View {
        if case .done(let url) = link.state {
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    Image(systemName: model.settings.linkFormat.isAudio ? "waveform" : "play.rectangle.fill")
                        .font(.system(size: 18)).foregroundStyle(J.sage)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(url.lastPathComponent).font(.system(size: 13.5, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                        Text(meta(url)).font(.system(size: 11.5).monospacedDigit()).foregroundStyle(J.ink2).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Button { FileStore.revealInFinder(url) } label: { Pill(text: "saved", systemImage: "checkmark") }
                        .buttonStyle(PressStyle()).help("Show in Finder")
                    if model.lastCopied {
                        Pill(text: "copied", systemImage: "checkmark")
                    } else {
                        Button { if let item = model.lastSaved { model.lastCopied = model.copy(item) } } label: {
                            Pill(text: "copy", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .glassCard(radius: J.rLG, padding: 12)
                .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
                if ["wav", "mp3"].contains(url.pathExtension.lowercased()) {
                    Button { Task { await model.trimAsSample(url) } } label: {
                        Label("trim it into a sample", systemImage: "scissors")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(J.sageDark)
                            .padding(.horizontal, 14).frame(height: 30)
                            .background(Capsule().fill(J.paper))
                            .overlay(Capsule().strokeBorder(J.sageSoft))
                    }
                    .buttonStyle(PressStyle())
                }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func meta(_ url: URL) -> String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? ""
        let dur = model.lastSaved.map { formatDuration($0.duration) } ?? ""
        return [dur, url.pathExtension.uppercased(), size].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: clipboard

    private func paste() {
        if let s = NSPasteboard.general.string(forType: .string) { model.linkText = s.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    /// If you just copied a share link, it's already filled in.
    private func prefillFromClipboard() {
        guard model.linkText.isEmpty, let s = NSPasteboard.general.string(forType: .string),
              LinkConverter.site(of: s) != nil else { return }
        model.linkText = s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct FormatPicker: View {
    @Binding var format: LinkFormat
    let disabled: Bool
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(LinkFormat.allCases) { f in
                Button { withAnimation(J.spring) { format = f } } label: {
                    VStack(spacing: 0) {
                        Text(f.rawValue).font(.system(size: 13, weight: .semibold))
                        Text(f.kindLabel).font(.system(size: 9.5, weight: .medium)).foregroundStyle(J.ink3)
                    }
                    .foregroundStyle(format == f ? J.ink : J.ink2)
                    .frame(maxWidth: .infinity).frame(height: 38)
                    .background {
                        if format == f {
                            Squircle(J.rSM - 2).fill(J.paper)
                                .shadow(color: J.ink.opacity(0.10), radius: 2, y: 1)
                                .overlay(Squircle(J.rSM - 2).strokeBorder(f.isAudio ? J.sageSoft : J.redSoft))
                                .matchedGeometryEffect(id: "fmt", in: ns)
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
    }
}

/// Pastel-red round button with a download arrow; becomes a stop square with a sage progress ring.
struct ConvertButton: View {
    let working: Bool
    let progress: Double?
    let enabled: Bool
    let action: () -> Void
    @State private var spin = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(J.paper)
                    .overlay(Circle().strokeBorder(J.hairline))
                    .shadow(color: J.ink.opacity(0.10), radius: 10, y: 5)
                if working {
                    Circle().stroke(J.sageSoft, lineWidth: 3).padding(3)
                    Circle()
                        .trim(from: 0, to: progress.map { CGFloat(max(0.03, $0)) } ?? 0.25)
                        .stroke(J.sageDark, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(progress == nil ? (spin ? 360 : 0) : -90))
                        .animation(progress == nil ? .linear(duration: 1).repeatForever(autoreverses: false) : .easeOut(duration: 0.2), value: spin)
                        .animation(.easeOut(duration: 0.2), value: progress)
                        .padding(3)
                    Squircle(7).fill(J.redDark).frame(width: 22, height: 22)
                } else {
                    Circle()
                        .fill(RadialGradient(colors: [Color(hex: 0xF2C3C0), J.red, Color(hex: 0xDD918E)],
                                             center: UnitPoint(x: 0.35, y: 0.3), startRadius: 2, endRadius: 34))
                        .frame(width: 50, height: 50)
                        .shadow(color: J.red.opacity(0.45), radius: 5, y: 2)
                    Image(systemName: "arrow.down").font(.system(size: 19, weight: .bold)).foregroundStyle(J.paper)
                }
            }
            .frame(width: 66, height: 66)
            .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.92))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .onAppear { spin = true }
        .help(working ? "Cancel" : "Convert")
    }
}

/// Shown until yt-dlp and ffmpeg are found.
struct ToolsSetupCard: View {
    @ObservedObject var link: LinkConverter
    @State private var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "shippingbox").foregroundStyle(J.redDark)
                Text("one-time setup").font(.system(size: 13, weight: .semibold))
            }
            Text("Link mode uses two free, open-source tools, **yt-dlp** and **ffmpeg**. They run on your Mac only.")
                .font(.system(size: 12)).foregroundStyle(J.ink2).fixedSize(horizontal: false, vertical: true)

            if link.tools.brew != nil {
                Button { Task { await link.installWithBrew() } } label: {
                    Text(link.setupBusy ? "installing…" : "install with Homebrew")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(J.paper)
                        .frame(maxWidth: .infinity).frame(height: 34)
                        .background(Capsule().fill(J.sageDark))
                }
                .buttonStyle(PressStyle(scale: 0.97))
                .disabled(link.setupBusy)
            } else {
                step("1", "Install Homebrew: paste this into Terminal, press Return and follow along.", LinkConverter.homebrewInstallCommand)
                step("2", "Then install the tools:", LinkConverter.toolsInstallCommand)
                HStack {
                    Button("open Terminal") {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app"))
                    }
                    Spacer()
                    Button("check again") { Task { await link.detectTools() } }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(J.sageDark)
            }
            if !link.setupLog.isEmpty {
                Text(link.setupLog).font(.system(size: 11).monospaced()).foregroundStyle(J.ink3).lineLimit(2)
            }
        }
        .padding(14)
        .background(Squircle(J.rLG).fill(J.redPale.opacity(0.55)))
        .overlay(Squircle(J.rLG).strokeBorder(J.redSoft))
    }

    private func step(_ n: String, _ text: String, _ command: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(n). \(text)").font(.system(size: 12)).foregroundStyle(J.ink2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Text(command).font(.system(size: 10.5).monospaced()).foregroundStyle(J.ink).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(command, forType: .string)
                    copied = command
                } label: {
                    Image(systemName: copied == command ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .semibold)).foregroundStyle(J.sageDark)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10).frame(height: 30)
            .background(Squircle(J.rSM).fill(J.paper))
            .overlay(Squircle(J.rSM).strokeBorder(J.hairline))
        }
    }
}
