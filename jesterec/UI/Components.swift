import SwiftUI

// MARK: wordmark

/// The wordmark: "jesterec" as one word, all lowercase, in the app's serif. Plain type, no effects.
struct Wordmark: View {
    var size: CGFloat = 25
    var color: Color = J.ink

    var body: some View {
        Text("jesterec")
            .font(J.mark(size * 1.2))
            .tracking(-0.2)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel("jesterec")
    }
}

// MARK: record button

struct RecordButton: View {
    let recording: Bool
    let arming: Bool
    let disabled: Bool
    let action: () -> Void
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(J.paper)
                    .overlay(Circle().strokeBorder(J.hairline, lineWidth: 1))
                    .shadow(color: J.ink.opacity(0.10), radius: 12, y: 6)
                    .frame(width: 80, height: 80)
                if recording {
                    Circle()
                        .stroke(J.red.opacity(pulse ? 0 : 0.6), lineWidth: pulse ? 16 : 1)
                        .frame(width: pulse ? 104 : 80, height: pulse ? 104 : 80)
                        .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: pulse)
                }
                Group {
                    if recording || arming {
                        Squircle(9).fill(J.redDark).frame(width: 28, height: 28)
                    } else {
                        Circle()
                            .fill(RadialGradient(colors: [Color(hex: 0xF2C3C0), J.red, Color(hex: 0xDD918E)],
                                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 2, endRadius: 40))
                            .shadow(color: J.red.opacity(0.5), radius: 6, y: 2)
                            .frame(width: 60, height: 60)
                    }
                }
                .opacity(arming ? 0.6 : 1)
                .animation(J.spring, value: recording)
            }
            .frame(width: 104, height: 104)
            .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.93))
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
        .onAppear { pulse = recording }
        .onChange(of: recording) { _, r in pulse = r }
        .accessibilityLabel(recording ? "Stop" : "Record")
    }
}

struct RoundIconButton: View {
    let systemName: String
    var help: String = ""
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(J.sageDark)
                .frame(width: 40, height: 40)
                .background(Circle().fill(J.paper))
                .overlay(Circle().strokeBorder(J.hairline))
                .shadow(color: J.ink.opacity(enabled ? 0.06 : 0), radius: 3, y: 1)
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .help(help)
    }
}

// MARK: waveforms

private func shaped(_ a: Float) -> CGFloat { min(1, CGFloat(pow(abs(Double(a)), 0.6))) }

/// Scrolling live waveform. `peaks` is [min,max,…], newest last.
struct LiveWave: View {
    let peaks: [Float]
    let active: Bool
    var body: some View {
        Canvas { ctx, size in
            let mid = size.height / 2
            ctx.fill(Path(CGRect(x: 0, y: mid - 0.5, width: size.width, height: 1)), with: .color(J.sageSoft))
            let step: CGFloat = 3
            let cols = Int(size.width / step)
            let n = peaks.count / 2
            for i in 0..<min(cols, n) {
                let k = n - 1 - i
                let top = mid - shaped(peaks[k * 2 + 1]) * (mid - 2)
                let bottom = mid + shaped(peaks[k * 2]) * (mid - 2)
                let x = size.width - CGFloat(i + 1) * step
                let fade = max(0.35, 1 - Double(i) / Double(max(1, cols)))
                let color = active ? (i < 2 ? J.sageDark : J.sage.opacity(fade)) : J.sageSoft
                ctx.fill(Path(roundedRect: CGRect(x: x, y: top, width: 2, height: max(1.5, bottom - top)), cornerRadius: 1), with: .color(color))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 84)
        .background(Squircle(J.rTile).fill(J.paper2))
        .overlay(Squircle(J.rTile).strokeBorder(J.hairline))
    }
}

/// Whole-take waveform with draggable in/out handles (pastel red) and a playhead.
struct TrimEditor: View {
    let take: Take
    let playhead: Int?
    let disabled: Bool
    let onChange: (Int, Int) -> Void
    let onCommit: () -> Void
    let onReset: () -> Void
    @State private var dragging: Bool? = nil // true = start handle

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let w = geo.size.width
                let frames = max(1, take.frames)
                let sx = CGFloat(take.start) / CGFloat(frames) * w
                let ex = CGFloat(take.end) / CGFloat(frames) * w
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in
                        let n = take.overview.count / 2
                        guard n > 0 else { return }
                        let mid = size.height / 2
                        let step = size.width / CGFloat(n)
                        for i in 0..<n {
                            let x = CGFloat(i) * step
                            let inside = x + step >= sx && x <= ex
                            let top = mid - shaped(take.overview[i * 2 + 1]) * (mid - 3)
                            let bottom = mid + shaped(take.overview[i * 2]) * (mid - 3)
                            let rect = CGRect(x: x + step * 0.15, y: top, width: max(0.8, step * 0.7), height: max(1.2, bottom - top))
                            ctx.fill(Path(roundedRect: rect, cornerRadius: 0.6), with: .color(inside ? J.sage : J.sageSoft))
                        }
                    }
                    Rectangle().fill(J.redPale.opacity(0.62)).frame(width: max(0, sx))
                    Rectangle().fill(J.redPale.opacity(0.62)).frame(width: max(0, w - ex)).offset(x: ex)
                    handle.offset(x: sx - 9)
                    handle.offset(x: ex - 9)
                    if let ph = playhead {
                        Rectangle().fill(J.ink.opacity(0.55)).frame(width: 1.5)
                            .padding(.vertical, 6)
                            .offset(x: CGFloat(ph) / CGFloat(frames) * w)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            guard !disabled else { return }
                            let f = Int(max(0, min(1, v.location.x / w)) * CGFloat(frames))
                            if dragging == nil { dragging = abs(f - take.start) <= abs(f - take.end) }
                            if dragging == true { onChange(f, take.end) } else { onChange(take.start, f) }
                        }
                        .onEnded { _ in
                            if dragging != nil { onCommit() }
                            dragging = nil
                        }
                )
            }
            .frame(height: 84)
            .background(Squircle(J.rTile).fill(J.paper2))
            .clipShape(Squircle(J.rTile))
            .overlay(Squircle(J.rTile).strokeBorder(J.hairline))

            HStack {
                label("in", take.start)
                Spacer()
                if take.start != take.autoStart || take.end != take.autoEnd {
                    Button(action: onReset) {
                        Label("reset trim", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(J.sageDark)
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
                Spacer()
                label("out", take.end)
            }
            .animation(J.spring, value: take.start != take.autoStart || take.end != take.autoEnd)
        }
    }

    private var handle: some View {
        ZStack {
            Rectangle().fill(J.red).frame(width: 2)
            Squircle(6)
                .fill(J.paper)
                .overlay(Squircle(6).strokeBorder(J.red, lineWidth: 2))
                .frame(width: 12, height: 26)
                .shadow(color: J.ink.opacity(0.08), radius: 2, y: 1)
                .scaleEffect(y: dragging != nil ? 1.12 : 1)
        }
        .frame(width: 18)
        .allowsHitTesting(false)
    }

    private func label(_ word: String, _ frame: Int) -> some View {
        HStack(spacing: 3) {
            Text(word).foregroundStyle(J.redDark).fontWeight(.semibold)
            Text(String(format: "%.2fs", Double(frame) / take.sampleRate)).foregroundStyle(J.ink2)
        }
        .font(.system(size: 11).monospacedDigit())
    }
}

