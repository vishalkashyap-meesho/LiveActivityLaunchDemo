import ActivityKit
import Foundation

/// Starts a Live Activity the same way the production app does:
/// `Activity.request(attributes:contentState:)`, then right away
/// `end(using:dismissalPolicy: .after(endTime))` from a Task.
/// The activity is removed from the Lock Screen at `endTime`.
enum LiveActivityStarter {
    static func start(endingIn seconds: TimeInterval) -> String {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            return "Live Activities are disabled for this app"
        }
        endExistingActivities()

        let endTime = Date.now.addingTimeInterval(seconds)
        let attributes = DemoActivityAttributes(title: "Demo activity", endDate: endTime)
        let initial = DemoActivityAttributes.ContentState()
        do {
            let activity = try Activity<DemoActivityAttributes>.request(attributes: attributes,
                                                                        contentState: initial)
            Task {
                await activity.end(using: initial, dismissalPolicy: .after(endTime))
            }
            return "Started \(activity.id), ends at \(endTime.formatted(date: .omitted, time: .standard))"
        } catch {
            return "Activity.request failed: \(error)"
        }
    }

    private static func endExistingActivities() {
        for activity in Activity<DemoActivityAttributes>.activities {
            Task {
                await activity.end(using: DemoActivityAttributes.ContentState(), dismissalPolicy: .immediate)
            }
        }
    }
}
