import Foundation
import ScreenCaptureKit
import AVFoundation
import AppKit

/// What can be captured right now: displays, windows, apps with audio, input devices.
struct CaptureCatalog {
    var displays: [SCDisplay] = []
    var windows: [SCWindow] = []
    var apps: [SCRunningApplication] = []
    var ownApp: SCRunningApplication?
    var ownWindows: [SCWindow] = []

    /// Asking for this list is what makes macOS show the Screen & System Audio Recording prompt.
    static func load() async throws -> CaptureCatalog {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        } catch {
            throw Permissions.screenError(error)
        }
        let myBundle = Bundle.main.bundleIdentifier
        let myPID = ProcessInfo.processInfo.processIdentifier
        var c = CaptureCatalog()
        c.displays = content.displays
        c.ownApp = content.applications.first { $0.bundleIdentifier == myBundle || $0.processID == myPID }
        c.ownWindows = content.windows.filter { $0.owningApplication?.processID == myPID }
        c.windows = content.windows
            .filter { w in
                guard let app = w.owningApplication, app.processID != myPID else { return false }
                return w.windowLayer == 0 && w.frame.width >= 80 && w.frame.height >= 60 && w.isOnScreen
            }
            .sorted { ($0.owningApplication?.applicationName ?? "") < ($1.owningApplication?.applicationName ?? "") }
        let withWindows = Set(c.windows.compactMap { $0.owningApplication?.processID })
        c.apps = content.applications
            .filter { $0.processID != myPID && !$0.applicationName.isEmpty && withWindows.contains($0.processID) }
            .sorted { $0.applicationName.localizedCaseInsensitiveCompare($1.applicationName) == .orderedAscending }
        return c
    }

    func display(id: UInt32?) -> SCDisplay? {
        if let id, let d = displays.first(where: { $0.displayID == id }) { return d }
        return displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? displays.first
    }

    static func windowTitle(_ w: SCWindow) -> String {
        let app = w.owningApplication?.applicationName ?? "Window"
        if let t = w.title, !t.isEmpty, t != app { return "\(app) — \(t)" }
        return app
    }
}

struct InputDevice: Identifiable, Hashable {
    let id: String
    let name: String

    static func all() -> [InputDevice] {
        let session = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified)
        return session.devices.map { InputDevice(id: $0.uniqueID, name: $0.localizedName) }
    }
}

enum Permissions {
    static let screenMessage = "jesterec needs Screen & System Audio Recording permission. Turn it on in System Settings › Privacy & Security, then quit and reopen jesterec."
    static let micMessage = "jesterec isn’t allowed to use the microphone. Turn it on in System Settings › Privacy & Security › Microphone."

    /// What macOS itself says about screen & system audio permission for this exact copy of jesterec.
    static var hasScreenAccess: Bool { CGPreflightScreenCaptureAccess() }

    /// Turns a ScreenCaptureKit failure into a message. Only blames the permission when macOS
    /// really says it's missing; otherwise shows macOS's own error so the real cause is visible.
    static func screenError(_ error: Error) -> JError {
        if !hasScreenAccess { return JError(screenMessage) }
        let ns = error as NSError
        let code = ns.domain == "com.apple.ScreenCaptureKit.SCStreamErrorDomain" ? "SCStream \(ns.code)" : "\(ns.domain) \(ns.code)"
        if ns.code == -3801 {   // SCStreamError.userDeclined
            return JError("macOS says permission is on, but it blocked this copy of jesterec (\(code)). Quit jesterec completely and open it again. If that doesn’t help, remove jesterec from the Screen & System Audio Recording list and allow it again.")
        }
        return JError("macOS couldn’t start the capture: \(ns.localizedDescription) (\(code)). Send this message to whoever built jesterec.")
    }

    static func openScreenSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") { NSWorkspace.shared.open(url) }
    }
    static func openMicSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") { NSWorkspace.shared.open(url) }
    }

    static func requestMicrophone() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }
}