/// Two horizontal level meters for screen recording (system audio / mic).
struct Meters: View {
    let system: Float?
    let mic: Float?
    var body: some View {
        VStack(spacing: 10) {
            if let system { meter("system", system) }
            if let mic { meter("mic", mic) }
            if system == nil && mic == nil {
                Text("video only, no sound")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(J.ink3)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 84)
        .background(Squircle(J.rTile).fill(J.paper2))
        .overlay(Squircle(J.rTile).strokeBorder(J.hairline))
    }

    private func meter(_ name: String, _ v: Float) -> some View {
        HStack(spacing: 10) {
            Text(name).font(.system(size: 11, weight: .semibold)).foregroundStyle(J.ink3).frame(width: 46, alignment: .leading)
            GeometryReader { g in
                let segments = 24
                HStack(spacing: 2) {
                    ForEach(0..<segments, id: \.self) { i in
                        let on = Double(i) / Double(segments) < Double(shaped(v))
                        Squircle(2).fill(on ? (i > segments - 4 ? J.red : J.sage) : J.sageSoft)
                    }
                }
                .frame(width: g.size.width, height: 10)
            }
            .frame(height: 10)
        }
    }
}

// MARK: small pieces

struct StatusChip: View {
    let text: String
    let tone: Tone
    enum Tone { case sage, red, live }
    @State private var blink = false
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(tone == .sage ? J.sage : J.red).frame(width: 6, height: 6)
                .opacity(tone == .live && blink ? 0.3 : 1)
                .animation(tone == .live ? .easeInOut(duration: 0.7).repeatForever() : .default, value: blink)
            Text(text).font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(tone == .sage ? J.sageDark : J.redDark)
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(Capsule().fill(tone == .sage ? J.sagePale : J.redPale))
        .onAppear { blink = true }
    }
}

struct Pill: View {
    let text: String
    var systemImage: String? = nil
    var filled = false
    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 11, weight: .bold)) }
            Text(text).font(.system(size: 12.5, weight: .semibold))
        }
        .foregroundStyle(filled ? J.paper : J.sageDark)
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Capsule().fill(filled ? J.sageDark : J.sagePale))
    }
}

struct Banner: View {
    let text: String
    let isError: Bool
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    let onClose: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(text).font(.system(size: 12, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .underline()
            }
            Button(action: onClose) { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                .buttonStyle(.plain)
                .padding(.top, 2)
        }
        .foregroundStyle(isError ? J.redDark : J.sageDark)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Squircle(J.rMD).fill(isError ? J.redPale : J.sagePale))
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

func formatDuration(_ s: Double) -> String {
    guard s.isFinite, s >= 0 else { return "0:00.00" }
    let m = Int(s) / 60
    let rest = s - Double(m * 60)
    return String(format: "%d:%05.2f", m, rest)
}
