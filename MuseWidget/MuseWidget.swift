import SwiftUI
import WidgetKit

struct MuseEntry: TimelineEntry {
    let date: Date
}

struct MuseProvider: TimelineProvider {
    func placeholder(in context: Context) -> MuseEntry {
        MuseEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (MuseEntry) -> Void) {
        completion(MuseEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MuseEntry>) -> Void) {
        let entry = MuseEntry(date: Date())
        completion(Timeline(entries: [entry], policy: .never))
    }
}

struct MuseWidgetEntryView: View {
    var entry: MuseProvider.Entry

    var body: some View {
        Link(destination: URL(string: "muse://open")!) {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.12, green: 0.11, blue: 0.29), Color(red: 0.43, green: 0.16, blue: 0.85)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                VStack(spacing: 6) {
                    Text("Muse")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.white)
                    Text("打开 Muse，开始聊天")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                }
            }
        }
    }
}

struct MuseWidget: Widget {
    let kind: String = "MuseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MuseProvider()) { entry in
            MuseWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Muse")
        .description("一键打开 Muse 开始聊天。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct MuseWidgetBundle: WidgetBundle {
    var body: some Widget {
        MuseWidget()
    }
}
