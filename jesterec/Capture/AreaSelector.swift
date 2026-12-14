import AppKit
import SwiftUI

/// Full-screen overlay where you drag a rectangle (like ⌘⇧5). Esc cancels.
/// Returns the chosen screen's display ID and the rectangle in that display's coordinates
/// (points, origin top-left), which is what ScreenCaptureKit's `sourceRect` expects.
@MainActor
final class AreaSelector {
    struct Selection { let displayID: CGDirectDisplayID; let rect: CGRect }

    private var windows: [NSWindow] = []
    private var continuation: CheckedContinuation<Selection?, Never>?
    private var keyMonitor: Any?

    static let shared = AreaSelector()

    func select() async -> Selection? {
        close()
        return await withCheckedContinuation { cont in
            continuation = cont
            for screen in NSScreen.screens {
                let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
                let w = KeyWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                w.level = .screenSaver
                w.isOpaque = false
                w.backgroundColor = .clear
                w.hasShadow = false
                w.ignoresMouseEvents = false
                w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
                w.setFrame(screen.frame, display: true)
                w.contentView = NSHostingView(rootView: AreaOverlay(
                    onDone: { [weak self] rect in self?.finish(Selection(displayID: id, rect: rect)) },
                    onCancel: { [weak self] in self?.finish(nil) }
                ))
                w.makeKeyAndOrderFront(nil)
                windows.append(w)
            }
            NSApp.activate(ignoringOtherApps: true)
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                if e.keyCode == 53 { self?.finish(nil); return nil } // Esc
                return e
            }
        }
    }

    private func finish(_ s: Selection?) {
        let c = continuation
        continuation = nil
        close()
        c?.resume(returning: s)
    }

    private func close() {
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }
}

private final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private struct AreaOverlay: View {
    let onDone: (CGRect) -> Void
    let onCancel: () -> Void
    @State private var start: CGPoint?
    @State private var current: CGPoint?

    private var rect: CGRect? {
        guard let s = start, let c = current else { return nil }
        return CGRect(x: min(s.x, c.x), y: min(s.y, c.y), width: abs(c.x - s.x), height: abs(c.y - s.y))
    }

    var body: some View {
        GeometryReader { _ in
            ZStack(alignment: .topLeading) {
                // dim everything except the selection
                Canvas { ctx, size in
                    var path = Path(CGRect(origin: .zero, size: size))
                    if let r = rect { path.addPath(Squircle(10).path(in: r)) }
                    ctx.fill(path, with: .color(J.ink.opacity(0.32)), style: FillStyle(eoFill: true))
                }
                if let r = rect {
                    Squircle(10)
                        .strokeBorder(J.red, lineWidth: 2)
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                    Text("\(Int(r.width)) × \(Int(r.height))")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(J.paper)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Squircle(J.rXS).fill(J.ink.opacity(0.8)))
                        .offset(x: r.minX, y: max(0, r.minY - 28))
                } else {
                    VStack(spacing: 6) {
                        Text("drag to choose an area")
                            .font(.system(size: 15, weight: .semibold))
                        Text("esc to cancel")
                            .font(.system(size: 12))
                            .opacity(0.7)
                    }
                    .foregroundStyle(J.paper)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Squircle(J.rMD).fill(J.ink.opacity(0.7)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { v in
                        if start == nil { start = v.startLocation }
                        current = v.location
                    }
                    .onEnded { _ in
                        if let r = rect, r.width >= 40, r.height >= 40 { onDone(r) } else { start = nil; current = nil }
                    }
            )
        }
        .ignoresSafeArea()
        .onExitCommand { onCancel() }
    }
}
