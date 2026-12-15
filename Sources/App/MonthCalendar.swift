import SwiftUI

/// A month of days to pick one from, in the app's own type and the event's
/// colour. Stands in for the system calendar, which brings its own focus ring
/// and a see-through background into the popover.
///
/// Click a day to choose it and close. The arrow keys move a highlight that
/// Return or Space chooses; Escape closes and leaves the date as it was.
struct MonthCalendar: View {
    @Binding var date: Date
    /// Days before this one cannot be chosen.
    let earliest: Date?
    /// Nor can days after this one: a count-up starts today at the latest.
    let latest: Date?
    /// The event's colour and the type colour that reads on it.
    let tint: Color
    let onTint: Color
    let close: () -> Void

    // Written without the @State attribute: its macro needs full Xcode to compile.
    /// The highlighted day, which also decides the month on show. It becomes
    /// the date on a click, Return or Space.
    private let cursor: State<Date>
    /// Which way the month on show last turned: 1 forwards, -1 back.
    private let turned = State(initialValue: 1)
    @FocusState private var focused: Bool
    /// The days run right to left in Arabic or Hebrew, and the arrow keys with them.
    @Environment(\.layoutDirection) private var direction

    /// A day's share of the grid, and the disc drawn in it.
    private static let cell = CGSize(width: 36, height: 34)
    private static let disc: CGFloat = 30
    /// What lines the month's name and Today up with the first column's numbers.
    private static let inset: CGFloat = 8
    @Environment(\.strongEdges) private var strongEdges
    private var calendar: Calendar { Calendar.current }

    init(
        date: Binding<Date>, earliest: Date?, latest: Date? = nil, tint: Color, onTint: Color,
        close: @escaping () -> Void
    ) {
        _date = date
        self.earliest = earliest.map { Calendar.current.startOfDay(for: $0) }
        self.latest = latest.map { Calendar.current.startOfDay(for: $0) }
        self.tint = tint
        self.onTint = onTint
        self.close = close
        cursor = State(
            initialValue: min(
                max(Calendar.current.startOfDay(for: date.wrappedValue), self.earliest ?? .distantPast),
                self.latest ?? .distantFuture))
    }

    var body: some View {
        VStack(spacing: 6) {
            header
                .padding(.bottom, 4)
            weekdays
            grid
            footer
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(width: Self.cell.width * 7 + 28)
        // Opaque, and wide enough to fill the popover's arrow too.
        .background(Color(nsColor: .windowBackgroundColor).scaleEffect(1.6))
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.leftArrow) { move(days: direction == .rightToLeft ? 1 : -1) }
        .onKeyPress(.rightArrow) { move(days: direction == .rightToLeft ? -1 : 1) }
        .onKeyPress(.upArrow) { move(days: -7) }
        .onKeyPress(.downArrow) { move(days: 7) }
        .onKeyPress(keys: [.return, "\u{3}", .space]) { _ in choose(cursor.wrappedValue); return .handled }
        .onKeyPress(.escape) { close(); return .handled }
        .onAppear {
            highlight(date)
            // The popover's window takes a moment to become key; focus set
            // before then is dropped.
            DispatchQueue.main.async { focused = true }
        }
        // A click moves the fill to the clicked day as the popover closes.
        .onChange(of: date) { _, new in highlight(new) }
    }

    // MARK: Parts

