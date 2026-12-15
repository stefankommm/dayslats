import SwiftUI

/// A finished countdown in place of its widget set-up, which it has no more
/// use for: how long it ran and when, drawn in its colour, and under it the
/// ways on from here. Said plainly: a countdown can be to a deadline as well
/// as to a holiday, and the panel does not guess which.
struct FinishedPanel: View {
    @EnvironmentObject private var model: AppModel
    @Binding var event: CountdownEvent
    // Written without the @State attribute: its macro needs full Xcode to compile.
    private let picking = State(initialValue: false)

    private static let labelWidth: CGFloat = 104

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(spacing: 0) {
            record
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 16)

            Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)

            actions
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
        }
        .frame(maxWidth: .infinity)
        .background(Color.primary.opacity(0.045))
        .clipShape(shape)
        .hairline(shape)
    }

    // MARK: What it was

    /// "126 days · 18 Jul – 21 Nov", on a strip in the event's colour with a
    /// slat for each day while they are wide enough to tell apart.
    private var record: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let days = max(0, event.spanDays)
        let unit = Recurrence.Unit.day.name(for: days)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(days.formatted(.number.grouping(.never)))
                    .font(Face.numeral(44))
                    .padding(.bottom, -44 * 0.2)
                    .contentTransition(.numericText(value: Double(days)))
                Text(unit)
                    .font(Face.text(12))
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(digits: dates, size: 13)
                        .font(Face.title(13))
                    Text(digits: ended, size: 12)
                        .font(Face.text(12))
                        .opacity(0.8)
                }
                .lineLimit(1)
                .fixedSize()
            }
            SlatRow(count: max(1, min(120, days)), progress: 1, spacing: days > 50 ? 1.5 : 2)
                .frame(height: 14)
        }
        .foregroundStyle(event.onSurface)
        .padding(16)
        .background(event.surface)
        .clipShape(shape)
        .hairline(shape)
        .animation(Motion.settle, value: event.colorHex)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(days) \(unit), \(dates). \(ended)."))
    }

    /// "18 Jul – 21 Nov", with the year where it is not this one.
    private var dates: String {
        "\(CountdownEvent.shortDay(event.start, at: model.now, weekday: false)) – "
            + CountdownEvent.shortDay(event.end, at: model.now, weekday: false)
    }

    /// "Ended 6 days ago".
    private var ended: String {
        let cal = Calendar.current
        let since = cal.dateComponents(
            [.day], from: cal.startOfDay(for: event.end), to: cal.startOfDay(for: model.now)).day ?? 0
        return Counted.text("finished.ended", max(1, since), one: "Ended %lld day ago", other: "Ended %lld days ago")
    }

    // MARK: The ways on

    private var actions: some View {
        VStack(alignment: .leading, spacing: 10) {
            line("Count again") {
                Chip(label: another, selected: false) { model.countAgain(event.id) }
                    .help("Starts a new countdown of the same length from today")
                Chip(label: String(localized: "Pick a date…"), selected: false) { picking.wrappedValue = true }
                    .help("Starts a new countdown from today to a day you choose")
                    .popover(isPresented: picking.projectedValue, arrowEdge: .bottom) {
                        MonthCalendar(
                            date: picked, earliest: tomorrow, tint: event.surface, onTint: event.onSurface
                        ) { picking.wrappedValue = false }
                    }
            }
            line("Make it repeat") {
                // The three by name. Any other rhythm is under Repeat, which
                // the event has again once it is counting.
                repeatChip(String(localized: "Weekly"), .weekly)
                repeatChip(String(localized: "Monthly"), .monthly)
                repeatChip(String(localized: "Yearly"), .yearly)
            }
            HStack(alignment: .center, spacing: 8) {
                Text(hint)
                    .font(Face.text(11.5))
                    .foregroundStyle(Color.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if event.slot != nil {
                    DockButton(label: String(localized: "Unassign"), quiet: true) {
                        model.assign(slot: nil, to: event.id)
                    }
                    .help("Take this event off its widget, to free the slot for another")
                    .accessibilityLabel("Unassign from widget")
                }
                DockButton(label: String(localized: "Delete…"), quiet: true) { model.requestDelete(event.id) }
                    .help("Delete event (⌘⌫)")
                    .accessibilityLabel("Delete event")
            }
            .padding(.top, 2)
        }
    }

    private func line<Content: View>(_ label: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .frame(width: Self.labelWidth, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(label))
    }

    private func repeatChip(_ label: String, _ repeats: Recurrence) -> some View {
        Chip(label: label, selected: false) {
            // The event itself starts over: it picks up at the round that is
            // running now and leaves Finished.
            withAnimation(Motion.settle) { event.recurrence = repeats }
        }
        .help("Repeats \(repeats.phrase), from the round that is running now")
    }

    /// "Another 126 days".
    private var another: String {
        Counted.text("finished.another", max(1, event.spanDays), one: "Another %lld day", other: "Another %lld days")
    }

    private var tomorrow: Date { Calendar.current.dayAfter(model.now) }

    /// The calendar opens on the day the same span would end, and choosing a
    /// day starts the new countdown.
    private var picked: Binding<Date> {
        Binding(
            get: {
                let cal = Calendar.current
                return cal.date(
                    byAdding: .day, value: max(1, event.spanDays), to: cal.startOfDay(for: model.now)) ?? tomorrow
            },
            set: { model.countAgain(event.id, until: $0) })
    }

    private var hint: String {
        if let slot = event.slot {
            return String(localized: "Counting again starts a new countdown, which takes over the Slot \(slot) widget. This one stays in Finished.")
        }
        return String(localized: "Counting again starts a new countdown. This one stays in Finished.")
    }
}
