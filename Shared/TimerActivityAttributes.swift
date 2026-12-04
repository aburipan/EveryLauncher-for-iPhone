import Foundation
import ActivityKit

public struct TimerActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var mode: String        // "timer" or "stopwatch"
        public var title: String
        public var isRunning: Bool
        public var endDate: Date?      // カウントダウン終了予定時刻
        public var startDate: Date?    // ストップウォッチ開始基準時刻
        public var pausedText: String  // 一時停止・完了時の表示テキスト

        public init(
            mode: String,
            title: String,
            isRunning: Bool,
            endDate: Date? = nil,
            startDate: Date? = nil,
            pausedText: String
        ) {
            self.mode = mode
            self.title = title
            self.isRunning = isRunning
            self.endDate = endDate
            self.startDate = startDate
            self.pausedText = pausedText
        }
    }

    public var appName: String

    public init(appName: String = "Every Launcher") {
        self.appName = appName
    }
}