    /// "December 2026", the month in the weight of a heading and the year
    /// quieter beside it, with the two chevrons that turn the month.
    private var header: some View {
        HStack(alignment: .center, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(month.formatted(.dateTime.month(.wide)))
                    .font(Face.title(15))
                Text(month.formatted(.dateTime.year()))
                    .font(Face.text(15))
                    .foregroundStyle(Color.quiet)
                    .monospacedDigit()
            }
            .padding(.leading, Self.inset)
            .contentTransition(.opacity)
            .animation(Motion.quick, value: month)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            stepButton("chevron.backward", "Previous month") { show(monthsAway: -1) }
                .disabled(!canGoBack)
            stepButton("chevron.forward", "Next month") { show(monthsAway: 1) }
                .disabled(!canGoForward)
        }
    }

    /// "Mon Tue Wed": one letter each left two Ts and two Ss side by side.
    private var weekdays: some View {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                Text(symbols[(first + index) % 7])
                    .font(Face.text(10.5))
                    .foregroundStyle(Color.quiet)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: Self.cell.width, height: 18)
            }
        }
        .accessibilityHidden(true)
    }

    /// Always six rows, so the popover keeps its height from month to month.
    private var grid: some View {
        let days = daysOnShow
        return VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        dayButton(days[row * 7 + column])
                    }
                }
            }
        }
        // A new month comes in from the side it was stepped towards.
        .arrives(on: month, from: turned.wrappedValue)
    }

    /// Under a hairline: Today on one side, the year to step through on the
    /// other. Both move the highlight and leave the choosing to a click or
    /// Return.
    private var footer: some View {
        let today = calendar.startOfDay(for: Snapshot.clock)
        return VStack(spacing: 8) {
            Rectangle().fill(Color.primary.opacity(strongEdges ? 0.3 : 0.08)).frame(height: 1)
                .padding(.horizontal, Self.inset)
            HStack(spacing: 0) {
                // Left out where today cannot be chosen, as for a new event's end.
                if allows(today) {
                    Button { highlight(today) } label: {
                        Text("Today")
                            .font(Face.text(12))
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .ground(Capsule())
                            .contrastEdge(Capsule())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(Springy())
                    .help("Go to today")
                    .padding(.leading, Self.inset - 4)
                }
                Spacer(minLength: 4)
                stepButton("chevron.backward", "Back one year") { show(monthsAway: -12) }
                    // Where a year back would go less far than it says.
                    .disabled(!canGoBackAYear)
                Text(month.formatted(.dateTime.year()))
                    .font(Face.text(12))
                    .monospacedDigit()
                    .foregroundStyle(Color.quiet)
                    .frame(minWidth: 36)
                    .contentTransition(.numericText())
                    .animation(Motion.quick, value: month)
                    .accessibilityHidden(true)
                stepButton("chevron.forward", "Forward one year") { show(monthsAway: 12) }
                    .disabled(!canGoForwardAYear)
            }
        }
        .padding(.top, 4)
    }

    private func dayButton(_ day: Date) -> some View {
        // The date as it stands is a disc in the event's colour. The
        // highlight, which the arrow keys, the chevrons and Today move, is a
        // ring: it is not the date until chosen, and is not drawn on the date
        // itself, where the disc already says it.
        let selected = calendar.isDate(day, inSameDayAs: date)
        let lit = calendar.isDate(day, inSameDayAs: cursor.wrappedValue) && !selected
        let today = calendar.isDateInToday(day)
        let allowed = allows(day)
        // Days of the months before and after fill the grid, drawn fainter.
        let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
        return Button {
            choose(day)
        } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(selected || today ? Face.title(13) : Face.text(13))
                .monospacedDigit()
                .foregroundStyle(selected ? onTint : Color.primary)
                .frame(width: Self.disc, height: Self.disc)
                .background(selected ? tint : Color.clear)
                // The highlight is filled as a day under the pointer is.
                .ground(Rectangle(), rest: lit ? 0.07 : 0, lift: selected ? 0 : 0.07)
                .clipShape(Circle())
                // A hair of an edge on the disc, for a colour close to the
                // window's; the highlight's ring is the heavier one.
                .overlay(
                    Circle().strokeBorder(
                        Color.primary.opacity(lit ? 0.55 : selected ? (strongEdges ? 0.6 : 0.14) : 0),
                        lineWidth: lit ? 1.5 : 1))
                // Today is a dot under its number, not a second outline.
                .overlay(alignment: .bottom) {
                    if today {
                        Circle()
                            .fill(selected ? onTint : Color.primary)
                            .opacity(selected ? 0.9 : 0.6)
                            .frame(width: 3.5, height: 3.5)
                            .padding(.bottom, 3.5)
                    }
                }
                .frame(width: Self.cell.width, height: Self.cell.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(Springy(scale: 0.9, disabled: 1))
        // Days that cannot be chosen are the faintest. Days of the months
        // either side can be, and must not look as if they could not.
        .opacity(allowed ? (inMonth ? 1 : 0.42) : 0.2)
        .disabled(!allowed)
        .help(allowed ? "" : tooLate(day)
            ? "A count-up starts today or earlier: this day is still to come"
            : latest != nil ? "This day is before the current run started"
            : "An event ends after it starts: this day is too early")
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (today ? ", today" : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// A chevron with no ground of its own until the pointer is on it: four
    /// grey boxes around the month and the year were most of the clutter.
    private func stepButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.8))
                .frame(width: 28, height: 28)
                .ground(Circle(), rest: 0, lift: 0.08)
                .contrastEdge(Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(Springy(scale: 0.9))
        .help(label)
        .accessibilityLabel(label)
    }

    // MARK: Days

    /// 42 days: the month on show, led in and out by its neighbours' days.
    private var daysOnShow: [Date] {
        let first = month
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return (0..<42).map { index in
            // Midnight again for each day: daylight saving can skip one.
            calendar.startOfDay(for: calendar.date(byAdding: .day, value: index - lead, to: first) ?? first)
        }
    }

    private func allows(_ day: Date) -> Bool {
        (earliest.map { day >= $0 } ?? true) && !tooLate(day)
    }

    private func tooLate(_ day: Date) -> Bool { latest.map { day > $0 } ?? false }

    /// False once the month on show holds the latest day that can be chosen.
    private var canGoForward: Bool {
        latest.map { month < Self.monthStart(of: $0) } ?? true
    }

    /// False where a year on would land after the latest day.
    private var canGoForwardAYear: Bool {
        guard let latest, let on = calendar.date(byAdding: .month, value: 12, to: month) else { return true }
        return on <= Self.monthStart(of: latest)
    }

    /// The first day of the month on show: the highlighted day's month.
    private var month: Date { Self.monthStart(of: cursor.wrappedValue) }

    /// False once the month on show holds the earliest day that can be chosen.
    private var canGoBack: Bool {
        earliest.map { month > Self.monthStart(of: $0) } ?? true
    }

    /// False where a year back would land before the earliest day: the pill
    /// would then go back less than it says.
    private var canGoBackAYear: Bool {
        guard let earliest, let back = calendar.date(byAdding: .month, value: -12, to: month) else { return true }
        return back >= Self.monthStart(of: earliest)
    }

    /// Choosing the day the date is already on keeps its time of day.
    private func choose(_ day: Date) {
        guard allows(day) else { return }
        if !calendar.isDate(day, inSameDayAs: date) { date = day }
        close()
    }

    /// Arrow keys: moves the highlight, and the month with it.
    private func move(days: Int) -> KeyPress.Result {
        highlight(calendar.date(byAdding: .day, value: days, to: cursor.wrappedValue))
        return .handled
    }

    /// Chevrons and year pills: the highlight keeps its day number where the
    /// new month has one, so Return always chooses a day that is on show.
    private func show(monthsAway: Int) {
        highlight(calendar.date(byAdding: .month, value: monthsAway, to: cursor.wrappedValue))
    }

    /// Highlights a day, held to midnight and to the days that can be chosen.
    private func highlight(_ day: Date?) {
        guard let day else { return }
        let next = min(max(calendar.startOfDay(for: day), earliest ?? .distantPast), latest ?? .distantFuture)
        if Self.monthStart(of: next) != month { turned.wrappedValue = next > cursor.wrappedValue ? 1 : -1 }
        cursor.wrappedValue = next
    }

    private static func monthStart(of date: Date) -> Date {
        let calendar = Calendar.current
        return calendar.dateInterval(of: .month, for: date)?.start ?? date
    }
}
