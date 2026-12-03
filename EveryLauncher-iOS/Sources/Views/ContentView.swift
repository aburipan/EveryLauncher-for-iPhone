import SwiftUI
import UIKit
import EventKit
import AudioToolbox

// MARK: - Glass Card Modifier
struct GlassCardStyle: ViewModifier {
    var cornerRadius: CGFloat = 24
    var highlightColor: Color = .clear

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .opacity(0.55)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(highlightColor == .clear ? Color.white.opacity(0.08) : highlightColor.opacity(0.32))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.20), radius: 12, x: 0, y: 6)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 24, highlight: Color = .clear) -> some View {
        modifier(GlassCardStyle(cornerRadius: cornerRadius, highlightColor: highlight))
    }
}

// MARK: - Calendar Manager
struct CalendarEventItem: Identifiable {
    let id: String
    let title: String
    let timeLabel: String
    let isAllDay: Bool
}

@MainActor
final class CalendarViewModel: ObservableObject {
    @Published var events: [CalendarEventItem] = []
    @Published var permissionGranted = false

    private let store = EKEventStore()

    func load() {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .authorized || status == .fullAccess {
            permissionGranted = true
            fetchUpcomingEvents()
        } else if status == .notDetermined {
            if #available(iOS 17.0, *) {
                store.requestFullAccessToEvents { granted, _ in
                    Task { @MainActor in
                        self.permissionGranted = granted
                        if granted { self.fetchUpcomingEvents() }
                    }
                }
            } else {
                store.requestAccess(to: .event) { granted, _ in
                    Task { @MainActor in
                        self.permissionGranted = granted
                        if granted { self.fetchUpcomingEvents() }
                    }
                }
            }
        }
    }

    private func fetchUpcomingEvents() {
        let now = Date()
        guard let sevenDaysLater = Calendar.current.date(byAdding: .day, value: 7, to: now) else { return }
        let predicate = store.predicateForEvents(withStart: now, end: sevenDaysLater, calendars: nil)
        let ekEvents = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }

        let timedFmt = DateFormatter()
        timedFmt.dateFormat = "M/d(E) HH:mm"

        let allDayFmt = DateFormatter()
        allDayFmt.dateFormat = "M/d(E)"

        self.events = ekEvents.prefix(20).map { ev in
            let label = ev.isAllDay ? "\(allDayFmt.string(from: ev.startDate)) · All day" : timedFmt.string(from: ev.startDate)
            return CalendarEventItem(
                id: ev.eventIdentifier ?? UUID().uuidString,
                title: ev.title?.isEmpty == false ? ev.title! : "(No title)",
                timeLabel: label,
                isAllDay: ev.isAllDay
            )
        }
    }
}

// MARK: - Main Content View
struct ContentView: View {
    @StateObject private var weatherVM = WeatherViewModel()
    @StateObject private var calendarVM = CalendarViewModel()

    @State private var currentPage = 0
    @State private var now = Date()
    @State private var isClockExpanded = false
    @State private var showAppLauncher = false

    private let clockTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private var currentHour: Int {
        Calendar.current.component(.hour, from: now)
    }

