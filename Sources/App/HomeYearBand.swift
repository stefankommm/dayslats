import SwiftUI

/// Calendar strip kept separate so the widget's year drawing can replace it.
struct HomeYearBand: View {
    let events: [CountdownEvent]
    let now: Date

    var body: some View {
        let calendar = Calendar.current
        let days = calendar.range(of: .day, in: .year, for: now)?.count ?? 365
        let today = calendar.ordinality(of: .day, in: .year, for: now) ?? 1
        let marked = Dictionary(grouping: events.filter {
            !$0.isCountUp && calendar.isDate($0.end, equalTo: now, toGranularity: .year)
        }) { calendar.ordinality(of: .day, in: .year, for: $0.end) ?? 1 }

        VStack(spacing: 5) {
            HStack {
                Text(now.formatted(.dateTime.year()))
                Spacer()
                Text(digits: Counted.days(days - today) + " left", size: 12)
                    .font(Face.title(12))
            }
            .font(Face.numeral(17))
            .contentTransition(.numericText())
            Canvas { context, size in
                let pitch = size.width / CGFloat(days)
                for day in 1...days {
                    let x = CGFloat(day - 1) * pitch
                    let rect = CGRect(x: x, y: 5, width: pitch * 0.7, height: 15)
                    context.fill(Path(rect), with: .color(.primary.opacity(day <= today ? 0.65 : 0.18)))
                }
                for (day, events) in marked {
                    let height = 21 / CGFloat(events.count)
                    for (index, event) in events.enumerated() {
                        let rect = CGRect(x: (CGFloat(day) - 0.5) * pitch - 1.5,
                                          y: 2 + CGFloat(index) * height, width: 3, height: height)
                        context.fill(Path(rect), with: .color(event.surface))
                    }
                }
                let x = (CGFloat(today) - 0.5) * pitch
                context.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: 26)), with: .color(.primary))
                var pointer = Path()
                pointer.move(to: CGPoint(x: x - 4, y: 0))
                pointer.addLine(to: CGPoint(x: x + 4, y: 0))
                pointer.addLine(to: CGPoint(x: x, y: 5))
                context.fill(pointer, with: .color(.primary))
            }
            .frame(height: 26)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Day \(today) of \(days), \(marked.count) days with events")
    }
}
