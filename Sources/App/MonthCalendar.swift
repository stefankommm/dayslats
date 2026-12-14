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

    private static let cell = CGSize(width: 34, height: 30)
    private var calendar: Calendar { Calendar.current }

    init(
        date: Binding<Date>, earliest: Date?, tint: Color, onTint: Color,
        close: @escaping () -> Void
    ) {
        _date = date
        self.earliest = earliest.map { Calendar.current.startOfDay(for: $0) }
        self.tint = tint
        self.onTint = onTint
        self.close = close
        cursor = State(
            initialValue: max(Calendar.current.startOfDay(for: date.wrappedValue), self.earliest ?? .distantPast))
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            weekdays
            grid
            footer
        }
        .padding(14)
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

    private var header: some View {
        HStack(spacing: 2) {
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(Face.title(14))
                .padding(.leading, 6)
                .contentTransition(.opacity)
                .animation(Motion.quick, value: month)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            stepButton("chevron.backward", "Previous month") { show(monthsAway: -1) }
                .disabled(!canGoBack)
            stepButton("chevron.forward", "Next month") { show(monthsAway: 1) }
        }
    }

    private var weekdays: some View {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                Text(symbols[(first + index) % 7])
                    .font(Face.text(10.5))
                    .foregroundStyle(Color.quiet)
                    .frame(width: Self.cell.width)
            }
        }
        .accessibilityHidden(true)
    }

    /// Always six rows, so the popover keeps its height from month to month.
    private var grid: some View {
        let days = daysOnShow
        return VStack(spacing: 2) {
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

    private var footer: some View {
        let today = calendar.startOfDay(for: Date())
        return HStack(spacing: 6) {
            // Left out where today cannot be chosen, as for a new event's end.
            // All three move the highlight and leave the choosing to a click
            // or Return. Today used to choose and close, in the same pill.
            if allows(today) {
                pill("Today") { highlight(today) }
                    .help("Go to today")
            }
            Spacer(minLength: 4)
            pill("− 1 year") { show(monthsAway: -12) }
                .accessibilityLabel("Back one year")
                // Dimmed by the pill's own style, as the month chevron is.
                .disabled(!canGoBackAYear)
            pill("+ 1 year") { show(monthsAway: 12) }
                .accessibilityLabel("Forward one year")
        }
        .padding(.top, 2)
    }

    private func dayButton(_ day: Date) -> some View {
        // The date as it stands is filled. The highlight, which the arrow keys
        // and the month buttons move, is a ring: it is not the date until chosen.
        let selected = calendar.isDate(day, inSameDayAs: date)
        let lit = calendar.isDate(day, inSameDayAs: cursor.wrappedValue)
        let today = calendar.isDateInToday(day)
        let allowed = allows(day)
        // Days of the months before and after fill the grid, drawn fainter.
        let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Button {
            choose(day)
        } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(selected || today ? Face.title(12.5) : Face.text(12.5))
                .monospacedDigit()
                .foregroundStyle(selected ? onTint : Color.primary)
                .frame(width: Self.cell.width - 2, height: Self.cell.height)
                .background(selected ? tint : Color.clear)
                // The highlight is filled as a day under the pointer is.
                .ground(Rectangle(), rest: lit && !selected ? 0.08 : 0, lift: selected ? 0 : 0.08)
                .clipShape(shape)
                // The highlight's outline is the heavier one, so it still
                // stands out when the event's colour is close to the background.
                .overlay(
                    shape.strokeBorder(
                        Color.primary.opacity(lit ? 0.6 : today ? 0.3 : 0),
                        lineWidth: lit ? 1.5 : 1))
                .frame(width: Self.cell.width)
                .contentShape(Rectangle())
        }
        .buttonStyle(Springy(scale: 0.9, disabled: 1))
        // Days that cannot be chosen are the faintest. Days of the months
        // either side can be, and must not look as if they could not.
        .opacity(allowed ? (inMonth ? 1 : 0.55) : 0.22)
        .disabled(!allowed)
        .help(allowed ? "" : "An event ends after it starts: this day is too early")
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (today ? ", today" : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func stepButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 28, height: 26)
                .ground(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contrastEdge(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(Springy(scale: 0.9))
        .help(label)
        .accessibilityLabel(label)
    }

    private func pill(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(Face.text(11.5))
                .padding(.horizontal, 9)
                .frame(height: 24)
                .ground(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contrastEdge(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(Springy())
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
        earliest.map { day >= $0 } ?? true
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
        let next = max(calendar.startOfDay(for: day), earliest ?? .distantPast)
        if Self.monthStart(of: next) != month { turned.wrappedValue = next > cursor.wrappedValue ? 1 : -1 }
        cursor.wrappedValue = next
    }

    private static func monthStart(of date: Date) -> Date {
        let calendar = Calendar.current
        return calendar.dateInterval(of: .month, for: date)?.start ?? date
    }
}
