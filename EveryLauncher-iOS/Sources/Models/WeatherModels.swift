import Foundation
import CoreLocation
import SwiftUI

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
        switch self {
        case .clear: return "晴れ"
        case .partlyCloudy: return "晴れ時々曇り"
        case .cloudy: return "曇り"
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
        case .partlyCloudy: return isDay ? "⛅️" : "☁️"
        case .cloudy: return "☁️"
        case .fog: return "🌫️"
        case .drizzle: return "🌦️"
        case .rain: return "🌧️"
        case .snow: return "❄️"
        case .storm: return "⛈️"
        }
    }

    func symbolName(isDay: Bool) -> String {
        switch self {
        case .clear: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case .partlyCloudy: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case .cloudy: return "cloud.fill"
        case .fog: return "cloud.fog.fill"
        case .drizzle: return "cloud.drizzle.fill"
        case .rain: return "cloud.rain.fill"
        case .snow: return "cloud.snow.fill"
        case .storm: return "cloud.bolt.rain.fill"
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
    let cloudCover: Int
    let windSpeed: Double
    let windDirection: Double
    let sunrise: Date?
    let sunset: Date?
    let todayHigh: Int
    let todayLow: Int
    let hourly: [HourForecast]
    let daily: [DayForecast]
}

@MainActor
final class WeatherViewModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var weather: WeatherData?
    @Published var statusMessage: String = "天気を読み込み中..."
    @Published var isRefreshing: Bool = false
    @Published var lastUpdatedDate: Date?

    private let locationManager = CLLocationManager()
    private var hasFetched = false
    private var lastCoordinate: CLLocationCoordinate2D?
    private var autoRefreshTask: Task<Void, Never>?
    private static let quarterHourSeconds: TimeInterval = 15 * 60

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    deinit {
        autoRefreshTask?.cancel()
    }

    var lastUpdatedText: String? {
        guard let date = lastUpdatedDate else { return nil }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ja_JP")
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }

    private static func quarterHourBucket(for date: Date) -> Int {
        Int(floor(date.timeIntervalSince1970 / quarterHourSeconds))
    }

    private static func nextQuarterHourDate(after date: Date) -> Date {
        let currentBucket = floor(date.timeIntervalSince1970 / quarterHourSeconds)
        return Date(timeIntervalSince1970: (currentBucket + 1.0) * quarterHourSeconds)
    }

    func start() {
        startAutoRefreshLoop()
        requestWeatherUpdate(forceLocation: true)
    }

    func refresh() {
        guard !isRefreshing else { return }
        requestWeatherUpdate(forceLocation: true)
    }

    func refreshIfNeeded() {
        guard !isRefreshing else { return }
        if let last = lastUpdatedDate,
           Self.quarterHourBucket(for: last) == Self.quarterHourBucket(for: Date()) {
            return
        }
        requestWeatherUpdate(forceLocation: true)
    }

    private func startAutoRefreshLoop() {
        guard autoRefreshTask == nil else { return }
        autoRefreshTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let now = Date()
                let nextDate = Self.nextQuarterHourDate(after: now)
                let delay = max(0.2, nextDate.timeIntervalSince(now))
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard !Task.isCancelled, let self else { break }

                let remaining = nextDate.timeIntervalSinceNow
                if remaining > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
                    guard !Task.isCancelled else { break }
                }

                self.requestWeatherUpdate(forceLocation: true)
            }
        }
    }

    private func requestWeatherUpdate(forceLocation: Bool) {
        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if status == .authorizedWhenInUse || status == .authorizedAlways {
            isRefreshing = true
            if let coord = lastCoordinate {
                Task { await fetchWeather(lat: coord.latitude, lon: coord.longitude) }
            }
            if forceLocation {
                locationManager.requestLocation()
            }
        } else {
            Task { await fetchWeather(lat: 35.6762, lon: 139.6503) }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            let status = manager.authorizationStatus
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                isRefreshing = true
                manager.requestLocation()
            } else if status != .notDetermined && !hasFetched {
                await fetchWeather(lat: 35.6762, lon: 139.6503)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            self.lastCoordinate = loc.coordinate
            await fetchWeather(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if let coord = lastCoordinate {
                await fetchWeather(lat: coord.latitude, lon: coord.longitude)
            } else if !hasFetched {
                await fetchWeather(lat: 35.6762, lon: 139.6503)
            } else {
                self.isRefreshing = false
            }
        }
    }

    func fetchWeather(lat: Double, lon: Double) async {
        hasFetched = true
        isRefreshing = true
        defer { isRefreshing = false }

        let urlString = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,is_day,cloud_cover,wind_speed_10m,wind_direction_10m&hourly=temperature_2m,weather_code,precipitation_probability,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset&forecast_days=7&timezone=auto"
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
                let hourStr = rawTime.count >= 16 ? String(rawTime.suffix(5)) : rawTime
                hourlyList.append(
                    HourForecast(
                        timeLabel: hourStr,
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
            outFmt.dateFormat = "M/d(E)"

            let sunFmt = DateFormatter()
            sunFmt.locale = Locale(identifier: "en_US_POSIX")
            sunFmt.dateFormat = "yyyy-MM-dd'T'HH:mm"

            let sunriseDate = decoded.daily.sunrise?.first.flatMap { sunFmt.date(from: $0) }
            let sunsetDate = decoded.daily.sunset?.first.flatMap { sunFmt.date(from: $0) }

            var dailyList: [DayForecast] = []
            for i in 0..<decoded.daily.time.count {
                let label: String
                if i == 0 {
                    label = "今日"
                } else if i == 1 {
                    label = "明日"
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

            let fallbackCloud: Int = {
                switch currentCondition {
                case .clear: return 5
                case .partlyCloudy: return 38
                case .cloudy, .fog: return 82
                case .drizzle, .rain, .snow, .storm: return 95
                }
            }()

            self.weather = WeatherData(
                currentTemp: Int(decoded.current.temperature_2m.rounded()),
                condition: currentCondition,
                isDay: isDay,
                cloudCover: decoded.current.cloud_cover ?? fallbackCloud,
                windSpeed: decoded.current.wind_speed_10m ?? 8.0,
                windDirection: decoded.current.wind_direction_10m ?? 180.0,
                sunrise: sunriseDate,
                sunset: sunsetDate,
                todayHigh: dailyList.first?.highTemp ?? 0,
                todayLow: dailyList.first?.lowTemp ?? 0,
                hourly: hourlyList,
                daily: dailyList
            )
            self.lastUpdatedDate = Date()
        } catch {
            self.statusMessage = "天気を取得できませんでした"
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
        let cloud_cover: Int?
        let wind_speed_10m: Double?
        let wind_direction_10m: Double?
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
        let sunrise: [String]?
        let sunset: [String]?
    }
}
