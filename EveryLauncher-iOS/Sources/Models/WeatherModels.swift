import Foundation
import CoreLocation
import SwiftUI

enum AppStrings {
    static var isJapanese: Bool {
        Locale.preferredLanguages.first?.hasPrefix("ja") == true
    }

    static func greeting(hour: Int) -> String {
        if hour >= 5 && hour < 10 {
            return isJapanese ? "おはようございます" : "Good morning"
        } else if hour >= 10 && hour < 18 {
            return isJapanese ? "こんにちは" : "Hello"
        } else {
            return isJapanese ? "こんばんは" : "Good evening"
        }
    }

    static var apps: String { isJapanese ? "アプリ" : "Apps" }
    static var close: String { isJapanese ? "閉じる" : "Close" }
    static var settings: String { isJapanese ? "設定" : "Settings" }
    static var openAlarm: String { isJapanese ? "アラームを開く" : "Open alarm" }
    static var tapForForecast: String { isJapanese ? "タップで7日間の予報" : "Tap for 7-day forecast" }
    static var tapForCalendar: String { isJapanese ? "タップで7日間の予定" : "Tap for 7-day calendar" }
    static var tapToExpand: String { isJapanese ? "タップで拡大" : "Tap to expand" }
    static var nextEvent: String { isJapanese ? "次の予定" : "Next event" }
    static var noEvents: String { isJapanese ? "予定はありません" : "No events" }
    static var noEvents7Days: String { isJapanese ? "今後7日間の予定はありません" : "No events in the next 7 days" }
    static var upcomingEvents: String { isJapanese ? "今後7日間の予定" : "Upcoming events" }
    static var calendarPermissionRequired: String { isJapanese ? "カレンダーの許可が必要です" : "Calendar permission is required" }
    static var loadingWeather: String { isJapanese ? "天気を取得中…" : "Loading weather…" }
    static var unableToGetWeather: String { isJapanese ? "天気を取得できません" : "Unable to get weather" }
    static var weatherNext24Hours: String { isJapanese ? "今後24時間の天気" : "Weather for the next 24 hours" }
    static var forecast7Days: String { isJapanese ? "7日間の天気予報" : "7-day forecast" }
    static var today: String { isJapanese ? "今日" : "Today" }
    static var tomorrow: String { isJapanese ? "明日" : "Tomorrow" }
    static var now: String { isJapanese ? "現在" : "Now" }
    static var noTitle: String { isJapanese ? "(タイトルなし)" : "(No title)" }
    static var allDay: String { isJapanese ? "終日" : "All day" }

    // Timer & Stopwatch
    static var timer: String { isJapanese ? "タイマー" : "Timer" }
    static var stopwatch: String { isJapanese ? "ストップウォッチ" : "Stopwatch" }
    static var start: String { isJapanese ? "開始" : "Start" }
    static var pause: String { isJapanese ? "一時停止" : "Pause" }
    static var resume: String { isJapanese ? "再開" : "Resume" }
    static var stop: String { isJapanese ? "停止" : "Stop" }
    static var reset: String { isJapanese ? "リセット" : "Reset" }
    static var setTime: String { isJapanese ? "時間を設定" : "Set time" }
    static var timerDuration: String { isJapanese ? "タイマーの時間" : "Timer duration" }
    static var set: String { isJapanese ? "セット" : "Set" }
    static var cancel: String { isJapanese ? "キャンセル" : "Cancel" }
    static var hoursUnit: String { isJapanese ? "時間" : "Hours" }
    static var minutesUnit: String { isJapanese ? "分" : "Minutes" }
    static var secondsUnit: String { isJapanese ? "秒" : "Seconds" }

    static func minutesPreset(_ m: Int) -> String {
        isJapanese ? "\(m)分" : "\(m) min"
    }

    static func highLow(high: Int, low: Int) -> String {
        isJapanese ? "最高 \(high)°C / 最低 \(low)°C" : "High \(high)°C / Low \(low)°C"
    }
}

enum WeatherCondition: String {
    case clear, partlyCloudy, cloudy, fog, drizzle, rain, snow, storm

    static func from(wmoCode: Int) -> WeatherCondition {
        switch wmoCode {
        case 0:
            return .clear
        case 1, 2:
            return .partlyCloudy
        case 3:
            return .cloudy
        case 45, 48:
            return .fog
        case 51...59:
            return .drizzle
        case 61...67, 80...82:
            return .rain
        case 71...77, 85, 86:
            return .snow
        case 95...99:
            return .storm
        default:
            return .clear
        }
    }

    var label: String {
        let ja = AppStrings.isJapanese
        switch self {
        case .clear: return ja ? "晴れ" : "Sunny"
        case .partlyCloudy: return ja ? "晴れ時々くもり" : "Partly cloudy"
        case .cloudy: return ja ? "くもり" : "Cloudy"
        case .fog: return ja ? "霧" : "Fog"
        case .drizzle: return ja ? "霧雨" : "Drizzle"
        case .rain: return ja ? "雨" : "Rain"
        case .snow: return ja ? "雪" : "Snow"
        case .storm: return ja ? "雷雨" : "Thunderstorm"
        }
    }

    func emoji(isDay: Bool) -> String {
        switch self {
        case .clear: return isDay ? "☀️" : "🌙"
        case .partlyCloudy: return "🌤"
        case .cloudy: return "☁️"
        case .fog: return "🌫"
        case .drizzle: return "🌦"
        case .rain: return "🌧"
        case .snow: return "❄️"
        case .storm: return "⛈"
        }
    }
}

