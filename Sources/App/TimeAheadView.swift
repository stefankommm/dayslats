import SwiftUI

// The time ahead: every countdown on one timeline, in place of the studio.
// It answers what one event at a time cannot: how the dates sit against each
// other, and how much room there is before the next one. The drawing is the
// widget's too, and lives in Sources/Shared. Count-ups have no end to put on
// the axis; they are listed under it, each with the milestone it is on the
// way to.

/// Home shares the timeline and horizon controls with the original Time Ahead view.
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
        Snapshot.isolatesPreferences ? tried.wrappedValue : Horizon(rawValue: saved) ?? .weeks
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(model.now.formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                    .font(Face.numeral(32))
                    .contentTransition(.numericText())
                    .accessibilityAddTraits(.isHeader)
                // The same event as the Next up widget: one that ended
                // earlier today gives way to anything still to come.
                if let next = EventStore.nextUp(model.events, at: model.now) {
                    Button {
                        model.select(next.id)
                        model.sidebarFocusRequests += 1
                    } label: {
                        NextPoster(event: next, now: model.now)
                    }
                    .buttonStyle(Springy(scale: 0.99))
                }
                HomeYearBand(events: model.events, now: model.now)
                Divider()
                header
                if AheadLane.count(of: model.events, at: model.now) == 0 {
                    nothingAhead
                } else {
                    timeline
                }
                if !countingUp.isEmpty { countUps }
            }
            .animation(Motion.quick, value: horizon)
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var timeline: some View {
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

    /// The events that count up, longest running first, as the sidebar has them.
    private var countingUp: [CountdownEvent] { model.sortedEvents.filter(\.isCountUp) }

    /// Under the timeline: what is counting up, and the milestone each is
    /// on the way to, which is the one thing about it that lies ahead.
    private var countUps: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Counting up")
                .font(Face.title(20))
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10, alignment: .leading)], spacing: 8) {
                ForEach(countingUp) { event in
                    Button {
                        model.select(event.id)
                        model.sidebarFocusRequests += 1
                    } label: {
                        CountUpChip(event: event, now: model.now)
                    }
                    .buttonStyle(Springy(scale: 0.97))
                    .help("Open \(event.displayTitle)")
                }
            }
        }
        .padding(.top, 4)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Ahead")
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
            if !Snapshot.isolatesPreferences { saved = option.rawValue }
        }
    }

    /// No countdown is still to come: the list holds only finished ones and
    /// count-ups, and the timeline has nothing to draw.
    private var nothingAhead: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nothing ahead")
                .font(Face.title(13))
            Text("No countdown is still to come. Add one, or set a finished one to repeat, and it shows here.")
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }
}

/// One count-up under the timeline: its tile, its name, the days since, and
/// the milestone it is on the way to.
private struct CountUpChip: View {
    let event: CountdownEvent
    let now: Date

    var body: some View {
        let climb = event.climb(at: now)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Hovering { hovered in
            HStack(spacing: 10) {
                Image(systemName: event.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(event.onSurface)
                    .frame(width: 28, height: 28)
                    .background(event.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .hairline(RoundedRectangle(cornerRadius: 7, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.displayTitle)
                        .font(Face.title(12.5))
                        .lineLimit(1)
                    Text(digits: climb.reached.map { String(localized: "\($0.label) today") }
                        ?? String(localized: "Next: \(climb.next.label) on \(CountdownEvent.shortDay(climb.next.date, at: now, weekday: false))"), size: 10.5)
                        .font(Face.text(10.5))
                        .foregroundStyle(Color.quiet)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                HStack(alignment: .center, spacing: 2) {
                    Text(climb.days.formatted(.number.grouping(.never)))
                        .font(Face.numeral(22))
                        .contentTransition(.numericText())
                        .padding(.bottom, -5)
                    Text("d")
                        .font(Face.text(10.5))
                        .foregroundStyle(Color.quiet)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            // Not in a picture: the pointer may be resting where the unseen
            // window is.
            .background(shape.fill(Color.primary.opacity(hovered && Snapshot.path == nil ? 0.07 : 0.04)))
            .contentShape(shape)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(event.spoken(at: now))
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
                        Text("Home")
                            .font(Face.title(13))
                            .lineLimit(1)
                        Text(digits: Counted.text("ahead.countdowns", count, one: "%lld countdown", other: "%lld countdowns"), size: 10.5)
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
        .accessibilityLabel("Home, every countdown on one timeline")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct NextPoster: View {
    let event: CountdownEvent
    let now: Date

    var body: some View {
        let h = event.headline(at: now)
        // As the cards show it: never all gone while a day is left.
        let progress = event.shownProgress(at: now)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 10) {
            HStack {
                Text("NEXT UP").tracking(1.3)
                Spacer()
                Text(progress.formatted(.percent.precision(.fractionLength(0))))
                    .font(Face.numeral(16))
                    .contentTransition(.numericText())
                    .animation(Motion.quick, value: progress)
                Image(systemName: event.symbol)
            }
            .font(Face.title(12))
            Rectangle().frame(height: 1).opacity(0.2)
            HStack(alignment: .center, spacing: 10) {
                Text(h.value)
                    .font(Face.numeral(h.isWord ? 72 : 102))
                    // DIN's figures have deep space below them; a word
                    // such as Today sits on its line as it is.
                    .padding(.bottom, h.isWord ? 0 : -20)
                    .contentTransition(.numericText())
                    .animation(Motion.quick, value: h.value)
                Text(h.unit.uppercased()).font(Face.title(12))
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(event.displayTitle).font(Face.title(28)).lineLimit(2)
                    Text(digits: event.end.formatted(.dateTime.weekday(.wide).day().month(.wide).year()), size: 14)
                        .font(Face.text(14))
                }
                .multilineTextAlignment(.trailing)
            }
            .lineLimit(1).minimumScaleFactor(0.65)
            HStack(spacing: 2) {
                ForEach(0..<32, id: \.self) { i in
                    Rectangle().opacity(Double(i) + 0.5 <= progress * 32 ? 1 : 0.22)
                }
            }
            .frame(height: 19)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .foregroundStyle(event.onSurface)
        .background(event.surface, in: shape)
        .hairline(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next up, \(event.spoken(at: now))")
    }
}
