import SwiftUI

@main
struct JesterecApp: App {
    @StateObject private var model: AppModel

    init() {
        J.registerFonts()
        _model = StateObject(wrappedValue: AppModel())
    }

    var body: some Scene {
        MenuBarExtra {
            MainView()
                .environmentObject(model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

/// The menu-bar icon. While recording it shows a dot and the running time.
struct MenuBarLabel: View {
    @ObservedObject var model: AppModel
    var body: some View {
        if model.isRecording {
            HStack(spacing: 4) {
                Image(systemName: "record.circle.fill")
                Text(formatDuration(model.elapsed).dropLast(3)) // m:ss
                    .monospacedDigit()
            }
        } else if model.phase == .countdown || model.phase == .preparing {
            Image(systemName: "record.circle")
        } else {
            Image("MenuBarIcon") // a j with sparkles; macOS tints it to match the menu bar
        }
    }
}
