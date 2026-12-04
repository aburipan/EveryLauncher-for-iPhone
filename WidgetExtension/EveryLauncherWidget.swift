import WidgetKit
import SwiftUI
import ActivityKit

@main
struct EveryLauncherWidgetBundle: WidgetBundle {
    var body: some Widget {
        EveryLauncherLiveActivity()
    }
}

struct EveryLauncherLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            // ロック画面・通知バナー表示
            HStack(spacing: 14) {
                Image(systemName: context.state.mode == "timer" ? "timer" : "stopwatch")
                    .font(.title2)
                    .foregroundColor(.yellow)

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.title)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    LiveTimeTextView(state: context.state, fontSize: 28)
                }
                Spacer()
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.85))
            .activitySystemActionForegroundColor(.white)

        } dynamicIsland: { context in
            DynamicIsland {
                // Dynamic Island 長押し展開時
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: context.state.mode == "timer" ? "timer" : "stopwatch")
                            .foregroundColor(.yellow)
                        Text(context.state.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.white)
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    LiveTimeTextView(state: context.state, fontSize: 26)
                        .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.state.isRunning ? "Running" : "Paused")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                // Dynamic Island 左側コンパクト表示
                Image(systemName: context.state.mode == "timer" ? "timer" : "stopwatch")
                    .foregroundColor(.yellow)
            } compactTrailing: {
                // Dynamic Island 右側コンパクト表示
                LiveTimeTextView(state: context.state, fontSize: 14)
                    .frame(minWidth: 44)
            } minimal: {
                // 他アプリと同時表示時の最小アイコン
                Image(systemName: context.state.mode == "timer" ? "timer" : "stopwatch")
                    .foregroundColor(.yellow)
            }
        }
    }
}

struct LiveTimeTextView: View {
    let state: TimerActivityAttributes.ContentState
    let fontSize: CGFloat

    var body: some View {
        Group {
            if state.isRunning {
                if state.mode == "timer", let end = state.endDate {
                    let safeEnd = max(Date.now, end)
                    Text(timerInterval: Date.now...safeEnd, countsDown: true)
                } else if state.mode == "stopwatch", let start = state.startDate {
                    let safeStart = min(Date.now, start)
                    Text(timerInterval: safeStart...Date.distantFuture, countsDown: false)
                } else {
                    Text(state.pausedText)
                }
            } else {
                Text(state.pausedText)
            }
        }
        .font(.system(size: fontSize, weight: .light))
        .monospacedDigit()
        .foregroundColor(.white)
        .lineLimit(1)
    }
}
