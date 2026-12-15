import SwiftUI

/// The date belongs to the sheet until Start Over is pressed. Closing the
/// calendar, trying a different day and cancelling leave no steps in Undo.
struct StartOverSheet: View {
    @EnvironmentObject private var model: AppModel
    let event: CountdownEvent
    private let date = State(initialValue: Calendar.current.startOfDay(for: Snapshot.clock))

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Snapshot.clock)
        let days = event.climb(at: date.wrappedValue).days
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Start over for “\(event.displayTitle)”?")
                    .font(Face.title(17))
                    .lineLimit(2)
                Group {
                    if days == 0 {
                        Text("It began on this day: there is no run to save yet.")
                    } else if event.runs?.count == CountdownEvent.runLimit {
                        Text(digits: String(localized: "Save \(Counted.days(days)), drop the oldest run and start again."), size: 12)
                    } else {
                        Text(digits: String(localized: "Save this run of \(Counted.days(days)) and count from the new date."), size: 12)
                    }
                }
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
            }
            HStack(spacing: 6) {
                DateButton(
                    label: "New start date", date: date.projectedValue, earliest: event.start,
                    latest: today, event: event)
                Spacer(minLength: 4)
                Chip(label: "Today", selected: date.wrappedValue == today) { date.wrappedValue = today }
                if let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
                    yesterday >= calendar.startOfDay(for: event.start) {
                    Chip(label: "Yesterday", selected: date.wrappedValue == yesterday) { date.wrappedValue = yesterday }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { model.restarting = nil }
                    .keyboardShortcut(.cancelAction)
                Button("Start Over") { model.startOver(event, on: date.wrappedValue) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(days == 0)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 392)
    }
}

/// A slat for each saved run, then the live count in full colour. Only
/// completed runs go into the figures beside them.
struct RunHistory: View {
    @Binding var event: CountdownEvent
    let runs: [PastRun]
    let now: Date
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let current = event.climb(at: now).days
        let best = event.bestRun ?? 0
        let longest = max(1, best, current)
        let total = runs.reduce(0.0) { $0 + Double($1.days) }
        let average = Int(exactly: (total / Double(runs.count)).rounded()) ?? 0
        let count = Counted.text("runs.count", runs.count, one: "%lld run", other: "%lld runs")
        HStack(spacing: 16) {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(runs.indices, id: \.self) { index in
                        let run = runs[index]
                        let start = run.start.formatted(date: .abbreviated, time: .omitted)
                        let end = run.end.formatted(date: .abbreviated, time: .omitted)
                        let label = "\(start) – \(end) · \(Counted.days(run.days))"
                        slat(run.days, longest: longest)
                            .opacity(0.6)
                            .help(label)
                            .accessibilityLabel(label)
                            .contextMenu {
                                Button("Remove Run", role: .destructive) {
                                    withAnimation(Motion.settle) { event.removeRun(at: index) }
                                }
                            }
                    }
                    slat(current, longest: longest)
                        .help("Current run · \(Counted.days(current))")
                        .accessibilityLabel("Current run, \(Counted.days(current))")
                }
            }
            .defaultScrollAnchor(.trailing)
            .scrollIndicators(.never)
            // Half a slat at the leading edge hints there are more to scroll to.
            .frame(width: min(184, CGFloat(runs.count + 1) * 16), height: 32)
            Text(digits: String(localized: "Best \(Counted.days(best)) · \(count) · Average \(Counted.days(average))"), size: 12)
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    private func slat(_ days: Int, longest: Int) -> some View {
        // Give pale colours on white and deep ones on black a little ink.
        let lowContrast = event.surfaceIsLight == (scheme == .light)
        return Rectangle()
            .fill(event.surface)
            .overlay(Color.primary.opacity(lowContrast ? 0.3 : 0))
            .contrastEdge(Rectangle())
            .frame(width: 12, height: max(2, 32 * CGFloat(days) / CGFloat(longest)))
            .frame(width: 16, height: 32, alignment: .bottom)
            .contentShape(Rectangle())
            .accessibilityElement()
    }
}
