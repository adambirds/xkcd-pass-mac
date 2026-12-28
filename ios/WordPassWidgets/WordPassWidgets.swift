import SwiftUI
import WidgetKit

/// A button for the Home and Lock Screens: opens WordPass, which makes a
/// passphrase and copies it. It never shows a passphrase itself.
struct GenerateWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "generate", provider: Provider()) { _ in
            GenerateWidgetView()
                .widgetURL(URL(string: "wordpass://copy"))
        }
        .configurationDisplayName("New Passphrase")
        .description("Make a passphrase and copy it with one tap.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct GenerateEntry: TimelineEntry {
    let date: Date
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> GenerateEntry { GenerateEntry(date: .now) }

    func getSnapshot(in context: Context, completion: @escaping (GenerateEntry) -> Void) {
        completion(GenerateEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GenerateEntry>) -> Void) {
        completion(Timeline(entries: [GenerateEntry(date: .now)], policy: .never))
    }
}

struct GenerateWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "key.fill").font(.title2)
            }
            .accessibilityLabel("New passphrase")
            .containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            Label("New passphrase", systemImage: "key.fill")
                .font(.headline)
                .containerBackground(.clear, for: .widget)
        default:
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "key.fill").font(.title)
                Spacer()
                Text("New passphrase").font(.headline)
                Text("Tap to copy one").font(.caption).opacity(0.85)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(for: .widget) {
                LinearGradient(
                    colors: [Color(red: 0.09, green: 0.53, blue: 0.85), Color(red: 0.05, green: 0.35, blue: 0.58)],
                    startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

@main
struct WordPassWidgets: WidgetBundle {
    var body: some Widget { GenerateWidget() }
}
