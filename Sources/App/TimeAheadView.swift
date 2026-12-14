import SwiftUI

// The time ahead: every countdown on one timeline, in place of the studio.
// It answers what one event at a time cannot: how the dates sit against each
// other, and how much room there is before the next one. The drawing is the
// widget's too, and lives in Sources/Shared.

/// The main pane while Time ahead is chosen in the sidebar.
struct TimeAheadView: View {
    @EnvironmentObject private var model: AppModel
    /// The horizon last chosen. The one thing this view keeps.
    @AppStorage("timeAheadHorizon") private var saved = Horizon.weeks.rawValue
    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// The same, for this window alone: demo events leave no settings behind.
    private let tried = State(initialValue: Snapshot.aheadHorizon ?? .weeks)
    /// The solid ground of the chosen horizon.
    @Namespace private var choice

    private var horizon: Horizon {
        Snapshot.isDemo ? tried.wrappedValue : Horizon(rawValue: saved) ?? .weeks
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if AheadLane.count(of: model.events, at: model.now) == 0 {
                    nothingAhead
                } else {
                    TimeAheadChart(events: model.events, now: model.now, horizon: horizon) { event, lane in
                        Button {
                            model.select(event.id)
                            model.sidebarFocusRequests += 1
                        } label: {
                            Hovering { hovered in
                                // Not in a picture: the pointer may be
                                // resting where the unseen window is.
                                lane
                                    .background(
                                        Color.primary.opacity(hovered && Snapshot.path == nil ? 0.05 : 0)
                                            .padding(.vertical, 2)
                                            .animation(Motion.hover, value: hovered))
                                    .contentShape(Rectangle())
                            }
                        }
                        .buttonStyle(Springy(scale: 1))
                        .help("Open \(event.displayTitle)")
                        .accessibilityLabel(lane.spoken)
                        .accessibilityHint("Opens the event")
                    }
                    // A new horizon is a new drawing: it takes the old one's place.
                    .id(horizon)
                    .transition(.opacity)
                }
            }
            .animation(Motion.quick, value: horizon)
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            TimeAheadGlyph(side: 38)
                .accessibilityHidden(true)
            Text("The time ahead")
                .font(Face.title(24))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(Horizon.allCases) { option in
                    Chip(label: option.label, selected: horizon == option, slide: choice) { choose(option) }
                }
            }
            .arrowChoice(
                count: Horizon.allCases.count, index: Horizon.allCases.firstIndex(of: horizon)
            ) { choose(Horizon.allCases[$0]) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("How far ahead")
        }
        .frame(height: 38)
    }

    private func choose(_ option: Horizon) {
        withAnimation(Motion.quick) {
            tried.wrappedValue = option
            if !Snapshot.isDemo { saved = option.rawValue }
        }
    }

    /// Every event has finished: the list still holds them, the timeline has none.
    private var nothingAhead: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nothing ahead")
                .font(Face.title(13))
            Text("Every countdown has finished. Add an event, or set one to repeat, and it shows here.")
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }
}

/// Three short rows of slats, stepped like the lanes of the timeline, on a
/// tile of the window's own ink: the overview belongs to no one event's colour.
struct TimeAheadGlyph: View {
    let side: CGFloat

    private static let rows: [(from: Int, count: Int)] = [(0, 3), (0, 5), (2, 4)]

    var body: some View {
        let slat = side / 12
        VStack(alignment: .leading, spacing: slat) {
            ForEach(0..<Self.rows.count, id: \.self) { index in
                let row = Self.rows[index]
                HStack(spacing: slat * 0.6) {
                    ForEach(0..<6, id: \.self) { column in
                        Rectangle()
                            .frame(width: slat, height: slat * 2)
                            .opacity(column >= row.from && column < row.from + row.count ? 1 : 0)
                    }
                }
            }
        }
        .foregroundStyle(Color(nsColor: .windowBackgroundColor))
        .frame(width: side, height: side)
        .background(Color.primary)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.27, style: .continuous))
    }
}

/// The sidebar's first entry, above the events: opens the timeline in the
/// main pane. Drawn as an event's row is, so the selection slides to it.
struct TimeAheadRow: View {
    @EnvironmentObject private var model: AppModel
    /// How many events are still to come.
    let count: Int
    let holdsKeys: Bool
    let marker: Namespace.ID
    /// Called on a click, to hand the arrow keys to the list.
    let clicked: () -> Void

    /// For scrolling the list to this row.
    static let id = "timeAhead"

    var body: some View {
        let selected = model.showsTimeAhead
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button {
            model.showTimeAhead()
            clicked()
        } label: {
            Hovering { hovered in
                HStack(spacing: 10) {
                    TimeAheadGlyph(side: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Time ahead")
                            .font(Face.title(13))
                            .lineLimit(1)
                        Text(Counted.text("ahead.countdowns", count, one: "%lld countdown", other: "%lld countdowns"))
                            .font(Face.text(10.5))
                            .foregroundStyle(Color.quiet)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                }
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46)
                .background {
                    if selected {
                        shape.fill(holdsKeys ? Color.accentColor.opacity(0.24) : Color.primary.opacity(0.09))
                            .animation(Motion.hover, value: holdsKeys)
                            .matchedGeometryEffect(id: "selection", in: marker)
                    }
                }
                .background(
                    shape.fill(Color.primary.opacity(hovered && !selected ? 0.045 : 0))
                        .animation(Motion.hover, value: hovered))
                .contrastEdge(shape, shown: selected)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(Springy(scale: 0.985))
        .help("Every countdown on one timeline (⌘T)")
        .accessibilityLabel("Time ahead, every countdown on one timeline")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
