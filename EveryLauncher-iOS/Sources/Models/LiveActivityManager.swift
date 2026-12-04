import Foundation
import ActivityKit

@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private var currentActivity: Activity<TimerActivityAttributes>?

    private init() {}

    func update(state: TimerActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        if let existing = currentActivity ?? Activity<TimerActivityAttributes>.activities.first {
            currentActivity = existing
            Task {
                await existing.update(ActivityContent(state: state, staleDate: nil))
            }
        } else {
            let attributes = TimerActivityAttributes()
            do {
                currentActivity = try Activity.request(
                    attributes: attributes,
                    content: ActivityContent(state: state, staleDate: nil),
                    pushType: nil
                )
            } catch {
                // Live Activity非対応環境では無視
            }
        }
    }

    func end() {
        let activities = Activity<TimerActivityAttributes>.activities
        currentActivity = nil
        for activity in activities {
            Task {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
