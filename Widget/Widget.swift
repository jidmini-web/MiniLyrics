import WidgetKit
import SwiftUI
import ActivityKit
@main struct LyricsWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricsActivity.self) { context in
            VStack(alignment: .leading, spacing: 4) {
                Text(context.attributes.title).font(.caption).foregroundStyle(.secondary)
                Text(context.state.line).font(.headline)
                if !context.state.reading.isEmpty { Text(context.state.reading).font(.subheadline) }
                if !context.state.translation.isEmpty { Text(context.state.translation).font(.subheadline) }
            }.frame(maxWidth: .infinity, alignment: .leading).padding().activityBackgroundTint(.black).activitySystemActionForegroundColor(.white).foregroundStyle(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { Text(context.state.line).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) { VStack { Text(context.state.reading); Text(context.state.translation) }.font(.caption) }
            } compactLeading: { Image(systemName: "music.note") } compactTrailing: { Text(context.state.line).lineLimit(1).frame(maxWidth: 90) } minimal: { Image(systemName: "music.note") }
        }
    }
}