    var body: some View {
        ZStack {
            WeatherBackgroundView(
                condition: weatherVM.weather?.condition ?? .clear,
                hour: currentHour
            )

            VStack(spacing: 12) {
                TabView(selection: $currentPage) {
                    HomePageView(
                        now: now,
                        isExpanded: $isClockExpanded,
                        weatherVM: weatherVM,
                        calendarVM: calendarVM,
                        onOpenForecast: { withAnimation { currentPage = 1 } },
                        onOpenCalendar: { withAnimation { currentPage = 2 } },
                        onOpenApps: { showAppLauncher = true }
                    )
                    .tag(0)

                    ForecastPageView(weatherVM: weatherVM)
                        .tag(1)

                    CalendarPageView(calendarVM: calendarVM)
                        .tag(2)

                    ToolsPageView()
                        .tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                // Page Indicator Dots
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { index in
                        Capsule()
                            .fill(currentPage == index ? Color.white : Color.white.opacity(0.35))
                            .frame(width: currentPage == index ? 22 : 7, height: 7)
                            .animation(.easeInOut(duration: 0.2), value: currentPage)
                    }
                }
                .padding(.bottom, 10)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
        .sheet(isPresented: $showAppLauncher) {
            AppLauncherSheet()
        }
        .onReceive(clockTimer) { date in
            now = date
        }
        .onAppear {
            weatherVM.start()
            calendarVM.load()
        }
    }
}

// MARK: - Page 0: Home Page
struct HomePageView: View {
    let now: Date
    @Binding var isExpanded: Bool
    @ObservedObject var weatherVM: WeatherViewModel
    @ObservedObject var calendarVM: CalendarViewModel

    let onOpenForecast: () -> Void
    let onOpenCalendar: () -> Void
    let onOpenApps: () -> Void

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: now)
        if h >= 5 && h < 11 { return "Good morning" }
        if h >= 11 && h < 17 { return "Hello" }
        return "Good evening"
    }

    private var timeString: String {
        let fmt = DateFormatter()
        fmt.dateFormat = isExpanded ? "H:mm:ss" : "H:mm"
        return fmt.string(from: now)
    }

    private var dateString: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "EEEE, MMMM d, yyyy"
        return fmt.string(from: now)
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            Group {
                if isLandscape {
                    HStack(spacing: 24) {
                        clockSection
                            .frame(maxWidth: .infinity, alignment: .leading)
                        infoSection
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(spacing: 20) {
                        Spacer(minLength: 8)
                        clockSection
                        infoSection
                        Spacer(minLength: 8)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var clockSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(greeting)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.white.opacity(0.85))

            Text(timeString)
                .font(.system(size: isExpanded ? 64 : 84, weight: .ultraLight))
                .monospacedDigit()
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.25), radius: 8, x: 0, y: 4)
                .onTapGesture {
                    withAnimation(.spring(response: 0.3)) {
                        isExpanded.toggle()
                    }
                }

            Text(dateString)
                .font(.system(size: 17, weight: .regular))
                .foregroundColor(.white.opacity(0.85))

            Text("Tap clock to expand")
                .font(.caption)
                .foregroundColor(.white.opacity(0.5))
                .padding(.top, 2)
        }
    }

    private var infoSection: some View {
        VStack(spacing: 14) {
            // Weather Card
            Button(action: onOpenForecast) {
                HStack(spacing: 16) {
                    if let w = weatherVM.weather {
                        Image(systemName: w.condition.symbolName(isDay: w.isDay))
                            .font(.system(size: 36))
                            .symbolRenderingMode(.multicolor)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(w.currentTemp)°")
                                    .font(.system(size: 32, weight: .light))
                                Text(w.condition.label)
                                    .font(.headline)
                            }
                            Text("High \(w.todayHigh)°C / Low \(w.todayLow)°C")
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.8))
                        }
                    } else {
                        Image(systemName: "cloud.sun")
                            .font(.system(size: 30))
                        Text(weatherVM.statusMessage)
                            .font(.subheadline)
                    }
                    Spacer()
                    Text("7-day >")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.65))
                }
                .foregroundColor(.white)
                .padding(18)
                .glassCard()
            }
            .buttonStyle(.plain)

            // Next Calendar Event Card
            Button(action: onOpenCalendar) {
                HStack(spacing: 14) {
                    Image(systemName: "calendar")
                        .font(.system(size: 24))
                        .foregroundColor(.white.opacity(0.9))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Next event")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))

                        if let next = calendarVM.events.first {
                            Text(next.title)
                                .font(.headline)
                                .lineLimit(1)
                            Text(next.timeLabel)
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.8))
                        } else {
                            Text(calendarVM.permissionGranted ? "No upcoming events" : "Calendar permission required")
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.85))
                        }
                    }
                    Spacer()
                    Text("7-day >")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.65))
                }
                .foregroundColor(.white)
                .padding(18)
                .glassCard()
            }
            .buttonStyle(.plain)

            // Bottom Apps Pill Button
            HStack {
                Button(action: onOpenApps) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.grid.2x2.fill")
                        Text("Apps")
                            .fontWeight(.semibold)
                    }
                    .foregroundColor(.black.opacity(0.85))
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.white.opacity(0.92)))
                }
                Spacer()
            }
            .padding(.top, 4)
        }
    }
}

