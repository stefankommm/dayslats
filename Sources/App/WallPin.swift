import SwiftUI

/// Pin to the Wall, in a row's menu: a tick beside it while the event is
/// pinned. Pinned events take the Wall widget's first cards, in the order
/// they were pinned; the rest of the Wall fills itself.
struct WallPin: View {
    @EnvironmentObject private var model: AppModel
    let event: CountdownEvent

    var body: some View {
        Toggle("Pin to the Wall", isOn: Binding(
            get: { event.pinOrder != nil },
            set: { model.setPinned($0, for: event.id) }
        ))
    }
}

/// The same choice beside the event's name in the window, drawn like the
/// delete button next to it: the outline of a pin, filled in while pinned.
struct PinButton: View {
    @EnvironmentObject private var model: AppModel
    let event: CountdownEvent

    var body: some View {
        let pinned = event.pinOrder != nil
        Button {
            model.setPinned(!pinned, for: event.id)
        } label: {
            Hovering { hovered in
                Image(systemName: pinned ? "pin.fill" : "pin")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(pinned || hovered ? Color.primary : Color.quiet)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(hovered && Snapshot.path == nil ? 0.07 : 0)))
                    .contentShape(Rectangle())
                    .animation(Motion.hover, value: hovered)
            }
        }
        .buttonStyle(Springy(scale: 0.9))
        .help(pinned ? "Unpin from the Wall" : "Pin to the Wall: it shows first on the Wall widget")
        .accessibilityLabel("Pin to the Wall")
        .accessibilityValue(pinned ? Text("Pinned") : Text("Not pinned"))
    }
}

/// The small pin in a sidebar row, before the date, for a pinned event.
struct PinMark: View {
    var body: some View {
        Image(systemName: "pin.fill")
            .font(.system(size: 8, weight: .bold))
            .accessibilityHidden(true)
    }
}
