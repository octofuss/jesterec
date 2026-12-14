import AppKit
import SwiftUI

/// A small floating 3-2-1 before a screen recording starts. It closes before recording begins,
/// so it never appears in the video.
@MainActor
enum Countdown {
    static func run(seconds: Int) async -> Bool {
        guard seconds > 0, let screen = NSScreen.main else { return true }
        let model = CountdownModel(value: seconds)
        let size = CGSize(width: 150, height: 150)
        let panel = NSPanel(contentRect: CGRect(x: screen.frame.midX - size.width / 2, y: screen.frame.midY - size.height / 2,
                                                width: size.width, height: size.height),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: CountdownView(model: model))
        panel.orderFrontRegardless()
        for n in stride(from: seconds, to: 0, by: -1) {
            model.value = n
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        panel.orderOut(nil)
        try? await Task.sleep(nanoseconds: 120_000_000) // let it disappear before capture starts
        return true
    }
}

@MainActor
final class CountdownModel: ObservableObject {
    @Published var value: Int
    init(value: Int) { self.value = value }
}

private struct CountdownView: View {
    @ObservedObject var model: CountdownModel
    var body: some View {
        ZStack {
            Squircle(38).fill(.ultraThinMaterial)
            Squircle(38).fill(J.paper.opacity(0.75))
            Squircle(38).strokeBorder(J.paper, lineWidth: 1)
            Text("\(model.value)")
                .font(J.mark(84))
                .foregroundStyle(J.redDark)
                .contentTransition(.numericText(countsDown: true))
                .animation(J.spring, value: model.value)
        }
        .shadow(color: J.ink.opacity(0.18), radius: 24, y: 10)
        .padding(10)
    }
}
