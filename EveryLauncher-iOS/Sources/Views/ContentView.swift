import SwiftUI
import UIKit
import EventKit
import AudioToolbox

// MARK: - Glass Card Modifier (Android版 UiColors準拠: argb(38,255,255,255) + stroke argb(51,255,255,255))
struct GlassCardStyle: ViewModifier {
    var cornerRadius: CGFloat = 28
    var highlightColor: Color = .clear

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .opacity(0.45)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(highlightColor == .clear ? Color.white.opacity(0.15) : highlightColor.opacity(0.45))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.20), lineWidth: 1)
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 28, highlight: Color = .clear) -> some View {
        modifier(GlassCardStyle(cornerRadius: cornerRadius, highlightColor: highlight))
    }
}

// MARK: - Pill Button Style (Android版 LauncherActivity.pill準拠)
struct LauncherPillStyle: ButtonStyle {
    enum Mode { case standard, primary, compact }
    var mode: Mode = .standard

    func makeBody(configuration: Configuration) -> some View {
        let isPrimary = mode == .primary
        let hPad: CGFloat = mode == .primary ? 36 : (mode == .compact ? 18 : 24)
        let vPad: CGFloat = mode == .primary ? 14 : (mode == .compact ? 8 : 12)
        let fontSize: CGFloat = mode == .primary ? 22 : (mode == .compact ? 13 : 16)

        configuration.label
            .font(.system(size: fontSize, weight: .medium))
            .foregroundColor(isPrimary ? Color(red: 24/255, green: 48/255, blue: 16/255) : .white)
            .padding(.horizontal, hPad)
            .padding(.vertical, vPad)
            .background(
                Capsule()
                    .fill(isPrimary ? Color.white.opacity(0.95) : Color.white.opacity(0.16))
            )
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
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
            let label = ev.isAllDay
                ? "\(allDayFmt.string(from: ev.startDate)) \(AppStrings.allDay)"
                : timedFmt.string(from: ev.startDate)
            return CalendarEventItem(
                id: ev.eventIdentifier ?? UUID().uuidString,
                title: ev.title?.isEmpty == false ? ev.title! : AppStrings.noTitle,
                timeLabel: label,
                isAllDay: ev.isAllDay
            )
        }
    }
}

// MARK: - Timer & Stopwatch Controller (Android版 TimerController完全再現)
@MainActor
final class TimerControllerModel: ObservableObject {
    enum TimerState { case idle, running, paused, done }

    @Published var timerState: TimerState = .idle
    @Published var timerDurationSeconds: Int = 300
    @Published var timerRemainingSeconds: Int = 300

    @Published var stopwatchRunning: Bool = false
    @Published var stopwatchTenths: Int = 0

    @Published var showDurationPicker: Bool = false
    @Published var pickerHours: Int = 0
    @Published var pickerMinutes: Int = 5
    @Published var pickerSeconds: Int = 0

    private var subTick = 0
    private var alarmTick = 0

    func tickTenth() {
        if stopwatchRunning {
            stopwatchTenths += 1
        }
        subTick += 1
        if subTick >= 10 {
            subTick = 0
            if timerState == .running && timerRemainingSeconds > 0 {
                timerRemainingSeconds -= 1
                if timerRemainingSeconds == 0 {
                    timerState = .done
                    alarmTick = 0
                    AudioServicesPlaySystemSound(1005)
                }
            } else if timerState == .done {
                alarmTick += 1
                if alarmTick % 2 == 0 && alarmTick <= 60 {
                    AudioServicesPlaySystemSound(1005)
                }
            }
        }
    }

    func openPicker() {
        let total = timerState == .idle ? timerDurationSeconds : timerRemainingSeconds
        pickerHours = total / 3600
        pickerMinutes = (total % 3600) / 60
        pickerSeconds = total % 60
        showDurationPicker = true
    }

    func applyPickerDuration(startImmediately: Bool) {
        let total = max(1, pickerHours * 3600 + pickerMinutes * 60 + pickerSeconds)
        setPreset(seconds: total, startImmediately: startImmediately)
        showDurationPicker = false
    }

