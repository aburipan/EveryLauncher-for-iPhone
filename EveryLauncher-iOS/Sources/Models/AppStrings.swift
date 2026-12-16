import Foundation

enum AppStrings {
    private static var isJapanese: Bool {
        Locale.preferredLanguages.first?.hasPrefix("ja") ?? true
    }

    static var allDay: String { isJapanese ? "終日" : "All-day" }
    static var noTitle: String { isJapanese ? "(無題)" : "(No title)" }
    static var timer: String { isJapanese ? "タイマー" : "Timer" }
    static var stopwatch: String { isJapanese ? "ストップウォッチ" : "Stopwatch" }
    static var close: String { isJapanese ? "閉じる" : "Close" }
    static var forecast7Days: String { isJapanese ? "7日間の天気" : "7-Day Forecast" }
    static var pause: String { isJapanese ? "一時停止" : "Pause" }
    static var start: String { isJapanese ? "開始" : "Start" }
    static var reset: String { isJapanese ? "リセット" : "Reset" }
    static var resume: String { isJapanese ? "再開" : "Resume" }
    static var stop: String { isJapanese ? "停止" : "Stop" }
    static var setTime: String { isJapanese ? "時間設定" : "Set Time" }
    static var tapToExpand: String { isJapanese ? "タップで拡大" : "Tap to expand" }
    static var apps: String { isJapanese ? "アプリ" : "Apps" }
    static var tapForForecast: String { isJapanese ? "タップで詳細" : "Tap for forecast" }
    static var nextEvent: String { isJapanese ? "次の予定" : "Next Event" }
    static var tapForCalendar: String { isJapanese ? "タップで一覧" : "Tap for calendar" }
    static var noEvents: String { isJapanese ? "直近の予定はありません" : "No upcoming events" }
    static var calendarPermissionRequired: String { isJapanese ? "カレンダーへのアクセス許可が必要です" : "Calendar access required" }
    static var upcomingEvents: String { isJapanese ? "今後の予定" : "Upcoming Events" }
    static var noEvents7Days: String { isJapanese ? "7日間の予定はありません" : "No events in next 7 days" }
    static var hoursUnit: String { isJapanese ? "時間" : "hr" }
    static var minutesUnit: String { isJapanese ? "分" : "min" }
    static var secondsUnit: String { isJapanese ? "秒" : "sec" }
    static var cancel: String { isJapanese ? "キャンセル" : "Cancel" }
    static var set: String { isJapanese ? "設定" : "Set" }
    static var timerDuration: String { isJapanese ? "タイマー時間" : "Timer Duration" }
    static var weatherNext24Hours: String { isJapanese ? "24時間天気予報" : "24-Hour Forecast" }
    static var settings: String { isJapanese ? "設定" : "Settings" }

    static func minutesPreset(_ minutes: Int) -> String {
        isJapanese ? "\(minutes)分" : "\(minutes)m"
    }

    static func highLow(high: Int, low: Int) -> String {
        isJapanese ? "最高 \(high)°  最低 \(low)°" : "H:\(high)°  L:\(low)°"
    }
}
