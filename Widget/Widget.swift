import WidgetKit
import SwiftUI
import ActivityKit
struct LyricsWidget: Widget {
    var body: some WidgetConfiguration {
        if #available(iOS 18.0, *) {
            configuration.supplementalActivityFamilies([.small])
        } else {
            configuration
        }
    }
    private var configuration: some WidgetConfiguration {
        ActivityConfiguration(for: LyricsActivity.self) { context in
            if #available(iOS 18.0, *) {
                AdaptiveLyricsActivityView(state: context.state)
            } else {
                LockLyricsView(state: context.state)
            }
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { Text(context.state.line).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) { VStack { Text(context.state.reading); Text(context.state.translation) }.font(.caption) }
            } compactLeading: { Image(systemName: "music.note") } compactTrailing: { Text(context.state.line).lineLimit(1).frame(maxWidth: 90) } minimal: { Image(systemName: "music.note") }
        }
    }
}
private struct LockLyricsView: View {
    let state: LyricsActivity.ContentState
    var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(state.title).font(.caption).foregroundStyle(.secondary)
                Text(state.line).font(.headline)
                if !state.reading.isEmpty { Text(state.reading).font(.subheadline) }
                if !state.translation.isEmpty { Text(state.translation).font(.subheadline) }
            }.frame(maxWidth: .infinity, alignment: .leading).padding().activityBackgroundTint(.black).activitySystemActionForegroundColor(.white).foregroundStyle(.white)
    }
}
@available(iOS 18.0, *)
private struct AdaptiveLyricsActivityView: View {
    @Environment(\.activityFamily) private var family
    let state: LyricsActivity.ContentState
    var body: some View {
        if family == .small {
            VStack(alignment: .leading, spacing: 3) {
                Text(state.line).font(.system(size: 17, weight: .semibold)).lineLimit(2)
                if !state.reading.isEmpty { Text(state.reading).font(.system(size: 13)).lineLimit(2) }
                if !state.translation.isEmpty { Text(state.translation).font(.system(size: 14)).lineLimit(2) }
            }
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(8)
        } else {
            LockLyricsView(state: state)
        }
    }
}

struct LyricsEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}
struct LyricsProvider: TimelineProvider {
    func placeholder(in context: Context) -> LyricsEntry { .init(date: Date(), snapshot: .empty) }
    func getSnapshot(in context: Context, completion: @escaping (LyricsEntry) -> Void) { completion(.init(date: Date(), snapshot: .load())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricsEntry>) -> Void) {
        let now = Date()
        let packet = WidgetSnapshot.packet()
        let current = packet.future.last(where: { $0.date <= now })?.snapshot ?? packet.current
        let entries = [LyricsEntry(date: now, snapshot: current)] + packet.future.filter { $0.date > now }.map { LyricsEntry(date: $0.date, snapshot: $0.snapshot) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(180))))
    }
}
struct LyricsSmallWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MiniLyricsSmall", provider: LyricsProvider()) { entry in
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.snapshot.title).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                Text(entry.snapshot.line).font(.headline).lineLimit(2)
                if !entry.snapshot.reading.isEmpty { Text(entry.snapshot.reading).font(.caption).lineLimit(2) }
                if !entry.snapshot.translation.isEmpty { Text(entry.snapshot.translation).font(.caption).lineLimit(2) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(.black, for: .widget).foregroundStyle(.white)
        }.configurationDisplayName("MiniLyrics").description("현재 음악의 원문, 발음, 번역").supportedFamilies([.systemSmall, .systemMedium])
    }
}
@main struct MiniLyricsBundle: WidgetBundle {
    var body: some Widget {
        LyricsSmallWidget()
        LyricsWidget()
    }
}