    func setPreset(seconds: Int, startImmediately: Bool = false) {
        timerDurationSeconds = seconds
        timerRemainingSeconds = seconds
        timerState = startImmediately ? .running : .idle
    }

    func primaryAction() {
        switch timerState {
        case .idle, .paused:
            if timerRemainingSeconds > 0 {
                timerState = .running
            }
        case .running:
            timerState = .paused
        case .done:
            stopAndReset()
        }
    }

    func secondaryAction() {
        stopAndReset()
    }

    func stopAndReset() {
        timerState = .idle
        timerRemainingSeconds = timerDurationSeconds
    }

    func toggleStopwatch() {
        stopwatchRunning.toggle()
    }

    func resetStopwatch() {
        stopwatchRunning = false
        stopwatchTenths = 0
    }

    func formatTimer() -> String {
        let total = timerRemainingSeconds
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    func formatStopwatch() -> String {
        let totalSec = stopwatchTenths / 10
        let t = stopwatchTenths % 10
        let h = totalSec / 3600
        let m = (totalSec % 3600) / 60
        let s = totalSec % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d.%d", h, m, s, t)
        }
        return String(format: "%d:%02d.%d", m, s, t)
    }
}

// MARK: - Active Fullscreen Overlay Types (Android版 showOverlay / closeExpanded再現)
enum ActiveOverlay: Equatable {
    case clock
    case forecast7Days
    case expandedStopwatch
    case expandedTimer
}

// MARK: - Main Content View
struct ContentView: View {
    @StateObject private var weatherVM = WeatherViewModel()
    @StateObject private var calendarVM = CalendarViewModel()
    @StateObject private var timerModel = TimerControllerModel()

    // Android版準拠ページ順: 0=Home, 1=Calendar, 2=Tools(Stopwatch/Timer), 3=24h Forecast
    @State private var currentPage = 0
    @State private var now = Date()
    @State private var activeOverlay: ActiveOverlay? = nil
    @State private var showAppLauncher = false

    private let fastTimer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    private var currentHour: Int {
        Calendar.current.component(.hour, from: now)
    }

