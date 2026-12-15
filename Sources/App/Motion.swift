import AppKit
import SwiftUI

// Motion in Dayslats is short and always says something: where the choice
// went, what just changed, how far along the countdown is. Nothing loops and
// nothing moves on its own.

enum Motion {
    /// True when things should simply change: Reduce Motion is on, or the
    /// window is being pictured and must not be caught half way.
    static var still: Bool {
        Snapshot.path != nil || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// False while the window is being pictured. It cannot be seen then, and
    /// the pointer may be anywhere over it: a row lit up under it would show
    /// in the picture.
    static let pointerCounts = Snapshot.path == nil

    /// A control answering: a choice moving, a tick appearing.
    static var quick: Animation? { still ? nil : .snappy(duration: 0.22) }
    /// The layout settling: rows changing places, a panel opening.
    static var settle: Animation? { still ? nil : .snappy(duration: 0.32) }
    /// A card's slats filling up to today when the card comes on show.
    static var sweep: Animation? { still ? nil : .smooth(duration: 0.7).delay(0.1) }
    /// A button giving under the click. Its scale is held at 1 when `still`.
    static let press = Animation.snappy(duration: 0.16)
    /// A fill fading in under the pointer. No movement, so it always runs.
    static let hover = Animation.easeOut(duration: 0.12)
}

/// A button that gives a little under the click.
struct Springy: ButtonStyle {
    var scale: CGFloat = 0.96
    /// How far a disabled button is dimmed.
    var disabled = 0.4

    func makeBody(configuration: Configuration) -> some View {
        Pressed(configuration: configuration, scale: scale, disabled: disabled)
    }

    private struct Pressed: View {
        let configuration: Configuration
        let scale: CGFloat
        let disabled: Double
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .opacity(enabled ? 1 : disabled)
                // Only the give is animated here. What the click changes
                // inside the label keeps its own timing.
                .animation(Motion.press) {
                    $0.scaleEffect(configuration.isPressed && !Motion.still ? scale : 1)
                }
        }
    }
}

/// The grey ground under a quiet control, a step darker under the pointer.
private struct Ground<S: Shape>: ViewModifier {
    let shape: S
    let rest: Double
    let lift: Double
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let hovered = State(initialValue: false)
    @Environment(\.isEnabled) private var enabled

    init(shape: S, rest: Double, lift: Double) {
        self.shape = shape
        self.rest = rest
        self.lift = lift
    }

    func body(content: Content) -> some View {
        // Never lighter under the pointer than at rest, as for a button
        // held down while its popover is up.
        let fill = hovered.wrappedValue && enabled ? max(rest, lift) : rest
        return content
            .background(shape.fill(Color.primary.opacity(fill)).animation(Motion.hover, value: fill))
            .onHover { hovered.wrappedValue = $0 && Motion.pointerCounts }
    }
}

extension View {
    func ground<S: Shape>(_ shape: S, rest: Double = 0.06, lift: Double = 0.105) -> some View {
        modifier(Ground(shape: shape, rest: rest, lift: lift))
    }
}

/// Leans a card a few degrees towards the pointer, as if it were a real card
/// pressed at that spot, and lets it fall back when the pointer leaves.
struct Tilt: ViewModifier {
    let size: CGSize
    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// Where the pointer is, from -1 to 1 across and down. Zero at rest.
    private let lean = State(initialValue: CGSize.zero)

    private static let degrees = 4.0

    init(size: CGSize) { self.size = size }

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(
                .degrees(-lean.wrappedValue.height * Self.degrees), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
            .rotation3DEffect(
                .degrees(lean.wrappedValue.width * Self.degrees), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let point):
                    guard !Motion.still else {
                        lean.wrappedValue = .zero
                        return
                    }
                    let towards = CGSize(
                        width: min(1, max(-1, point.x / size.width * 2 - 1)),
                        height: min(1, max(-1, point.y / size.height * 2 - 1)))
                    withAnimation(.interactiveSpring(response: 0.25, dampingFraction: 0.8)) {
                        lean.wrappedValue = towards
                    }
                case .ended:
                    withAnimation(Motion.still ? nil : .snappy(duration: 0.45)) { lean.wrappedValue = .zero }
                }
            }
    }
}

/// Lets new content arrive from one side: a calendar's month from the side
/// the user stepped towards. `direction` is 1 for forwards, -1 for back.
private struct Arrive<Trigger: Equatable>: ViewModifier {
    let trigger: Trigger
    let direction: Int
    /// An offset is not mirrored right to left, where forwards is to the left.
    @Environment(\.layoutDirection) private var layout

    func body(content: Content) -> some View {
        if Motion.still {
            content
        } else {
            let side = Double(direction) * (layout == .rightToLeft ? -1 : 1)
            content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, away in
                view.offset(x: away * 14 * side).opacity(1 - away)
            } keyframes: { _ in
                MoveKeyframe(1.0)
                CubicKeyframe(0.0, duration: 0.24)
            }
        }
    }
}

extension View {
    func arrives<Trigger: Equatable>(on trigger: Trigger, from direction: Int) -> some View {
        modifier(Arrive(trigger: trigger, direction: direction))
    }
}

/// Tells its content whether the pointer is over it. The content animates
/// what it changes, with `Motion.hover`, so nothing else is caught up in it.
struct Hovering<Content: View>: View {
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let hovered = State(initialValue: false)
    private let content: (Bool) -> Content

    init(@ViewBuilder content: @escaping (Bool) -> Content) { self.content = content }

    var body: some View {
        content(hovered.wrappedValue)
            .onHover { hovered.wrappedValue = $0 && Motion.pointerCounts }
    }
}
