import ActivityKit
import SwiftUI
import WidgetKit

@main
struct DemoLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DemoActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 4) {
                Text(context.attributes.title)
                    .font(.headline)
                Text(context.attributes.endDate, style: .timer)
                    .font(.largeTitle)
                    .monospacedDigit()
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.endDate, style: .timer)
                }
            } compactLeading: {
                Text("Demo")
            } compactTrailing: {
                Text(context.attributes.endDate, style: .timer)
                    .frame(width: 44)
            } minimal: {
                Text("D")
            }
        }
    }
}
