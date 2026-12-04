import Foundation
import CoreLocation
import SwiftUI

enum AppStrings {
    static func greeting(hour: Int) -> String {
        if hour >= 5 && hour < 10 {
            return "おはようございます"
        } else if hour >= 10 && hour < 18 {
            return "こんにちは"
        } else {
            return "こんばんは"
        }
    }

    static let apps = "アプリ"
    static let close = "閉じる"
    static let settings = "設定"
    static let openAlarm = "アラームを開く"
    static let tapForForecast = "タップで7日間の予報"
    static let tapForCalendar = "タップで7日間の予定"
    static let tapToExpand = "タップで拡大"
    static let nextEvent = "次の予定"
    static let noEvents = "予定はありません"
    static let noEvents7Days = "今後7日間の予定はありません"
    static let upcomingEvents = "今後7日間の予定"
    static let calendarPermissionRequired = "カレンダーの許可が必要です"
    static let loadingWeather = "天気を取得中…"
    static let unableToGetWeather = "天気を取得できません"
    static let weatherNext24Hours = "今後24時間の天気"
    static let forecast7Days = "7日間の天気予報"
    static let today = "今日"
    static let tomorrow = "明日"
    static let now = "現在"
    static let noTitle = "(タイトルなし)"
    static let allDay = "終日"

    static let timer = "タイマー"
    static let stopwatch = "ストップウォッチ"
    static let start = "開始"
    static let pause = "一時停止"
    static let resume = "再開"
    static let stop = "停止"
    static let reset = "リセット"
    static let setTime = "時間を設定"
    static let timerDuration = "タイマーの時間"
    static let set = "セット"
    static let cancel = "キャンセル"
    static let hoursUnit = "時間"
    static let minutesUnit = "分"
    static let secondsUnit = "秒"

    static func minutesPreset(_ m: Int) -> String {
        "\(m)分"
    }

    static func highLow(high: Int, low: Int) -> String {
        "最高 \(high)°C / 最低 \(low)°C"
    }
}

enum WeatherCondition: String {
    case clear, partlyCloudy, cloudy, fog, drizzle, rain, snow, storm

    static func from(wmoCode: Int) -> WeatherCondition {
        switch wmoCode {
        case 0: return .clear
        case 1, 2: return .partlyCloudy
        case 3: return .cloudy
        case 45, 48: return .fog
        case 51...59: return .drizzle
        case 61...67, 80...82: return .rain
        case 71...77, 85, 86: return .snow
        case 95...99: return .storm
        default: return .clear
        }
    }

    var label: String {
        switch self {
        case .clear: return "晴れ"
        case .partlyCloudy: return "晴れ時々くもり"
        case .cloudy: return "くもり"
        case .fog: return "霧"
        case .drizzle: return "霧雨"
        case .rain: return "雨"
        case .snow: return "雪"
        case .storm: return "雷雨"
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
                let hourLabel = (i == startIndex) ? AppStrings.now : "\(hourNum)時"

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

            let jaLocale = Locale(identifier: "ja_JP")
            let inputFmt = DateFormatter()
            inputFmt.locale = Locale(identifier: "en_US_POSIX")
            inputFmt.dateFormat = "yyyy-MM-dd"

            let outFmt = DateFormatter()
            outFmt.locale = jaLocale
            outFmt.dateFormat = "M月d日 (E)"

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