    var body: some View {
        ZStack {
            WeatherBackgroundView(
                condition: weatherVM.weather?.condition ?? .clear,
                hour: currentHour
            )

            VStack(spacing: 10) {
                TabView(selection: $currentPage) {
                    HomePageView(
                        now: now,
                        weatherVM: weatherVM,
                        calendarVM: calendarVM,
                        onOpenClock: {
                            withAnimation(.easeOut(duration: 0.28)) { activeOverlay = .clock }
                        },
                        onOpenForecast: {
                            withAnimation(.easeOut(duration: 0.28)) { activeOverlay = .forecast7Days }
                        },
                        onOpenCalendar: {
                            withAnimation { currentPage = 1 }
                        },
                        onOpenApps: {
                            showAppLauncher = true
                        }
                    )
                    .tag(0)

                    CalendarPageView(calendarVM: calendarVM)
                        .tag(1)

                    ToolsPageView(
                        timerModel: timerModel,
                        onExpandStopwatch: {
                            withAnimation(.easeOut(duration: 0.28)) { activeOverlay = .expandedStopwatch }
                        },
                        onExpandTimer: {
                            withAnimation(.easeOut(duration: 0.28)) { activeOverlay = .expandedTimer }
                        }
                    )
                    .tag(2)

                    ForecastHourlyPageView(weatherVM: weatherVM)
                        .tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .opacity(activeOverlay == nil ? 1 : 0)

                // Page Indicator Dots (Android版 LauncherActivity.updateDots準拠)
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { index in
                        Capsule()
                            .fill(currentPage == index ? Color.white : Color.white.opacity(0.35))
                            .frame(width: currentPage == index ? 22 : 8, height: 8)
                            .animation(.easeInOut(duration: 0.2), value: currentPage)
                    }
                }
                .padding(.bottom, 14)
                .opacity(activeOverlay == nil ? 1 : 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            // Fullscreen Overlay (Android版 LauncherActivity.showOverlay + Closeピルボタン)
            if let overlay = activeOverlay {
                OverlayContainerView(
                    overlay: overlay,
                    now: now,
                    weatherVM: weatherVM,
                    timerModel: timerModel,
                    onClose: {
                        withAnimation(.easeIn(duration: 0.22)) {
                            activeOverlay = nil
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(10)
            }
        }
        .sheet(isPresented: $showAppLauncher) {
            AppLauncherSheet()
        }
        .sheet(isPresented: $timerModel.showDurationPicker) {
            TimerDurationPickerSheet(timerModel: timerModel)
                .presentationDetents([.medium])
        }
        .onReceive(fastTimer) { date in
            now = date
            timerModel.tickTenth()
        }
        .onAppear {
            weatherVM.start()
            calendarVM.load()
        }
    }
}

// MARK: - Fullscreen Overlay View
struct OverlayContainerView: View {
    let overlay: ActiveOverlay
    let now: Date
    @ObservedObject var weatherVM: WeatherViewModel
    @ObservedObject var timerModel: TimerControllerModel
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(0.38)
                .ignoresSafeArea()

            VStack {
                Spacer()
                switch overlay {
                case .clock:
                    ExpandedClockContent(now: now)
                case .forecast7Days:
                    Expanded7DayForecastContent(weatherVM: weatherVM)
                case .expandedStopwatch:
                    ExpandedStopwatchContent(timerModel: timerModel)
                case .expandedTimer:
                    ExpandedTimerContent(timerModel: timerModel)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, 64)
            .padding(.bottom, 24)

            Button(AppStrings.close) {
                onClose()
            }
            .buttonStyle(LauncherPillStyle(mode: .standard))
            .padding(.top, 24)
            .padding(.trailing, 24)
        }
    }
}

struct ExpandedClockContent: View {
    let now: Date

    private var timeStr: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "H:mm"
        return fmt.string(from: now)
    }

    private var dateStr: String {
        let fmt = DateFormatter()
        fmt.dateFormat = AppStrings.isJapanese ? "yyyy年M月d日 EEEE" : "EEEE, MMMM d, yyyy"
        return fmt.string(from: now)
    }

    var body: some View {
        VStack(spacing: 12) {
            Text(timeStr)
                .font(.system(size: 132, weight: .ultraLight))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(.white)

            Text(dateStr)
                .font(.system(size: 26, weight: .light))
                .foregroundColor(.white.opacity(0.9))
        }
    }
}

struct Expanded7DayForecastContent: View {
    @ObservedObject var weatherVM: WeatherViewModel

    var body: some View {
        VStack(spacing: 20) {
            Text(AppStrings.forecast7Days)
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(.white)

            if let w = weatherVM.weather, !w.daily.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(w.daily.enumerated()), id: \.element.id) { index, day in
                            VStack(spacing: 10) {
                                Text(day.dateLabel)
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)

                                Text(day.condition.emoji(isDay: true))
                                    .font(.system(size: 38))

                                Text(day.condition.label)
                                    .font(.system(size: 13))
                                    .foregroundColor(.white.opacity(0.85))
                                    .lineLimit(1)

                                Text("\(day.highTemp)°C")
                                    .font(.system(size: 28, weight: .light))
                                    .foregroundColor(.white)

                                Text("\(day.lowTemp)°C")
                                    .font(.system(size: 20, weight: .light))
                                    .foregroundColor(.white.opacity(0.75))

                                Text("💧\(day.precipitationProbability)%")
                                    .font(.system(size: 14))
                                    .foregroundColor(.white.opacity(0.85))
                            }
                            .padding(.vertical, 20)
                            .padding(.horizontal, 12)
                            .frame(width: 118)
                            .glassCard(
                                cornerRadius: 24,
                                highlight: index == 0 ? Color.white.opacity(0.28) : .clear
                            )
                        }
                    }
                    .padding(.horizontal, 4)
                }
            } else {
                Text(weatherVM.statusMessage)
                    .font(.system(size: 20, weight: .light))
                    .foregroundColor(.white.opacity(0.85))
            }
        }
    }
}

