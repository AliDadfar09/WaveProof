import Observation
import SwiftUI

/// Feeds a scroll container's offset to the transport dock, so the dock
/// minimizes while the content scrolls down and expands again on scroll up.
@Observable
final class DockScroll {
    static let shared = DockScroll()

    /// True while the content is moving down: the dock shows its compact form.
    var minimized = false
    @ObservationIgnored private var last: CGFloat = 0
    @ObservationIgnored private var travel: CGFloat = 0

    func update(_ y: CGFloat) {
        let delta = y - last
        last = y
        // At the top, always expanded.
        guard y > Space.xxl else {
            travel = 0
            minimized = false
            return
        }
        travel = delta.sign == travel.sign ? travel + delta : delta
        if travel > 28 {
            minimized = true
        } else if travel < -28 {
            minimized = false
        }
    }
}

extension View {
    /// Lets the transport dock minimize while this scroll container moves down.
    func dockScrollTracking() -> some View {
        onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentOffset.y
        } action: { _, y in
            DockScroll.shared.update(y)
        }
    }
}

/// A round icon button that lives inside the dock.
struct DockIconButton: View {
    let symbol: String
    let help: String
    var tint: Color?
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(tint ?? .secondary)
                .frame(width: 44, height: 44)
                .background {
                    Circle().fill(.primary.opacity(hovered ? 0.09 : 0))
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(help)
        .accessibilityLabel(help)
        .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: hovered)
    }
}

/// The Liquid Glass navigation capsule: a lens springs between tabs, and a
/// drag scrubs it across the bar before it snaps to the nearest one.
struct GlassTabBar: View {
    @Binding var selection: SidebarPage
    var minimized = false

    private let tabs = SidebarPage.allCases
    @State private var width: CGFloat = 0
    @State private var drive: CGFloat?
    @State private var start: CGFloat?
    @State private var stretch: CGFloat = 1
    @State private var lifted = false
    @State private var hovered: SidebarPage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var index: CGFloat { CGFloat(tabs.firstIndex(of: selection) ?? 0) }
    private var lensIndex: CGFloat { drive ?? index }
    private var tabWidth: CGFloat { tabs.isEmpty ? 0 : width / CGFloat(tabs.count) }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                tabButton(tab)
            }
        }
        .frame(height: minimized ? 38 : 54)
        .background(alignment: .leading) { lens }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { new in
            width = new
        }
        .contentShape(Capsule())
        .gesture(scrub)
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.76), value: minimized)
    }

    /// The liquid lens: it stretches along its travel and settles with a
    /// small overshoot, and lifts slightly while dragged.
    private var lens: some View {
        Capsule()
            .fill(.primary.opacity(drive == nil ? 0.10 : 0.14))
            .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1))
            .frame(width: max(0, tabWidth - Space.sm), height: minimized ? 34 : 48)
            .scaleEffect(x: stretch, y: lifted ? 1.06 : 1)
            .padding(.leading, lensIndex * tabWidth + Space.xs)
            .opacity(minimized ? 0 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.74), value: lensIndex)
            .animation(reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.70), value: minimized)
    }

    private func tabButton(_ tab: SidebarPage) -> some View {
        let active = selection == tab
        let hot = hovered == tab
        return Button {
            if minimized {
                DockScroll.shared.minimized = false
            } else {
                selection = tab
            }
        } label: {
            ZStack {
                // The whole tab is the target, not just the glyph.
                Rectangle().fill(.clear)
                VStack(spacing: 2) {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 18, weight: .medium))
                        .frame(width: 32, height: 32)
                        .background {
                            Circle()
                                .fill(.primary.opacity(active ? 0 : (hot ? 0.09 : 0)))
                                .overlay {
                                    Circle().strokeBorder(
                                        .white.opacity(hot && !active ? 0.25 : 0), lineWidth: 1
                                    )
                                }
                        }
                    if !minimized {
                        Text(tab.title)
                            .font(.system(size: 11, weight: .semibold))
                            .transition(.opacity)
                    }
                }
                .foregroundStyle(active ? Palette.signal : Color.secondary)
                .scaleEffect(hot && !reduceMotion ? 1.04 : 1)
                .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: hot)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside {
                hovered = tab
            } else if hovered == tab {
                hovered = nil
            }
        }
        .help(tab.title)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var scrub: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard tabWidth > 0 else { return }
                if start == nil {
                    start = index
                    lifted = true
                }
                let maxIndex = CGFloat(tabs.count - 1)
                let delta = value.translation.width / tabWidth
                let next = min(max((start ?? 0) + delta, 0), maxIndex)
                drive = next
                let fraction = next - next.rounded(.down)
                stretch = 1 + 0.28 * sin(.pi * fraction)
            }
            .onEnded { value in
                guard tabWidth > 0 else { return }
                let maxIndex = CGFloat(tabs.count - 1)
                let projected = (start ?? index) + value.predictedEndTranslation.width / tabWidth
                let target = min(max(projected.rounded(), 0), maxIndex)
                selection = tabs[Int(target)]
                withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.72)) {
                    drive = nil
                    start = nil
                    stretch = 1
                    lifted = false
                }
            }
    }
}
