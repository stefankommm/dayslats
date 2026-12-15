import AppKit
import SwiftUI

/// The few choices that hold for the whole app rather than for one event.
/// They live in the user defaults, not with the events: the widgets, which
/// read the events file, have no use for them.
final class Preferences: ObservableObject {
    enum Appearance: String, CaseIterable, Identifiable {
        case system, light, dark

        var id: String { rawValue }

        var label: String {
            switch self {
            case .system: return "Match System"
            case .light: return "Light"
            case .dark: return "Dark"
            }
        }

        fileprivate var look: NSAppearance? {
            switch self {
            case .system: return nil
            case .light: return NSAppearance(named: .aqua)
            case .dark: return NSAppearance(named: .darkAqua)
            }
        }
    }

    static let shared = Preferences()

    @Published var appearance: Appearance {
        didSet {
            guard appearance != oldValue else { return }
            store(appearance.rawValue, for: Key.appearance)
            NSApp.appearance = appearance.look
        }
    }

    /// The card style the New Event sheet starts from.
    @Published var newEventStyle: CardStyle {
        didSet {
            guard newEventStyle != oldValue else { return }
            store(newEventStyle.rawValue, for: Key.newEventStyle)
        }
    }

    private enum Key {
        static let appearance = "appearance"
        static let newEventStyle = "newEventStyle"
    }

    private init() {
        // Demo, headless tests and alternate events files leave the real preferences alone.
        let saved: (String) -> String? = {
            Snapshot.isolatesPreferences ? nil : UserDefaults.standard.string(forKey: $0)
        }
        appearance = saved(Key.appearance).flatMap(Appearance.init) ?? .system
        newEventStyle = saved(Key.newEventStyle).flatMap(CardStyle.init) ?? .bar
    }

    private func store(_ value: String, for key: String) {
        guard !Snapshot.isolatesPreferences else { return }
        UserDefaults.standard.set(value, forKey: key)
    }

    /// Puts the saved appearance on at launch, once there is an app to put it on.
    func applyAtLaunch() {
        guard appearance != .system else { return }
        DispatchQueue.main.async { NSApp.appearance = self.appearance.look }
    }
}

/// The Settings window (⌘,): one short page in the same rows as the studio.
struct SettingsView: View {
    @ObservedObject private var preferences = Preferences.shared
    @Environment(\.colorSchemeContrast) private var contrast

    static let labelWidth: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            row("Appearance", labelInset: 7) {
                HStack(spacing: 6) {
                    ForEach(Preferences.Appearance.allCases) { choice in
                        Chip(label: choice.label, selected: preferences.appearance == choice) {
                            preferences.appearance = choice
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Appearance")
                caption("How the Dayslats window looks. Widgets always follow your Mac.")
            }
            row("Default style") {
                StylePicker(event: sample, now: Self.sampleNow)
                caption("The style a new event starts in. Every event can still have its own.")
            }
            row("Events file", labelInset: 6) {
                HStack(spacing: 10) {
                    Text((EventStore.fileURL.path as NSString).abbreviatingWithTildeInPath)
                        .font(Face.text(12))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                    Button("Show in Finder") { Self.showEventsFile() }
                }
                caption("Everything you add is kept in this one file. Nothing leaves your Mac.")
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 22)
        .padding(.bottom, 26)
        .fixedSize()
        // A scene of its own: the main window's outlines do not reach it.
        .environment(\.strongEdges, contrast == .increased || Snapshot.contrast)
    }

    private func row<Content: View>(
        _ label: String, labelInset: CGFloat = 3, @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(label)
                .font(Face.text(12))
                .foregroundStyle(Color.quiet)
                .frame(width: Self.labelWidth, alignment: .leading)
                .padding(.top, labelInset)
            VStack(alignment: .leading, spacing: 8, content: content)
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Face.text(11.5))
            .foregroundStyle(Color.quiet)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The style on show

    private static let sampleNow = Snapshot.clock

    /// A countdown two thirds of the way through, to draw the styles with.
    private static let sampleEvent: CountdownEvent = {
        let cal = Calendar.current
        let today = cal.startOfDay(for: sampleNow)
        var event = CountdownEvent()
        event.start = cal.date(byAdding: .day, value: -20, to: today) ?? today
        event.end = cal.date(byAdding: .day, value: 10, to: today) ?? today
        return event
    }()

    private var sample: Binding<CountdownEvent> {
        Binding(
            get: {
                var event = Self.sampleEvent
                event.style = preferences.newEventStyle
                return event
            },
            set: { preferences.newEventStyle = $0.style })
    }

    private static func showEventsFile() {
        let file = EventStore.fileURL
        if FileManager.default.fileExists(atPath: file.path) {
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } else {
            // Nothing saved yet: the nearest folder that is there.
            var folder = file.deletingLastPathComponent()
            if !FileManager.default.fileExists(atPath: folder.path) { folder.deleteLastPathComponent() }
            NSWorkspace.shared.open(folder)
        }
    }
}

/// Who made Dayslats and where it lives, for the About panel and the Help menu.
enum About {
    static let author = "Marek Štefanko"
    static let repository = URL(string: "https://github.com/stefankommm/dayslats")!
    static let issues = URL(string: "https://github.com/stefankommm/dayslats/issues")!

    /// The standard About panel, with the credits under the version.
    static func show() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: credits,
            // The build number is the version over again; once is enough.
            .version: "",
        ])
    }

    private static var credits: NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.paragraphSpacing = 3
        let plain: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        let text = NSMutableAttributedString(
            string: "Made by \(author)\nFree and open source, under the MIT licence\n", attributes: plain)
        var link = plain
        link[.link] = repository
        text.append(NSAttributedString(string: "github.com/stefankommm/dayslats", attributes: link))
        return text
    }
}