// MARK: - Page 1: Forecast Page
struct ForecastPageView: View {
    @ObservedObject var weatherVM: WeatherViewModel

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Weather for the next 24 hours")
                    .font(.headline)
                    .foregroundColor(.white)

                if let w = weatherVM.weather {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(w.hourly) { item in
                                VStack(spacing: 10) {
                                    Text(item.timeLabel)
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.8))
                                    Image(systemName: item.condition.symbolName(isDay: item.isDay))
                                        .font(.title2)
                                        .symbolRenderingMode(.multicolor)
                                    Text("\(item.temperature)°")
                                        .font(.headline)
                                        .foregroundColor(.white)
                                    Text("\(item.precipitationProbability)%")
                                        .font(.caption2)
                                        .foregroundColor(.cyan.opacity(0.9))
                                }
                                .frame(width: 68, height: 126)
                                .glassCard(cornerRadius: 18)
                            }
                        }
                    }

                    Text("7-day forecast")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.top, 6)

                    VStack(spacing: 10) {
                        ForEach(w.daily) { day in
                            HStack {
                                Text(day.dateLabel)
                                    .font(.subheadline.weight(.medium))
                                    .frame(width: 95, alignment: .leading)

                                Image(systemName: day.condition.symbolName(isDay: true))
                                    .symbolRenderingMode(.multicolor)
                                    .frame(width: 32)

                                Text("\(day.precipitationProbability)%")
                                    .font(.caption)
                                    .foregroundColor(.cyan.opacity(0.9))
                                    .frame(width: 44, alignment: .trailing)

                                Spacer()

                                Text("\(day.lowTemp)° / \(day.highTemp)°")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .glassCard(cornerRadius: 16)
                        }
                    }
                } else {
                    Text(weatherVM.statusMessage)
                        .foregroundColor(.white.opacity(0.8))
                        .padding()
                        .glassCard()
                }
            }
            .padding(.vertical, 8)
        }
    }
}

// MARK: - Page 2: Calendar Page
struct CalendarPageView: View {
    @ObservedObject var calendarVM: CalendarViewModel

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Upcoming events")
                    .font(.title3.weight(.semibold))
                    .foregroundColor(.white)

                if calendarVM.events.isEmpty {
                    Text(calendarVM.permissionGranted ? "No events in the next 7 days" : "Calendar permission is required")
                        .foregroundColor(.white.opacity(0.8))
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard()
                } else {
                    ForEach(calendarVM.events) { event in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.title)
                                .font(.headline)
                                .foregroundColor(.white)
                            Text(event.timeLabel)
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.75))
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(cornerRadius: 18)
                    }
                }
            }
            .padding(.vertical, 8)
        }
    }
}

// MARK: - Page 3: Timer & Stopwatch Tools
struct ToolsPageView: View {
    @State private var remainingSeconds: Int = 300
    @State private var initialSeconds: Int = 300
    @State private var timerRunning = false
    @State private var timerDone = false

    @State private var swTenths: Int = 0
    @State private var swRunning = false