struct ExpandedStopwatchContent: View {
    @ObservedObject var timerModel: TimerControllerModel

    var body: some View {
        VStack(spacing: 28) {
            Text(AppStrings.stopwatch)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.white.opacity(0.85))

            Text(timerModel.formatStopwatch())
                .font(.system(size: 104, weight: .ultraLight))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(.white)

            HStack(spacing: 16) {
                Button(timerModel.stopwatchRunning ? AppStrings.pause : AppStrings.start) {
                    timerModel.toggleStopwatch()
                }
                .buttonStyle(LauncherPillStyle(mode: .primary))

                Button(AppStrings.reset) {
                    timerModel.resetStopwatch()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))
            }
        }
    }
}

struct ExpandedTimerContent: View {
    @ObservedObject var timerModel: TimerControllerModel

    private let alertColor = Color(red: 138/255, green: 128/255, blue: 1.0)

    var body: some View {
        VStack(spacing: 24) {
            Text(AppStrings.timer)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.white.opacity(0.85))

            Text(timerModel.formatTimer())
                .font(.system(size: 104, weight: .ultraLight))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(timerModel.timerState == .done ? alertColor : .white)
                .onTapGesture {
                    timerModel.openPicker()
                }

            HStack(spacing: 16) {
                Button(primaryButtonLabel) {
                    timerModel.primaryAction()
                }
                .buttonStyle(LauncherPillStyle(mode: .primary))

                Button(secondaryButtonLabel) {
                    timerModel.secondaryAction()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))
            }

            // 拡大画面のプリセット: 1分, 3分, 5分, 10分 + 時間を設定
            HStack(spacing: 10) {
                ForEach([1, 3, 5, 10], id: \.self) { min in
                    Button(AppStrings.minutesPreset(min)) {
                        timerModel.setPreset(seconds: min * 60)
                    }
                    .buttonStyle(LauncherPillStyle(mode: .compact))
                }

                Button(AppStrings.setTime) {
                    timerModel.openPicker()
                }
                .buttonStyle(LauncherPillStyle(mode: .compact))
            }
        }
    }

    private var primaryButtonLabel: String {
        switch timerModel.timerState {
        case .idle: return AppStrings.start
        case .running: return AppStrings.pause
        case .paused: return AppStrings.resume
        case .done: return AppStrings.stop
        }
    }

    private var secondaryButtonLabel: String {
        timerModel.timerState == .running ? AppStrings.stop : AppStrings.reset
    }
}

// MARK: - Page 0: Home Page (Android版 HomePage.java 完全再現)
struct HomePageView: View {
    let now: Date
    @ObservedObject var weatherVM: WeatherViewModel
    @ObservedObject var calendarVM: CalendarViewModel

