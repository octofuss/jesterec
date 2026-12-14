import SwiftUI

/// jesterec's own dropdown: a squircle popover whose rows turn pastel green on hover.
/// (macOS's built-in menus always use the system accent colour, usually blue, so these replace them.)
struct JMenu<Label: View, Content: View>: View {
    let label: () -> Label
    let content: () -> Content
    let width: CGFloat
    @State private var open = false

    init(width: CGFloat = 300, @ViewBuilder label: @escaping () -> Label, @ViewBuilder content: @escaping () -> Content) {
        self.width = width
        self.label = label
        self.content = content
    }

    var body: some View {
        Button { open.toggle() } label: { label() }
            .buttonStyle(PressStyle(scale: 0.985))
            .popover(isPresented: $open, arrowEdge: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) { content() }
                        .padding(6)
                }
                .frame(width: width)
                .frame(maxHeight: 380)
                .fixedSize(horizontal: false, vertical: true)
                .background(J.paper)
                .environment(\.jmenuClose, JMenuClose { open = false })
            }
    }
}

struct JMenuClose { let action: () -> Void }
private struct JMenuCloseKey: EnvironmentKey { static let defaultValue = JMenuClose(action: {}) }
extension EnvironmentValues {
    var jmenuClose: JMenuClose {
        get { self[JMenuCloseKey.self] }
        set { self[JMenuCloseKey.self] = newValue }
    }
}

/// One row. Hover = pastel green with dark text; a check mark shows the current choice.
struct JMenuItem: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String? = nil
    var checked = false
    var keepOpen = false
    let action: () -> Void
    @Environment(\.jmenuClose) private var close
    @State private var hover = false

    var body: some View {
        Button {
            action()
            if !keepOpen { close.action() }
        } label: {
            HStack(spacing: 9) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(hover ? J.ink : J.sageDark)
                        .frame(width: 26, height: 26)
                        .background(Squircle(J.rXS).fill(hover ? J.paper.opacity(0.7) : J.sagePale))
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(J.ink).lineLimit(1)
                    if let subtitle {
                        Text(subtitle).font(.system(size: 11)).foregroundStyle(J.ink3).lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if checked {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(J.sageDark)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Squircle(J.rSM).fill(hover ? J.sageSoft : (checked ? J.sagePale.opacity(0.6) : Color.clear)))
            .contentShape(Squircle(J.rSM))
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
    }
}

struct JMenuHeader: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold)).tracking(0.7)
            .foregroundStyle(J.ink3)
            .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 3)
    }
}

struct JMenuDivider: View {
    var body: some View { Rectangle().fill(J.hairline).frame(height: 1).padding(.vertical, 4).padding(.horizontal, 8) }
}

/// A row that expands in place to show more choices (used instead of nested submenus).
struct JMenuGroup<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String
    var startOpen = false
    @ViewBuilder var content: () -> Content
    @State private var expanded: Bool? = nil
    @State private var hover = false

    var body: some View {
        let isOpen = expanded ?? startOpen
        VStack(alignment: .leading, spacing: 1) {
            Button { withAnimation(J.spring) { expanded = !isOpen } } label: {
                HStack(spacing: 9) {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(hover ? J.ink : J.sageDark)
                        .frame(width: 26, height: 26)
                        .background(Squircle(J.rXS).fill(hover ? J.paper.opacity(0.7) : J.sagePale))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(J.ink)
                        if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(J.ink3).lineLimit(1) }
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold)).foregroundStyle(J.ink3)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Squircle(J.rSM).fill(hover ? J.sageSoft : Color.clear))
                .contentShape(Squircle(J.rSM))
            }
            .buttonStyle(.plain)
            .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
            if isOpen {
                VStack(alignment: .leading, spacing: 1) { content() }
                    .padding(.leading, 18)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}