    private let tick = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
    @State private var subTickCount = 0

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                // Timer Card
                VStack(spacing: 14) {
                    HStack {
                        Text("Timer")
                            .font(.headline)
                            .foregroundColor(.white.opacity(0.85))
                        Spacer()
                    }

                    Text(formatTimer(remainingSeconds))
                        .font(.system(size: 52, weight: .thin))
                        .monospacedDigit()
                        .foregroundColor(.white)

                    // Presets
                    HStack(spacing: 8) {
                        ForEach([1, 3, 5, 10, 15], id: \.self) { min in
                            Button("\(min)m") {
                                timerRunning = false
                                timerDone = false
                                initialSeconds = min * 60
                                remainingSeconds = min * 60
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                        }
                    }

                    HStack(spacing: 12) {
                        Button(timerRunning ? "Pause" : "Start") {
                            if remainingSeconds > 0 {
                                timerDone = false
                                timerRunning.toggle()
                            }
                        }
                        .buttonStyle(PillActionButtonStyle(isPrimary: true))

                        Button("Reset") {
                            timerRunning = false
                            timerDone = false
                            remainingSeconds = initialSeconds
                        }
                        .buttonStyle(PillActionButtonStyle(isPrimary: false))
                    }
                }
                .padding(20)
                .glassCard(highlight: timerDone ? .red : .clear)

                // Stopwatch Card
                VStack(spacing: 14) {
                    HStack {
                        Text("Stopwatch")
                            .font(.headline)
                            .foregroundColor(.white.opacity(0.85))
                        Spacer()
                    }

                    Text(formatStopwatch(swTenths))
                        .font(.system(size: 48, weight: .thin))
                        .monospacedDigit()
                        .foregroundColor(.white)

                    HStack(spacing: 12) {
                        Button(swRunning ? "Pause" : "Start") {
                            swRunning.toggle()
                        }
                        .buttonStyle(PillActionButtonStyle(isPrimary: true))

                        Button("Reset") {
                            swRunning = false
                            swTenths = 0
                        }
                        .buttonStyle(PillActionButtonStyle(isPrimary: false))
                    }
                }
                .padding(20)
                .glassCard()
            }
            .padding(.vertical, 8)
        }
        .onReceive(tick) { _ in
            if swRunning {
                swTenths += 1
            }
            subTickCount += 1
            if subTickCount >= 10 {
                subTickCount = 0
                if timerRunning && remainingSeconds > 0 {
                    remainingSeconds -= 1
                    if remainingSeconds == 0 {
                        timerRunning = false
                        timerDone = true
                        AudioServicesPlaySystemSound(1005)
                    }
                }
            }
        }
    }

    private func formatTimer(_ total: Int) -> String {
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    private func formatStopwatch(_ tenths: Int) -> String {
        let totalSec = tenths / 10
        let t = tenths % 10
        let m = totalSec / 60
        let s = totalSec % 60
        return String(format: "%d:%02d.%d", m, s, t)
    }
}

struct PillActionButtonStyle: ButtonStyle {
    let isPrimary: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundColor(isPrimary ? .black : .white)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .background(Capsule().fill(isPrimary ? Color.white : Color.white.opacity(0.2)))
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
    }
}

// MARK: - App Launcher Sheet (iOS URL Scheme Shortcuts)
struct AppShortcut: Identifiable {
    let id = UUID()
    let name: String
    let icon: String
    let urlScheme: String
}

struct AppLauncherSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private let shortcuts: [AppShortcut] = [
        AppShortcut(name: "Safari", icon: "safari.fill", urlScheme: "https://www.google.com"),
        AppShortcut(name: "Maps", icon: "map.fill", urlScheme: "maps://"),
        AppShortcut(name: "Calendar", icon: "calendar", urlScheme: "calshow://"),
        AppShortcut(name: "Photos", icon: "photo.fill.on.rectangle.fill", urlScheme: "photos-redirect://"),
        AppShortcut(name: "Music", icon: "music.note", urlScheme: "music://"),
        AppShortcut(name: "Mail", icon: "envelope.fill", urlScheme: "mailto:"),
        AppShortcut(name: "Notes", icon: "note.text", urlScheme: "mobilenotes://"),
        AppShortcut(name: "Settings", icon: "gear", urlScheme: UIApplication.openSettingsURLString)
    ]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 4)

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(shortcuts) { item in
                        Button {
                            if let url = URL(string: item.urlScheme) {
                                openURL(url)
                            }
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 28))
                                    .foregroundColor(.white)
                                    .frame(width: 56, height: 56)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.15)))
                                Text(item.name)
                                    .font(.caption)
                                    .foregroundColor(.white)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(Color(red: 0.08, green: 0.11, blue: 0.18).ignoresSafeArea())
            .navigationTitle("Apps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