    let onOpenClock: () -> Void
    let onOpenForecast: () -> Void
    let onOpenCalendar: () -> Void
    let onOpenApps: () -> Void

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: now)
        return AppStrings.greeting(hour: h)
    }

    private var timeString: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "H:mm"
        return fmt.string(from: now)
    }

    private var dateString: String {
        let fmt = DateFormatter()
        fmt.dateFormat = AppStrings.isJapanese ? "yyyy年M月d日 EEEE" : "EEEE, MMMM d, yyyy"
        return fmt.string(from: now)
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            Group {
                if isLandscape {
                    HStack(alignment: .center, spacing: 28) {
                        clockColumn
                            .frame(maxWidth: .infinity, alignment: .leading)
                        infoColumn
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 22) {
                        Spacer(minLength: 4)
                        clockColumn
                        infoColumn
                        Spacer(minLength: 4)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    // 左カラム: 挨拶 + 巨大時計 + 日付（タップで全画面時計）＋ 下部に「アプリ」ピルボタン
    private var clockColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.system(size: 20, weight: .light))
                    .foregroundColor(.white.opacity(0.85))
                    .shadow(color: .black.opacity(0.45), radius: 6, x: 0, y: 1)

                Text(timeString)
                    .font(.system(size: 112, weight: .ultraLight))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.45), radius: 6, x: 0, y: 1)

                Text(dateString)
                    .font(.system(size: 24, weight: .light))
                    .foregroundColor(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.45), radius: 6, x: 0, y: 1)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpenClock)

            Button(AppStrings.apps) {
                onOpenApps()
            }
            .buttonStyle(LauncherPillStyle(mode: .standard))
            .padding(.top, 26)
        }
    }

    // 右カラム: 天気グラスカード + 次の予定グラスカード
    private var infoColumn: some View {
        VStack(spacing: 16) {
            // 天気カード
            Button(action: onOpenForecast) {
                VStack(alignment: .leading, spacing: 6) {
                    if let w = weatherVM.weather {
                        HStack(alignment: .center, spacing: 12) {
                            Text(w.condition.emoji(isDay: w.isDay))
                                .font(.system(size: 48))

                            Text("\(w.currentTemp)°C")
                                .font(.system(size: 54, weight: .ultraLight))
                                .foregroundColor(.white)

                            Text(w.condition.label)
                                .font(.system(size: 18, weight: .light))
                                .foregroundColor(.white.opacity(0.9))
                        }

                        Text(AppStrings.highLow(high: w.todayHigh, low: w.todayLow))
                            .font(.system(size: 17, weight: .light))
                            .foregroundColor(.white.opacity(0.85))
                    } else {
                        Text(weatherVM.statusMessage)
                            .font(.system(size: 18, weight: .light))
                            .foregroundColor(.white.opacity(0.85))
                    }

                    Text(AppStrings.tapForForecast)
                        .font(.system(size: 12, weight: .light))
                        .foregroundColor(.white.opacity(0.55))
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
                .glassCard(cornerRadius: 28)
            }
            .buttonStyle(.plain)

            // 次の予定カード
            Button(action: onOpenCalendar) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(AppStrings.nextEvent)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white.opacity(0.8))

                    if let next = calendarVM.events.first {
                        Text("\(next.timeLabel)\n\(next.title)")
                            .font(.system(size: 19, weight: .light))
                            .foregroundColor(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    } else {
                        Text(calendarVM.permissionGranted ? AppStrings.noEvents : AppStrings.calendarPermissionRequired)
                            .font(.system(size: 19, weight: .light))
                            .foregroundColor(.white.opacity(0.85))
                    }

                    Text(AppStrings.tapForCalendar)
                        .font(.system(size: 12, weight: .light))
                        .foregroundColor(.white.opacity(0.55))
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
                .glassCard(cornerRadius: 28)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Page 1: Calendar Page (Android版 CalendarScreen.java)
struct CalendarPageView: View {
    @ObservedObject var calendarVM: CalendarViewModel

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Text(AppStrings.upcomingEvents)
                    .font(.system(size: 28, weight: .light))
                    .foregroundColor(.white)
                    .padding(.bottom, 4)

                if calendarVM.events.isEmpty {
                    Text(calendarVM.permissionGranted ? AppStrings.noEvents7Days : AppStrings.calendarPermissionRequired)
                        .font(.system(size: 20, weight: .light))
                        .foregroundColor(.white.opacity(0.8))
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(cornerRadius: 20)
                } else {
                    ForEach(calendarVM.events) { event in
                        HStack(spacing: 16) {
                            Text(event.timeLabel)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.white.opacity(0.85))
                                .frame(minWidth: 140, alignment: .leading)

                            Text(event.title)
                                .font(.system(size: 19, weight: .light))
                                .foregroundColor(.white)
                                .lineLimit(2)

                            Spacer()
                        }
                        .padding(20)
                        .glassCard(cornerRadius: 20)
                    }
                }
            }
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
    }
}

// MARK: - Page 2: Tools Page (Android版 TimerController.createToolsPage)
struct ToolsPageView: View {
    @ObservedObject var timerModel: TimerControllerModel
    let onExpandStopwatch: () -> Void
    let onExpandTimer: () -> Void