struct HourForecast: Identifiable {
    let id = UUID()
    let timeLabel: String
    let temperature: Int
    let condition: WeatherCondition
    let precipitationProbability: Int
    let isDay: Bool
}

struct DayForecast: Identifiable {
    let id = UUID()
    let dateLabel: String
    let condition: WeatherCondition
    let highTemp: Int
    let lowTemp: Int
    let precipitationProbability: Int
}

struct WeatherData {
    let currentTemp: Int
    let condition: WeatherCondition
    let isDay: Bool
    let todayHigh: Int
    let todayLow: Int
    let hourly: [HourForecast]
    let daily: [DayForecast]
}

@MainActor
final class WeatherViewModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var weather: WeatherData?
    @Published var statusMessage: String = AppStrings.loadingWeather

    private let locationManager = CLLocationManager()
    private var hasFetched = false

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func start() {
        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if status == .authorizedWhenInUse || status == .authorizedAlways {
            locationManager.requestLocation()
        } else {
            Task { await fetchWeather(lat: 35.6762, lon: 139.6503) }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            let status = manager.authorizationStatus
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                manager.requestLocation()
            } else if status != .notDetermined && !hasFetched {
                await fetchWeather(lat: 35.6762, lon: 139.6503)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            await fetchWeather(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if !hasFetched {
                await fetchWeather(lat: 35.6762, lon: 139.6503)
            }
        }
    }

    func fetchWeather(lat: Double, lon: Double) async {
        hasFetched = true
        let urlString = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,is_day&hourly=temperature_2m,weather_code,precipitation_probability,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&forecast_days=7&timezone=auto"
        guard let url = URL(string: urlString) else { return }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)

            let currentCondition = WeatherCondition.from(wmoCode: decoded.current.weather_code)
            let isDay = decoded.current.is_day == 1

            let nowHourPrefix = String(decoded.current.time.prefix(13))
            let startIndex = decoded.hourly.time.firstIndex(where: { $0.hasPrefix(nowHourPrefix) }) ?? 0
            let endIndex = min(startIndex + 24, decoded.hourly.time.count)

            var hourlyList: [HourForecast] = []
            for i in startIndex..<endIndex {
                let rawTime = decoded.hourly.time[i]
                let hourNum = Int(rawTime.dropFirst(11).prefix(2)) ?? 0
                let hourLabel: String
                if i == startIndex {
                    hourLabel = AppStrings.now
                } else {
                    hourLabel = AppStrings.isJapanese ? "\(hourNum)時" : "\(hourNum):00"
                }

                hourlyList.append(
                    HourForecast(
                        timeLabel: hourLabel,
                        temperature: Int(decoded.hourly.temperature_2m[i].rounded()),
                        condition: WeatherCondition.from(wmoCode: decoded.hourly.weather_code[i]),
                        precipitationProbability: decoded.hourly.precipitation_probability[i],
                        isDay: decoded.hourly.is_day[i] == 1
                    )
                )
            }

            let inputFmt = DateFormatter()
            inputFmt.dateFormat = "yyyy-MM-dd"
            let outFmt = DateFormatter()
            outFmt.dateFormat = AppStrings.isJapanese ? "M月d日 (E)" : "MMM d (EEE)"

            var dailyList: [DayForecast] = []
            for i in 0..<decoded.daily.time.count {
                let label: String
                if i == 0 {
                    label = AppStrings.today
                } else if i == 1 {
                    label = AppStrings.tomorrow
                } else if let date = inputFmt.date(from: decoded.daily.time[i]) {
                    label = outFmt.string(from: date)
                } else {
                    label = decoded.daily.time[i]
                }

                dailyList.append(
                    DayForecast(
                        dateLabel: label,
                        condition: WeatherCondition.from(wmoCode: decoded.daily.weather_code[i]),
                        highTemp: Int(decoded.daily.temperature_2m_max[i].rounded()),
                        lowTemp: Int(decoded.daily.temperature_2m_min[i].rounded()),
                        precipitationProbability: decoded.daily.precipitation_probability_max[i]
                    )
                )
            }

            self.weather = WeatherData(
                currentTemp: Int(decoded.current.temperature_2m.rounded()),
                condition: currentCondition,
                isDay: isDay,
                todayHigh: dailyList.first?.highTemp ?? 0,
                todayLow: dailyList.first?.lowTemp ?? 0,
                hourly: hourlyList,
                daily: dailyList
            )
        } catch {
            self.statusMessage = AppStrings.unableToGetWeather
        }
    }
}

private struct OpenMeteoResponse: Decodable {
    let current: CurrentBlock
    let hourly: HourlyBlock
    let daily: DailyBlock

    struct CurrentBlock: Decodable {
        let time: String
        let temperature_2m: Double
        let weather_code: Int
        let is_day: Int
    }

    struct HourlyBlock: Decodable {
        let time: [String]
        let temperature_2m: [Double]
        let weather_code: [Int]
        let precipitation_probability: [Int]
        let is_day: [Int]
    }

    struct DailyBlock: Decodable {
        let time: [String]
        let weather_code: [Int]
        let temperature_2m_max: [Double]
        let temperature_2m_min: [Double]
        let precipitation_probability_max: [Int]
    }
}