    private let alertColor = Color(red: 138/255, green: 128/255, blue: 1.0)

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            VStack(spacing: 18) {
                if isLandscape {
                    HStack(spacing: 18) {
                        stopwatchCard
                        timerCard
                    }
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 18) {
                            stopwatchCard
                            timerCard
                        }
                    }
                }

                // 下部の「アラームを開く」ピルボタン
                Button(AppStrings.openAlarm) {
                    if let url = URL(string: "clock-alarm://") {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var stopwatchCard: some View {
        VStack(spacing: 14) {
            Text(AppStrings.stopwatch)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white.opacity(0.85))

            Spacer(minLength: 4)

            Text(timerModel.formatStopwatch())
                .font(.system(size: 54, weight: .ultraLight))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(.white)

            HStack(spacing: 10) {
                Button(timerModel.stopwatchRunning ? AppStrings.pause : AppStrings.start) {
                    timerModel.toggleStopwatch()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))

                Button(AppStrings.reset) {
                    timerModel.resetStopwatch()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))
            }

            Spacer(minLength: 4)

            Text(AppStrings.tapToExpand)
                .font(.system(size: 12, weight: .light))
                .foregroundColor(.white.opacity(0.55))
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard(cornerRadius: 28)
        .contentShape(Rectangle())
        .onTapGesture(perform: onExpandStopwatch)
    }

    private var timerCard: some View {
        VStack(spacing: 12) {
            Text(AppStrings.timer)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white.opacity(0.85))

            Spacer(minLength: 4)

            Text(timerModel.formatTimer())
                .font(.system(size: 54, weight: .ultraLight))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(timerModel.timerState == .done ? alertColor : .white)
                .onTapGesture {
                    timerModel.openPicker()
                }

            HStack(spacing: 10) {
                Button(timerPrimaryLabel) {
                    timerModel.primaryAction()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))

                Button(timerSecondaryLabel) {
                    timerModel.secondaryAction()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))
            }

            // 標準プリセット: 1分, 5分, 10分 + 時間を設定
            HStack(spacing: 8) {
                ForEach([1, 5, 10], id: \.self) { min in
                    Button(AppStrings.minutesPreset(min)) {
                        timerModel.setPreset(seconds: min * 60)
                    }
                    .buttonStyle(LauncherPillStyle(mode: .compact))
                }

                Button(AppStrings.setTime) {
                    timerModel.openPicker()
                }
                .buttonStyle(LauncherPillStyle(mode: .compact))
            }

            Spacer(minLength: 4)

            Text(AppStrings.tapToExpand)
                .font(.system(size: 12, weight: .light))
                .foregroundColor(.white.opacity(0.55))
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard(cornerRadius: 28)
        .contentShape(Rectangle())
        .onTapGesture(perform: onExpandTimer)
    }

    private var timerPrimaryLabel: String {
        switch timerModel.timerState {
        case .idle: return AppStrings.start
        case .running: return AppStrings.pause
        case .paused: return AppStrings.resume
        case .done: return AppStrings.stop
        }
    }

    private var timerSecondaryLabel: String {
        timerModel.timerState == .running ? AppStrings.stop : AppStrings.reset
    }
}

// MARK: - Timer Detailed Picker Dialog (Android版 showTimerPicker: Hours / Minutes / Seconds + Cancel / Set / Start)
struct TimerDurationPickerSheet: View {
    @ObservedObject var timerModel: TimerControllerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                HStack(spacing: 4) {
                    Picker(AppStrings.hoursUnit, selection: $timerModel.pickerHours) {
                        ForEach(0..<24, id: \.self) { h in
                            Text("\(h)").tag(h)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)

                    Text(AppStrings.hoursUnit)
                        .font(.system(size: 16, weight: .medium))

                    Picker(AppStrings.minutesUnit, selection: $timerModel.pickerMinutes) {
                        ForEach(0..<60, id: \.self) { m in
                            Text("\(m)").tag(m)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)

                    Text(AppStrings.minutesUnit)
                        .font(.system(size: 16, weight: .medium))

                    Picker(AppStrings.secondsUnit, selection: $timerModel.pickerSeconds) {
                        ForEach(0..<60, id: \.self) { s in
                            Text("\(s)").tag(s)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)

                    Text(AppStrings.secondsUnit)
                        .font(.system(size: 16, weight: .medium))
                }
                .padding(.horizontal, 12)

                HStack(spacing: 12) {
                    Button(AppStrings.cancel) {
                        dismiss()
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Button(AppStrings.set) {
                        timerModel.applyPickerDuration(startImmediately: false)
                        dismiss()
                    }
                    .buttonStyle(.bordered)

                    Button(AppStrings.start) {
                        timerModel.applyPickerDuration(startImmediately: true)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .navigationTitle(AppStrings.timerDuration)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Page 3: 24-Hour Forecast Page (Android版 ForecastPages.hourlyPage)
struct ForecastHourlyPageView: View {
    @ObservedObject var weatherVM: WeatherViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(AppStrings.weatherNext24Hours)
                .font(.system(size: 28, weight: .light))
                .foregroundColor(.white)
                .padding(.top, 16)

            if let w = weatherVM.weather, !w.hourly.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(w.hourly.enumerated()), id: \.element.id) { index, item in
                            VStack(spacing: 10) {
                                Text(item.timeLabel)
                                    .font(.system(size: 19, weight: .medium))
                                    .foregroundColor(.white)

                                Text(item.condition.emoji(isDay: item.isDay))
                                    .font(.system(size: 46))

                                Text("\(item.temperature)°C")
                                    .font(.system(size: 30, weight: .light))
                                    .foregroundColor(.white)

                                Text("💧\(item.precipitationProbability)%")
                                    .font(.system(size: 14, weight: .light))
                                    .foregroundColor(.white.opacity(0.85))
                            }
                            .padding(.vertical, 22)
                            .padding(.horizontal, 14)
                            .frame(width: 112)
                            .glassCard(
                                cornerRadius: 24,
                                highlight: index == 0 ? Color.white.opacity(0.28) : .clear
                            )
                        }
                    }
                }
            } else {
                Text(weatherVM.statusMessage)
                    .font(.system(size: 20, weight: .light))
                    .foregroundColor(.white.opacity(0.85))
                    .padding(24)
                    .glassCard()
            }

            Spacer()
        }
    }
}

// MARK: - App Launcher Sheet (Android版 AppPickerDialog準拠: 6列グリッド)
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
        AppShortcut(name: "Clock", icon: "alarm.fill", urlScheme: "clock-alarm://"),
        AppShortcut(name: "Photos", icon: "photo.fill.on.rectangle.fill", urlScheme: "photos-redirect://"),
        AppShortcut(name: "Music", icon: "music.note", urlScheme: "music://"),
        AppShortcut(name: "Mail", icon: "envelope.fill", urlScheme: "mailto:"),
        AppShortcut(name: "Notes", icon: "note.text", urlScheme: "mobilenotes://"),
        AppShortcut(name: "Reminders", icon: "checklist", urlScheme: "x-apple-reminderkit://"),
        AppShortcut(name: "Shortcuts", icon: "square.stack.3d.up.fill", urlScheme: "shortcuts://"),
        AppShortcut(name: "Files", icon: "folder.fill", urlScheme: "shareddocuments://"),
        AppShortcut(name: AppStrings.settings, icon: "gear", urlScheme: UIApplication.openSettingsURLString)
    ]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(shortcuts) { item in
                        Button {
                            if let url = URL(string: item.urlScheme) {
                                openURL(url)
                            }
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 26))
                                    .foregroundColor(.white)
                                    .frame(width: 56, height: 56)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.14)))
                                Text(item.name)
                                    .font(.caption)
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(Color(red: 22/255, green: 40/255, blue: 18/255).ignoresSafeArea())
            .navigationTitle(AppStrings.apps)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(AppStrings.close) { dismiss() }
                }
            }
        }
    }
}
