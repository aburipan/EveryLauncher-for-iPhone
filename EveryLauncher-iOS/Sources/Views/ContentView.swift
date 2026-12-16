import SwiftUI
import UIKit
import EventKit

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
                        .opacity(0.45)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(highlightColor == .clear ? Color.white.opacity(0.14) : highlightColor.opacity(0.42))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 24, highlight: Color = .clear) -> some View {
        modifier(GlassCardStyle(cornerRadius: cornerRadius, highlightColor: highlight))
    }
}

// MARK: - Horizontally Swipeable Text
struct HorizontallyScrollableText: View {
    let text: String
    let font: Font
    var color: Color = .white

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text)
                .font(font)
                .foregroundColor(color)
                .lineLimit(1)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(text)
                    .font(font)
                    .foregroundColor(color)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.trailing, 12)
            }
        }
    }
}

// MARK: - Pill Button Style
struct LauncherPillStyle: ButtonStyle {
    enum Mode { case standard, primary, compact, destructive }
    var mode: Mode = .standard
    var hPad: CGFloat? = nil
    var vPad: CGFloat? = nil
    var fontSize: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        let isPrimary = mode == .primary
        let isDestructive = mode == .destructive
        let resolvedHPad: CGFloat = hPad ?? (mode == .primary ? 24 : (mode == .compact || isDestructive ? 14 : 20))
        let resolvedVPad: CGFloat = vPad ?? (mode == .primary ? 10 : (mode == .compact || isDestructive ? 7 : 10))
        let resolvedFontSize: CGFloat = fontSize ?? (mode == .primary ? 15 : (mode == .compact || isDestructive ? 13 : 14))

        let fgColor: Color = isPrimary
            ? Color(red: 24/255, green: 48/255, blue: 16/255)
            : .white

        let bgColor: Color = isPrimary
            ? Color.white.opacity(0.95)
            : (isDestructive ? Color.red.opacity(0.42) : Color.white.opacity(0.18))

        configuration.label
            .font(.system(size: resolvedFontSize, weight: .semibold))
            .foregroundColor(fgColor)
            .padding(.horizontal, resolvedHPad)
            .padding(.vertical, resolvedVPad)
            .background(
                Capsule()
                    .fill(bgColor)
            )
            .overlay(
                Capsule()
                    .stroke(isDestructive ? Color.red.opacity(0.55) : Color.white.opacity(0.22), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
    }
}

// MARK: - Calendar Manager
struct CalendarEventItem: Identifiable {
    let id: String
    let title: String
    let timeRangeLabel: String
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
        let cal = Calendar.current
        guard let sevenDaysLater = cal.date(byAdding: .day, value: 7, to: now) else { return }
        let predicate = store.predicateForEvents(withStart: now, end: sevenDaysLater, calendars: nil)
        let ekEvents = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }

        let jaLocale = Locale(identifier: "ja_JP")

        let dateTimeFmt = DateFormatter()
        dateTimeFmt.locale = jaLocale
        dateTimeFmt.dateFormat = "M/d(E) HH:mm"

        let timeOnlyFmt = DateFormatter()
        timeOnlyFmt.locale = jaLocale
        timeOnlyFmt.dateFormat = "HH:mm"

        let dayFmt = DateFormatter()
        dayFmt.locale = jaLocale
        dayFmt.dateFormat = "M/d(E)"

        self.events = ekEvents.prefix(25).map { ev in
            let rangeText: String
            if ev.isAllDay {
                if cal.isDate(ev.startDate, inSameDayAs: ev.endDate) {
                    rangeText = "\(dayFmt.string(from: ev.startDate)) \(AppStrings.allDay)"
                } else {
                    rangeText = "\(dayFmt.string(from: ev.startDate)) 〜 \(dayFmt.string(from: ev.endDate)) \(AppStrings.allDay)"
                }
            } else {
                let startStr = dateTimeFmt.string(from: ev.startDate)
                if cal.isDate(ev.startDate, inSameDayAs: ev.endDate) {
                    rangeText = "\(startStr) 〜 \(timeOnlyFmt.string(from: ev.endDate))"
                } else {
                    rangeText = "\(startStr) 〜 \(dateTimeFmt.string(from: ev.endDate))"
                }
            }

            return CalendarEventItem(
                id: ev.eventIdentifier ?? UUID().uuidString,
                title: ev.title?.isEmpty == false ? ev.title! : AppStrings.noTitle,
                timeRangeLabel: rangeText,
                isAllDay: ev.isAllDay
            )
        }
    }
}

// MARK: - Timer, Stopwatch & Live Activity Memo Controller
@MainActor
final class TimerControllerModel: ObservableObject {
    enum TimerState { case idle, running, paused, done }

    static let memoFontSizes: [CGFloat] = [15, 17, 21, 26, 32, 38]
    static let memoFontSizeLabels: [String] = ["最小", "小", "標準", "大", "特大", "最大"]

    @Published var timerState: TimerState = .idle
    @Published var timerDurationSeconds: Int = 300
    @Published var timerRemainingSeconds: Int = 300

    @Published var stopwatchRunning: Bool = false
    @Published var stopwatchTenths: Int = 0

    @Published var showDurationPicker: Bool = false
    @Published var pickerHours: Int = 0
    @Published var pickerMinutes: Int = 5
    @Published var pickerSeconds: Int = 0

    @Published var liveActivityMemo: String = ""
    @Published var memoFontSizeIndex: Int = 2
    @Published var isMemoKeyboardFocused: Bool = false

    private var timerEndDate: Date?
    private var stopwatchStartDate: Date?
    private var stopwatchAccumulated: TimeInterval = 0
    private let memoStorageKey = "el_live_activity_memo"
    private let memoFontIndexKey = "el_live_activity_memo_font_index"

    init() {
        self.liveActivityMemo = UserDefaults.standard.string(forKey: memoStorageKey) ?? ""
        if UserDefaults.standard.object(forKey: memoFontIndexKey) != nil {
            let saved = UserDefaults.standard.integer(forKey: memoFontIndexKey)
            self.memoFontSizeIndex = min(max(0, saved), Self.memoFontSizes.count - 1)
        } else {
            self.memoFontSizeIndex = 2
        }
    }

    var currentMemoFontSize: CGFloat {
        let idx = min(max(0, memoFontSizeIndex), Self.memoFontSizes.count - 1)
        return Self.memoFontSizes[idx]
    }

    var currentMemoFontSizeLabel: String {
        let idx = min(max(0, memoFontSizeIndex), Self.memoFontSizeLabels.count - 1)
        let pt = Int(Self.memoFontSizes[idx])
        return "\(Self.memoFontSizeLabels[idx]) (\(pt)pt)"
    }

    var canDecreaseMemoFontSize: Bool {
        memoFontSizeIndex > 0
    }

    var canIncreaseMemoFontSize: Bool {
        memoFontSizeIndex < Self.memoFontSizes.count - 1
    }

    func decreaseMemoFontSize() {
        guard canDecreaseMemoFontSize else { return }
        setMemoFontSizeIndex(memoFontSizeIndex - 1)
    }

    func increaseMemoFontSize() {
        guard canIncreaseMemoFontSize else { return }
        setMemoFontSizeIndex(memoFontSizeIndex + 1)
    }

    func setMemoFontSizeIndex(_ index: Int) {
        let clamped = min(max(0, index), Self.memoFontSizes.count - 1)
        memoFontSizeIndex = clamped
        UserDefaults.standard.set(clamped, forKey: memoFontIndexKey)
        if !liveActivityMemo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            syncLiveActivity()
        }
    }

    func setLiveActivityMemo(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        liveActivityMemo = trimmed
        UserDefaults.standard.set(trimmed, forKey: memoStorageKey)
        syncLiveActivity()
    }

    func clearLiveActivityMemo() {
        liveActivityMemo = ""
        UserDefaults.standard.removeObject(forKey: memoStorageKey)
        syncLiveActivity()
    }

    func recalculate() {
        let now = Date()

        if stopwatchRunning, let start = stopwatchStartDate {
            let totalElapsed = stopwatchAccumulated + max(0, now.timeIntervalSince(start))
            let newTenths = Int((totalElapsed * 10.0).rounded(.down))
            if newTenths != stopwatchTenths {
                stopwatchTenths = newTenths
            }
        }

        if timerState == .running, let end = timerEndDate {
            let remaining = end.timeIntervalSince(now)
            if remaining <= 0 {
                timerRemainingSeconds = 0
                timerEndDate = nil
                timerState = .done
                BackgroundAudioAlarmManager.shared.cancelTimerNotification()
                BackgroundAudioAlarmManager.shared.startAlarm()
                syncLiveActivity()
            } else {
                let newSec = Int(ceil(remaining))
                if newSec != timerRemainingSeconds {
                    timerRemainingSeconds = newSec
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
        BackgroundAudioAlarmManager.shared.stopAlarm()
        timerDurationSeconds = seconds
        timerRemainingSeconds = seconds
        if startImmediately {
            timerEndDate = Date().addingTimeInterval(TimeInterval(seconds))
            timerState = .running
            BackgroundAudioAlarmManager.shared.requestNotificationPermission()
            BackgroundAudioAlarmManager.shared.scheduleTimerNotification(in: TimeInterval(seconds))
        } else {
            timerEndDate = nil
            timerState = .idle
            BackgroundAudioAlarmManager.shared.cancelTimerNotification()
        }
        updateBackgroundKeepAlive()
        syncLiveActivity()
    }

    func primaryAction() {
        switch timerState {
        case .idle, .paused:
            if timerRemainingSeconds > 0 {
                BackgroundAudioAlarmManager.shared.stopAlarm()
                timerEndDate = Date().addingTimeInterval(TimeInterval(timerRemainingSeconds))
                timerState = .running
                BackgroundAudioAlarmManager.shared.requestNotificationPermission()
                BackgroundAudioAlarmManager.shared.scheduleTimerNotification(in: TimeInterval(timerRemainingSeconds))
            }
        case .running:
            recalculate()
            timerEndDate = nil
            timerState = .paused
            BackgroundAudioAlarmManager.shared.cancelTimerNotification()
        case .done:
            stopAndReset()
            return
        }
        updateBackgroundKeepAlive()
        syncLiveActivity()
    }

    func secondaryAction() {
        stopAndReset()
    }

    func stopAndReset() {
        BackgroundAudioAlarmManager.shared.stopAlarm()
        BackgroundAudioAlarmManager.shared.cancelTimerNotification()
        timerEndDate = nil
        timerState = .idle
        timerRemainingSeconds = timerDurationSeconds
        updateBackgroundKeepAlive()
        syncLiveActivity()
    }

    func toggleStopwatch() {
        if stopwatchRunning {
            if let start = stopwatchStartDate {
                stopwatchAccumulated += max(0, Date().timeIntervalSince(start))
            }
            stopwatchStartDate = nil
            stopwatchRunning = false
            recalculate()
        } else {
            stopwatchStartDate = Date()
            stopwatchRunning = true
        }
        updateBackgroundKeepAlive()
        syncLiveActivity()
    }

    func resetStopwatch() {
        stopwatchRunning = false
        stopwatchStartDate = nil
        stopwatchAccumulated = 0
        stopwatchTenths = 0
        updateBackgroundKeepAlive()
        syncLiveActivity()
    }

    private func updateBackgroundKeepAlive() {
        if timerState == .running || stopwatchRunning {
            BackgroundAudioAlarmManager.shared.startBackgroundKeepAlive()
        } else if timerState != .done {
            BackgroundAudioAlarmManager.shared.stopBackgroundKeepAlive()
        }
    }

    func syncLiveActivity() {
        let hasTimer = (timerState != .idle)
        let hasStopwatch = (stopwatchRunning || stopwatchTenths > 0)
        let trimmedMemo = liveActivityMemo.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasMemo = !trimmedMemo.isEmpty

        if !hasTimer && !hasStopwatch && !hasMemo {
            LiveActivityManager.shared.end()
            return
        }

        let timerIsRunning = (timerState == .running)
        let effectiveTimerEnd = timerIsRunning ? timerEndDate : nil

        let effectiveStopwatchStart: Date? = {
            if stopwatchRunning, let start = stopwatchStartDate {
                return start.addingTimeInterval(-stopwatchAccumulated)
            }
            return nil
        }()

        let state = TimerActivityAttributes.ContentState(
            hasTimer: hasTimer,
            timerTitle: AppStrings.timer,
            timerIsRunning: timerIsRunning,
            timerEndDate: effectiveTimerEnd,
            timerPausedText: formatTimer(),
            hasStopwatch: hasStopwatch,
            stopwatchTitle: AppStrings.stopwatch,
            stopwatchIsRunning: stopwatchRunning,
            stopwatchStartDate: effectiveStopwatchStart,
            stopwatchPausedText: formatStopwatch(),
            memoText: trimmedMemo,
            memoFontSize: Double(currentMemoFontSize)
        )
        LiveActivityManager.shared.update(state: state)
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

// MARK: - Active Fullscreen Overlay Types
enum ActiveOverlay: Equatable {
    case clock
    case forecast7Days
    case expandedStopwatch
    case expandedTimer
    case memoEditor
}

// MARK: - Main Content View
struct ContentView: View {
    @StateObject private var weatherVM = WeatherViewModel()
    @StateObject private var calendarVM = CalendarViewModel()
    @StateObject private var timerModel = TimerControllerModel()
    @Environment(\.scenePhase) private var scenePhase

    @State private var currentPage = 1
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

            VStack(spacing: 8) {
                TabView(selection: $currentPage) {
                    ForecastHourlyPageView(weatherVM: weatherVM)
                        .tag(0)

                    HomePageView(
                        now: now,
                        weatherVM: weatherVM,
                        calendarVM: calendarVM,
                        onOpenClock: {
                            withAnimation(.easeOut(duration: 0.25)) { activeOverlay = .clock }
                        },
                        onOpenForecast: {
                            withAnimation(.easeOut(duration: 0.25)) { activeOverlay = .forecast7Days }
                        },
                        onOpenCalendar: {
                            withAnimation { currentPage = 2 }
                        },
                        onOpenApps: {
                            showAppLauncher = true
                        }
                    )
                    .tag(1)

                    CalendarPageView(
                        calendarVM: calendarVM,
                        timerModel: timerModel,
                        onOpenMemoEditor: {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.96)) {
                                activeOverlay = .memoEditor
                            }
                        }
                    )
                    .tag(2)

                    ToolsPageView(
                        timerModel: timerModel,
                        onExpandStopwatch: {
                            withAnimation(.easeOut(duration: 0.25)) { activeOverlay = .expandedStopwatch }
                        },
                        onExpandTimer: {
                            withAnimation(.easeOut(duration: 0.25)) { activeOverlay = .expandedTimer }
                        }
                    )
                    .tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .opacity(activeOverlay == nil ? 1 : 0)

                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { index in
                        Capsule()
                            .fill(currentPage == index ? Color.white : Color.white.opacity(0.35))
                            .frame(width: currentPage == index ? 22 : 7, height: 7)
                            .animation(.easeInOut(duration: 0.2), value: currentPage)
                    }
                }
                .padding(.bottom, 12)
                .opacity(activeOverlay == nil ? 1 : 0)
            }
            .padding(.top, 10)

            if let overlay = activeOverlay {
                OverlayContainerView(
                    overlay: overlay,
                    now: now,
                    weatherVM: weatherVM,
                    timerModel: timerModel,
                    onClose: {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            activeOverlay = nil
                        }
                    }
                )
                .transition(
                    overlay == .memoEditor
                    ? .opacity.combined(with: .scale(scale: 0.95, anchor: .center))
                    : .opacity
                )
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
            timerModel.recalculate()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                now = Date()
                timerModel.recalculate()
                timerModel.syncLiveActivity()
                weatherVM.refreshIfNeeded()
            }
        }
        .onAppear {
            weatherVM.start()
            calendarVM.load()
            BackgroundAudioAlarmManager.shared.requestNotificationPermission()
            timerModel.syncLiveActivity()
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
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let sideInset = max(geo.safeAreaInsets.leading, geo.safeAreaInsets.trailing, 24)
            let topBottomInset = max(geo.safeAreaInsets.top, geo.safeAreaInsets.bottom, 24)

            ZStack(alignment: .center) {
                Color.black.opacity(overlay == .memoEditor ? 0.52 : 0.45)
                    .ignoresSafeArea()
                    .onTapGesture {
                        if overlay == .memoEditor {
                            if timerModel.isMemoKeyboardFocused {
                                timerModel.isMemoKeyboardFocused = false
                                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                            } else {
                                onClose()
                            }
                        }
                    }

                Group {
                    switch overlay {
                    case .clock:
                        ExpandedClockContent(now: now, isLandscape: isLandscape)
                    case .forecast7Days:
                        Expanded7DayForecastContent(weatherVM: weatherVM, isLandscape: isLandscape)
                    case .expandedStopwatch:
                        ExpandedStopwatchContent(timerModel: timerModel, isLandscape: isLandscape)
                    case .expandedTimer:
                        ExpandedTimerContent(timerModel: timerModel, isLandscape: isLandscape)
                    case .memoEditor:
                        ExpandedMemoEditorContent(
                            timerModel: timerModel,
                            isLandscape: isLandscape,
                            onClose: onClose
                        )
                    }
                }
                .padding(.horizontal, sideInset)
                .padding(.vertical, topBottomInset)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            }
            .overlay(alignment: .topTrailing) {
                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.18))
                        )
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.22), lineWidth: 1)
                        )
                }
                .buttonStyle(MemoCompactPillButtonStyle())
                .accessibilityLabel(AppStrings.close)
                .padding(.top, max(geo.safeAreaInsets.top + 8, 16))
                .padding(.trailing, max(geo.safeAreaInsets.trailing + 16, 24))
            }
        }
        .ignoresSafeArea()
    }
}

struct ExpandedClockContent: View {
    let now: Date
    let isLandscape: Bool

    private var timeStr: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ja_JP")
        fmt.dateFormat = "H:mm:ss"
        return fmt.string(from: now)
    }

    private var dateStr: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ja_JP")
        fmt.dateFormat = "yyyy年M月d日 EEEE"
        return fmt.string(from: now)
    }

    var body: some View {
        VStack(alignment: .center, spacing: isLandscape ? 8 : 14) {
            Text(timeStr)
                .font(.system(size: isLandscape ? 86 : 80, weight: .ultraLight))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .monospacedDigit()
                .multilineTextAlignment(.center)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .center)

            Text(dateStr)
                .font(.title3.weight(.light))
                .multilineTextAlignment(.center)
                .foregroundColor(.white.opacity(0.9))
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

struct Expanded7DayForecastContent: View {
    @ObservedObject var weatherVM: WeatherViewModel
    let isLandscape: Bool

    var body: some View {
        VStack(spacing: isLandscape ? 12 : 16) {
            Text(AppStrings.forecast7Days)
                .font(.title3.weight(.semibold))
                .foregroundColor(.white)
                .frame(minHeight: isLandscape ? 28 : 38)

            if let w = weatherVM.weather, !w.daily.isEmpty {
                if isLandscape {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(Array(w.daily.enumerated()), id: \.element.id) { index, day in
                                VStack(spacing: 6) {
                                    Text(day.dateLabel)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)

                                    Text(day.condition.emoji(isDay: true))
                                        .font(.system(size: 32))

                                    Text(day.condition.label)
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.85))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)

                                    Text("\(day.highTemp)°C")
                                        .font(.title3.weight(.medium))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .foregroundColor(.white)

                                    Text("\(day.lowTemp)°C")
                                        .font(.subheadline.weight(.light))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .foregroundColor(.white.opacity(0.75))

                                    Text("💧\(day.precipitationProbability)%")
                                        .font(.caption)
                                        .lineLimit(1)
                                        .foregroundColor(.white.opacity(0.85))
                                }
                                .padding(.vertical, 12)
                                .padding(.horizontal, 12)
                                .frame(width: 116)
                                .glassCard(
                                    cornerRadius: 20,
                                    highlight: index == 0 ? Color.white.opacity(0.26) : .clear
                                )
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 10) {
                            ForEach(Array(w.daily.enumerated()), id: \.element.id) { index, day in
                                HStack(spacing: 10) {
                                    Text(day.dateLabel)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .frame(width: 78, alignment: .leading)

                                    Text(day.condition.emoji(isDay: true))
                                        .font(.system(size: 26))
                                        .fixedSize(horizontal: true, vertical: false)

                                    Text(day.condition.label)
                                        .font(.system(size: 14, weight: .regular))
                                        .foregroundColor(.white.opacity(0.9))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.72)
                                        .allowsTightening(true)
                                        .layoutPriority(1)

                                    Spacer(minLength: 4)

                                    Text("💧\(day.precipitationProbability)%")
                                        .font(.system(size: 13, weight: .medium))
                                        .monospacedDigit()
                                        .foregroundColor(.white.opacity(0.82))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)

                                    HStack(spacing: 4) {
                                        Text("\(day.highTemp)°")
                                            .font(.system(size: 17, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundColor(.white)

                                        Text("/")
                                            .font(.system(size: 14, weight: .light))
                                            .foregroundColor(.white.opacity(0.5))

                                        Text("\(day.lowTemp)°")
                                            .font(.system(size: 15, weight: .regular))
                                            .monospacedDigit()
                                            .foregroundColor(.white.opacity(0.75))
                                    }
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .frame(minWidth: 68, alignment: .trailing)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .glassCard(
                                    cornerRadius: 18,
                                    highlight: index == 0 ? Color.white.opacity(0.24) : .clear
                                )
                            }
                        }
                        .frame(maxWidth: 520)
                        .padding(.bottom, 12)
                    }
                }
            } else {
                Text(weatherVM.statusMessage)
                    .font(.body)
                    .foregroundColor(.white.opacity(0.85))
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct ExpandedStopwatchContent: View {
    @ObservedObject var timerModel: TimerControllerModel
    let isLandscape: Bool

    var body: some View {
        VStack(spacing: isLandscape ? 14 : 22) {
            Text(AppStrings.stopwatch)
                .font(.headline)
                .foregroundColor(.white.opacity(0.85))

            Text(timerModel.formatStopwatch())
                .font(.system(size: isLandscape ? 68 : 76, weight: .ultraLight))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(.white)

            HStack(spacing: 14) {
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
        .frame(maxWidth: .infinity)
    }
}

struct ExpandedTimerContent: View {
    @ObservedObject var timerModel: TimerControllerModel
    let isLandscape: Bool

    private let alertColor = Color(red: 138/255, green: 128/255, blue: 1.0)

    var body: some View {
        VStack(spacing: isLandscape ? 12 : 20) {
            Text(AppStrings.timer)
                .font(.headline)
                .foregroundColor(.white.opacity(0.85))

            Text(timerModel.formatTimer())
                .font(.system(size: isLandscape ? 64 : 76, weight: .ultraLight))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(timerModel.timerState == .done ? alertColor : .white)
                .onTapGesture {
                    timerModel.openPicker()
                }

            HStack(spacing: 14) {
                Button(primaryButtonLabel) {
                    timerModel.primaryAction()
                }
                .buttonStyle(LauncherPillStyle(mode: .primary))

                Button(secondaryButtonLabel) {
                    timerModel.secondaryAction()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))
            }

            HStack(spacing: 8) {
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
        .frame(maxWidth: .infinity)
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

struct ExpandedMemoEditorContent: View {
    @ObservedObject var timerModel: TimerControllerModel
    let isLandscape: Bool
    let onClose: () -> Void

    @State private var memoDraft: String = ""
    @FocusState private var isMemoFocused: Bool

    private func dismissKeyboard() {
        isMemoFocused = false
        timerModel.isMemoKeyboardFocused = false
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    var body: some View {
        let hasActiveMemo = !timerModel.liveActivityMemo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let totalSteps = TimerControllerModel.memoFontSizes.count

        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                ZStack {
                    Color.black.opacity(0.001)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if isMemoFocused {
                                dismissKeyboard()
                            } else {
                                onClose()
                            }
                        }

                    VStack(spacing: 0) {
                        Spacer(minLength: isLandscape ? 16 : 24)

                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 8) {
                                HStack(spacing: 7) {
                                    Image(systemName: "note.text")
                                        .font(.headline)
                                        .foregroundColor(.yellow)
                                    Text("ライブアクティビティ メモ")
                                        .font(.title3.weight(.semibold))
                                        .foregroundColor(.white)
                                }

                                Spacer()

                                if hasActiveMemo {
                                    Text("表示中")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(Color(red: 24/255, green: 48/255, blue: 16/255))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(Color.white.opacity(0.92)))
                                }
                            }

                            TextField(
                                "",
                                text: $memoDraft,
                                prompt: Text("メモを入力…").foregroundColor(.white.opacity(0.5)),
                                axis: .vertical
                            )
                            .lineLimit(2...5)
                            .font(.system(size: timerModel.currentMemoFontSize))
                            .foregroundColor(.white)
                            .focused($isMemoFocused)
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.black.opacity(0.26))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.white.opacity(0.24), lineWidth: 1)
                            )
                            .animation(.easeOut(duration: 0.18), value: timerModel.memoFontSizeIndex)

                            // 段階的フォントサイズ調整コントロール
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    HStack(spacing: 5) {
                                        Image(systemName: "textformat.size")
                                            .font(.caption)
                                            .foregroundColor(.white.opacity(0.8))
                                        Text("文字サイズ")
                                            .font(.caption.weight(.medium))
                                            .foregroundColor(.white.opacity(0.85))
                                    }

                                    Spacer()

                                    Text(timerModel.currentMemoFontSizeLabel)
                                        .font(.caption.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundColor(.white.opacity(0.95))
                                        .contentTransition(.numericText())
                                        .animation(.easeOut(duration: 0.18), value: timerModel.memoFontSizeIndex)
                                }

                                HStack(spacing: 10) {
                                    Button {
                                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                            timerModel.decreaseMemoFontSize()
                                        }
                                    } label: {
                                        Text("A−")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(.white)
                                            .frame(width: 42, height: 32)
                                            .background(Capsule().fill(Color.white.opacity(0.18)))
                                            .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!timerModel.canDecreaseMemoFontSize)
                                    .opacity(timerModel.canDecreaseMemoFontSize ? 1.0 : 0.38)

                                    HStack(spacing: 6) {
                                        ForEach(0..<totalSteps, id: \.self) { idx in
                                            Button {
                                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                                    timerModel.setMemoFontSizeIndex(idx)
                                                }
                                            } label: {
                                                Capsule()
                                                    .fill(idx <= timerModel.memoFontSizeIndex ? Color.white : Color.white.opacity(0.25))
                                                    .frame(height: idx == timerModel.memoFontSizeIndex ? 8 : 5)
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 10)
                                                    .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }

                                    Button {
                                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                            timerModel.increaseMemoFontSize()
                                        }
                                    } label: {
                                        Text("A+")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(.white)
                                            .frame(width: 42, height: 32)
                                            .background(Capsule().fill(Color.white.opacity(0.18)))
                                            .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!timerModel.canIncreaseMemoFontSize)
                                    .opacity(timerModel.canIncreaseMemoFontSize ? 1.0 : 0.38)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.black.opacity(0.18))
                            )

                            HStack(spacing: 12) {
                                Button(hasActiveMemo ? "更新" : "表示") {
                                    dismissKeyboard()
                                    timerModel.setLiveActivityMemo(memoDraft)
                                    onClose()
                                }
                                .buttonStyle(LauncherPillStyle(mode: .primary, hPad: 19, vPad: 8.5, fontSize: 14))
                                .disabled(memoDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                .opacity(memoDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1.0)

                                if hasActiveMemo {
                                    Button("削除") {
                                        dismissKeyboard()
                                        memoDraft = ""
                                        timerModel.clearLiveActivityMemo()
                                        onClose()
                                    }
                                    .buttonStyle(LauncherPillStyle(mode: .destructive, hPad: 19, vPad: 8.5, fontSize: 14))
                                }

                                Spacer()
                            }
                            .padding(.top, 2)
                        }
                        .padding(22)
                        .frame(maxWidth: 520)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            dismissKeyboard()
                        }
                        .glassCard(
                            cornerRadius: 26,
                            highlight: hasActiveMemo ? Color.white.opacity(0.20) : .clear
                        )
                        .shadow(color: .black.opacity(0.35), radius: 24, x: 0, y: 12)

                        Spacer(minLength: isLandscape ? 16 : 24)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onChange(of: isMemoFocused) { _, focused in
            timerModel.isMemoKeyboardFocused = focused
        }
        .onChange(of: timerModel.isMemoKeyboardFocused) { _, focused in
            if !focused && isMemoFocused {
                isMemoFocused = false
            }
        }
        .onAppear {
            memoDraft = timerModel.liveActivityMemo
        }
        .onDisappear {
            timerModel.isMemoKeyboardFocused = false
        }
    }
}

// MARK: - Page 1: Home Page
struct HomePageView: View {
    let now: Date
    @ObservedObject var weatherVM: WeatherViewModel
    @ObservedObject var calendarVM: CalendarViewModel

    let onOpenClock: () -> Void
    let onOpenForecast: () -> Void
    let onOpenCalendar: () -> Void
    let onOpenApps: () -> Void

    private var greeting: String {
        let cal = Calendar.current
        let h = cal.component(.hour, from: now)
        let m = cal.component(.minute, from: now)
        let totalMinutes = h * 60 + m
        if totalMinutes >= 300 && totalMinutes < 600 {        // 5:00 〜 9:59
            return "おはようございます"
        } else if totalMinutes >= 600 && totalMinutes < 990 {  // 10:00 〜 16:29 (午後4:29)
            return "こんにちは"
        } else {                                               // 16:30 (午後4:30) 〜 4:59
            return "こんばんは"
        }
    }

    private var timeString: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ja_JP")
        fmt.dateFormat = "H:mm"
        return fmt.string(from: now)
    }

    private var dateString: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ja_JP")
        fmt.dateFormat = "yyyy年M月d日 EEEE"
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
                    VStack(alignment: .leading, spacing: 24) {
                        Spacer(minLength: 10)
                        clockColumn
                        infoColumn
                        Spacer(minLength: 10)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var clockColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.white.opacity(0.85))
                    .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 2)

                Text(timeString)
                    .font(.system(size: 84, weight: .ultraLight))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 4)

                Text(dateString)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundColor(.white.opacity(0.88))
                    .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 2)

                Text(AppStrings.tapToExpand)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.top, 2)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpenClock)

            Button(AppStrings.apps) {
                onOpenApps()
            }
            .buttonStyle(LauncherPillStyle(mode: .standard))
            .padding(.top, 22)
        }
    }

    private var infoColumn: some View {
        VStack(spacing: 16) {
            Button(action: onOpenForecast) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("現在の天気")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.75))
                        Spacer()
                        Text(AppStrings.tapForForecast)
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.6))
                            .lineLimit(1)
                    }

                    if let w = weatherVM.weather {
                        HStack(spacing: 12) {
                            Text(w.condition.emoji(isDay: w.isDay))
                                .font(.system(size: 34))

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text("\(w.currentTemp)°C")
                                        .font(.system(size: 28, weight: .light))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)

                                    Text(w.condition.label)
                                        .font(.system(size: 16, weight: .medium))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                }

                                Text(AppStrings.highLow(high: w.todayHigh, low: w.todayLow))
                                    .font(.subheadline)
                                    .foregroundColor(.white.opacity(0.82))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }

                            Spacer(minLength: 0)
                        }
                    } else {
                        HStack(spacing: 12) {
                            Text("🌤")
                                .font(.system(size: 32))
                            Text(weatherVM.statusMessage)
                                .font(.subheadline)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .glassCard()
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(AppStrings.nextEvent)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.75))
                    Spacer()
                    Text(AppStrings.tapForCalendar)
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.6))
                        .lineLimit(1)
                }

                if let next = calendarVM.events.first {
                    HorizontallyScrollableText(
                        text: next.title,
                        font: .headline,
                        color: .white
                    )
                    HorizontallyScrollableText(
                        text: next.timeRangeLabel,
                        font: .subheadline,
                        color: .white.opacity(0.82)
                    )
                } else {
                    Text(calendarVM.permissionGranted ? AppStrings.noEvents : AppStrings.calendarPermissionRequired)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.85))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .glassCard()
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpenCalendar)
        }
    }
}

// MARK: - Page 2: Calendar Page (7日間の予定 + 一番下にライブアクティビティメモ全画面ポップアップボタン)
struct CalendarPageView: View {
    @ObservedObject var calendarVM: CalendarViewModel
    @ObservedObject var timerModel: TimerControllerModel
    let onOpenMemoEditor: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Text(AppStrings.upcomingEvents)
                    .font(.title3.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.top, 10)
                    .padding(.bottom, 2)

                if calendarVM.events.isEmpty {
                    Text(calendarVM.permissionGranted ? AppStrings.noEvents7Days : AppStrings.calendarPermissionRequired)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.8))
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(cornerRadius: 20)
                } else {
                    ForEach(calendarVM.events) { event in
                        VStack(alignment: .leading, spacing: 6) {
                            HorizontallyScrollableText(
                                text: event.title,
                                font: .headline,
                                color: .white
                            )
                            HorizontallyScrollableText(
                                text: event.timeRangeLabel,
                                font: .subheadline,
                                color: .white.opacity(0.78)
                            )
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(cornerRadius: 20)
                    }
                }

                // ライブアクティビティ メモ（全画面ポップアップを開くボタン）
                liveActivityMemoCompactButton
                    .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
    }

    private var liveActivityMemoCompactButton: some View {
        let hasActiveMemo = !timerModel.liveActivityMemo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return Button {
            onOpenMemoEditor()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "note.text")
                    .font(.caption)
                    .foregroundColor(.yellow)

                Text(hasActiveMemo ? "メモ設定・表示中" : "メモ設定")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)

                if hasActiveMemo {
                    Circle()
                        .fill(Color.yellow)
                        .frame(width: 6, height: 6)
                }

                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.white.opacity(0.75))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .opacity(0.45)
            )
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.16))
            )
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.24), lineWidth: 1)
            )
        }
        .buttonStyle(MemoCompactPillButtonStyle())
    }
}

struct MemoCompactPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

// MARK: - Page 3: Tools Page
struct ToolsPageView: View {
    @ObservedObject var timerModel: TimerControllerModel
    let onExpandStopwatch: () -> Void
    let onExpandTimer: () -> Void

    private let alertColor = Color(red: 138/255, green: 128/255, blue: 1.0)

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            Group {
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
                        .padding(.top, 6)
                        .padding(.bottom, 16)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var stopwatchCard: some View {
        VStack(spacing: 14) {
            HStack {
                Text(AppStrings.stopwatch)
                    .font(.headline)
                    .foregroundColor(.white.opacity(0.85))
                Spacer()
                Text(AppStrings.tapToExpand)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.55))
            }

            Spacer(minLength: 4)

            Text(timerModel.formatStopwatch())
                .font(.system(size: 48, weight: .thin))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(.white)

            HStack(spacing: 12) {
                Button(timerModel.stopwatchRunning ? AppStrings.pause : AppStrings.start) {
                    timerModel.toggleStopwatch()
                }
                .buttonStyle(LauncherPillStyle(mode: .primary))

                Button(AppStrings.reset) {
                    timerModel.resetStopwatch()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))
            }

            Spacer(minLength: 4)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard()
        .contentShape(Rectangle())
        .onTapGesture(perform: onExpandStopwatch)
    }

    private var timerCard: some View {
        VStack(spacing: 14) {
            HStack {
                Text(AppStrings.timer)
                    .font(.headline)
                    .foregroundColor(.white.opacity(0.85))
                Spacer()
                Text(AppStrings.tapToExpand)
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.55))
            }

            Spacer(minLength: 4)

            Text(timerModel.formatTimer())
                .font(.system(size: 52, weight: .thin))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(timerModel.timerState == .done ? alertColor : .white)
                .onTapGesture {
                    timerModel.openPicker()
                }

            HStack(spacing: 12) {
                Button(timerPrimaryLabel) {
                    timerModel.primaryAction()
                }
                .buttonStyle(LauncherPillStyle(mode: .primary))

                Button(timerSecondaryLabel) {
                    timerModel.secondaryAction()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard))
            }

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
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard()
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

// MARK: - Timer Detailed Picker Sheet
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
                        .font(.subheadline.weight(.medium))

                    Picker(AppStrings.minutesUnit, selection: $timerModel.pickerMinutes) {
                        ForEach(0..<60, id: \.self) { m in
                            Text("\(m)").tag(m)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)

                    Text(AppStrings.minutesUnit)
                        .font(.subheadline.weight(.medium))

                    Picker(AppStrings.secondsUnit, selection: $timerModel.pickerSeconds) {
                        ForEach(0..<60, id: \.self) { s in
                            Text("\(s)").tag(s)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)

                    Text(AppStrings.secondsUnit)
                        .font(.subheadline.weight(.medium))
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

// MARK: - Page 0: 24-Hour Forecast Page
struct ForecastHourlyPageView: View {
    @ObservedObject var weatherVM: WeatherViewModel

    private var refreshButton: some View {
        Button {
            weatherVM.refresh()
        } label: {
            HStack(spacing: 5) {
                if let timeText = weatherVM.lastUpdatedText {
                    Text(timeText)
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.75))
                }

                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .rotationEffect(.degrees(weatherVM.isRefreshing ? 360 : 0))
                    .animation(
                        weatherVM.isRefreshing
                        ? .linear(duration: 0.85).repeatForever(autoreverses: false)
                        : .default,
                        value: weatherVM.isRefreshing
                    )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .opacity(0.45)
            )
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.16))
            )
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.24), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(weatherVM.isRefreshing)
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let rowSpacing: CGFloat = 12
            let availableHeight = max(460, geo.size.height - 62)
            let rowHeight = max(60, (availableHeight - rowSpacing * 7) / 8.0)

            Group {
                if isLandscape {
                    VStack(spacing: 12) {
                        Spacer(minLength: 0)

                        HStack {
                            Spacer()
                            Text(AppStrings.weatherNext24Hours)
                                .font(.title3.weight(.semibold))
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .overlay(alignment: .trailing) {
                            refreshButton
                        }

                        if let w = weatherVM.weather, !w.hourly.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 14) {
                                    ForEach(Array(w.hourly.enumerated()), id: \.element.id) { index, item in
                                        VStack(spacing: 6) {
                                            Text(item.timeLabel)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.8)

                                            Text(item.condition.emoji(isDay: item.isDay))
                                                .font(.system(size: 32))

                                            Text(item.condition.label)
                                                .font(.caption)
                                                .foregroundColor(.white.opacity(0.85))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.72)
                                                .allowsTightening(true)

                                            Text("\(item.temperature)°C")
                                                .font(.title3.weight(.medium))
                                                .monospacedDigit()
                                                .lineLimit(1)
                                                .foregroundColor(.white)

                                            Text("💧\(item.precipitationProbability)%")
                                                .font(.caption)
                                                .lineLimit(1)
                                                .foregroundColor(.white.opacity(0.85))
                                        }
                                        .padding(.vertical, 12)
                                        .padding(.horizontal, 10)
                                        .frame(width: 120)
                                        .glassCard(
                                            cornerRadius: 20,
                                            highlight: index == 0 ? Color.white.opacity(0.26) : .clear
                                        )
                                    }
                                }
                                .padding(.horizontal, 4)
                            }
                        } else {
                            Text(weatherVM.statusMessage)
                                .font(.body)
                                .foregroundColor(.white.opacity(0.85))
                        }

                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center, spacing: 12) {
                            Text(AppStrings.weatherNext24Hours)
                                .font(.title3.weight(.semibold))
                                .foregroundColor(.white)

                            Spacer()

                            refreshButton
                        }
                        .padding(.top, 10)

                        if let w = weatherVM.weather, !w.hourly.isEmpty {
                            ScrollView(.vertical, showsIndicators: false) {
                                VStack(spacing: rowSpacing) {
                                    ForEach(Array(w.hourly.enumerated()), id: \.element.id) { index, item in
                                        HStack(spacing: 8) {
                                            Text(item.timeLabel)
                                                .font(.system(size: 15, weight: .semibold))
                                                .monospacedDigit()
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                                .foregroundColor(.white)
                                                .frame(width: 46, alignment: .leading)

                                            Text(item.condition.emoji(isDay: item.isDay))
                                                .font(.system(size: 25))
                                                .fixedSize(horizontal: true, vertical: false)

                                            Text(item.condition.label)
                                                .font(.system(size: 14, weight: .regular))
                                                .foregroundColor(.white.opacity(0.9))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.72)
                                                .allowsTightening(true)
                                                .layoutPriority(1)

                                            Spacer(minLength: 4)

                                            Text("💧\(item.precipitationProbability)%")
                                                .font(.system(size: 13, weight: .medium))
                                                .monospacedDigit()
                                                .foregroundColor(.white.opacity(0.82))
                                                .lineLimit(1)
                                                .fixedSize(horizontal: true, vertical: false)

                                            Text("\(item.temperature)°C")
                                                .font(.system(size: 18, weight: .semibold))
                                                .monospacedDigit()
                                                .lineLimit(1)
                                                .fixedSize(horizontal: true, vertical: false)
                                                .foregroundColor(.white)
                                                .frame(minWidth: 46, alignment: .trailing)
                                        }
                                        .padding(.horizontal, 14)
                                        .frame(height: rowHeight)
                                        .glassCard(
                                            cornerRadius: 18,
                                            highlight: index == 0 ? Color.white.opacity(0.24) : .clear
                                        )
                                    }
                                }
                                .padding(.bottom, 16)
                            }
                        } else {
                            Text(weatherVM.statusMessage)
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.85))
                                .padding(20)
                                .glassCard()
                        }
                    }
                    .frame(width: geo.size.width - 40, height: geo.size.height, alignment: .topLeading)
                }
            }
            .padding(.horizontal, isLandscape ? 24 : 20)
            .frame(width: geo.size.width, height: geo.size.height)
            .onAppear {
                weatherVM.refreshIfNeeded()
            }
        }
    }
}

// MARK: - App Launcher Sheet
enum AppCategory: String, CaseIterable, Identifiable {
    case all = "すべて"
    case apple = "Apple純正"
    case sns = "SNS・連絡"
    case google = "Google"
    case media = "動画・音楽"
    case tools = "ツール・AI"

    var id: String { rawValue }
}

struct LaunchableApp: Identifiable {
    let id: String
    let name: String
    let icon: String
    let accentColor: Color
    let urlString: String
    let category: AppCategory
    let keywords: String
}

private let launchableAppsCatalog: [LaunchableApp] = [
    // Apple純正
    LaunchableApp(id: "safari", name: "Safari", icon: "safari.fill", accentColor: Color(red: 0.14, green: 0.56, blue: 0.98), urlString: "https://www.google.com", category: .apple, keywords: "browser web ブラウザ 検索"),
    LaunchableApp(id: "maps", name: "マップ", icon: "map.fill", accentColor: Color(red: 0.22, green: 0.78, blue: 0.45), urlString: "maps://", category: .apple, keywords: "maps navigation 地図 ナビ"),
    LaunchableApp(id: "calendar", name: "カレンダー", icon: "calendar", accentColor: Color(red: 0.96, green: 0.28, blue: 0.26), urlString: "calshow://", category: .apple, keywords: "calendar schedule 予定"),
    LaunchableApp(id: "photos", name: "写真", icon: "photo.fill.on.rectangle.fill", accentColor: Color(red: 0.98, green: 0.55, blue: 0.20), urlString: "photos-redirect://", category: .apple, keywords: "photos camera album 画像 アルバム"),
    LaunchableApp(id: "music", name: "ミュージック", icon: "music.note", accentColor: Color(red: 0.98, green: 0.22, blue: 0.36), urlString: "music://", category: .apple, keywords: "apple music song 音楽"),
    LaunchableApp(id: "mail", name: "メール", icon: "envelope.fill", accentColor: Color(red: 0.18, green: 0.58, blue: 0.98), urlString: "mailto:", category: .apple, keywords: "mail email 受信"),
    LaunchableApp(id: "messages", name: "メッセージ", icon: "message.fill", accentColor: Color(red: 0.22, green: 0.82, blue: 0.36), urlString: "sms:", category: .apple, keywords: "sms imessage 連絡"),
    LaunchableApp(id: "notes", name: "メモ", icon: "note.text", accentColor: Color(red: 0.98, green: 0.78, blue: 0.16), urlString: "mobilenotes://", category: .apple, keywords: "notes memo ノート"),
    LaunchableApp(id: "reminders", name: "リマインダー", icon: "checklist", accentColor: Color(red: 0.96, green: 0.36, blue: 0.30), urlString: "x-apple-reminderkit://", category: .apple, keywords: "todo task タスク"),
    LaunchableApp(id: "shortcuts", name: "ショートカット", icon: "square.stack.3d.up.fill", accentColor: Color(red: 0.44, green: 0.40, blue: 0.96), urlString: "shortcuts://", category: .apple, keywords: "automation オートメーション"),
    LaunchableApp(id: "files", name: "ファイル", icon: "folder.fill", accentColor: Color(red: 0.22, green: 0.62, blue: 0.98), urlString: "shareddocuments://", category: .apple, keywords: "icloud drive フォルダ"),
    LaunchableApp(id: "podcasts", name: "Podcast", icon: "antenna.radiowaves.left.and.right", accentColor: Color(red: 0.62, green: 0.30, blue: 0.96), urlString: "podcasts://", category: .apple, keywords: "radio audio ラジオ"),
    LaunchableApp(id: "books", name: "ブック", icon: "book.fill", accentColor: Color(red: 0.98, green: 0.56, blue: 0.18), urlString: "ibooks://", category: .apple, keywords: "reading ebook 読書"),
    LaunchableApp(id: "weather", name: "天気", icon: "cloud.sun.fill", accentColor: Color(red: 0.24, green: 0.68, blue: 0.98), urlString: "weather://", category: .apple, keywords: "forecast 気温"),
    LaunchableApp(id: "health", name: "ヘルスケア", icon: "heart.fill", accentColor: Color(red: 0.98, green: 0.24, blue: 0.38), urlString: "x-apple-health://", category: .apple, keywords: "fitness歩数 健康"),
    LaunchableApp(id: "wallet", name: "ウォレット", icon: "creditcard.fill", accentColor: Color(red: 0.32, green: 0.34, blue: 0.38), urlString: "shoebox://", category: .apple, keywords: "suica apple pay カード"),
    LaunchableApp(id: "appstore", name: "App Store", icon: "bag.fill", accentColor: Color(red: 0.14, green: 0.52, blue: 0.98), urlString: "itms-apps://", category: .apple, keywords: "apps download アプリ"),
    LaunchableApp(id: "settings", name: AppStrings.settings, icon: "gearshape.fill", accentColor: Color(red: 0.56, green: 0.58, blue: 0.62), urlString: UIApplication.openSettingsURLString, category: .apple, keywords: "preferences wifi bluetooth"),

    // SNS・連絡
    LaunchableApp(id: "line", name: "LINE", icon: "bubble.left.and.bubble.right.fill", accentColor: Color(red: 0.06, green: 0.78, blue: 0.34), urlString: "line://", category: .sns, keywords: "chat talk トーク 通話"),
    LaunchableApp(id: "x", name: "X", icon: "at", accentColor: Color(red: 0.28, green: 0.30, blue: 0.34), urlString: "twitter://", category: .sns, keywords: "twitter ツイッター"),
    LaunchableApp(id: "instagram", name: "Instagram", icon: "camera.aperture", accentColor: Color(red: 0.92, green: 0.26, blue: 0.56), urlString: "instagram://", category: .sns, keywords: "insta photo reels インスタ"),
    LaunchableApp(id: "threads", name: "Threads", icon: "number", accentColor: Color(red: 0.34, green: 0.36, blue: 0.40), urlString: "barcelona://", category: .sns, keywords: "meta text スレッズ"),
    LaunchableApp(id: "discord", name: "Discord", icon: "headphones", accentColor: Color(red: 0.36, green: 0.40, blue: 0.95), urlString: "discord://", category: .sns, keywords: "voice chat game ボイチャ"),
    LaunchableApp(id: "slack", name: "Slack", icon: "number.square.fill", accentColor: Color(red: 0.46, green: 0.22, blue: 0.52), urlString: "slack://", category: .sns, keywords: "work team チャット"),
    LaunchableApp(id: "teams", name: "Teams", icon: "person.2.fill", accentColor: Color(red: 0.34, green: 0.36, blue: 0.86), urlString: "msteams://", category: .sns, keywords: "microsoft meeting 会議"),
    LaunchableApp(id: "zoom", name: "Zoom", icon: "video.fill", accentColor: Color(red: 0.18, green: 0.56, blue: 0.98), urlString: "zoomus://", category: .sns, keywords: "meeting video web会議"),

    // Google
    LaunchableApp(id: "google", name: "Google", icon: "magnifyingglass", accentColor: Color(red: 0.26, green: 0.52, blue: 0.96), urlString: "google://", category: .google, keywords: "search 検索"),
    LaunchableApp(id: "chrome", name: "Chrome", icon: "globe", accentColor: Color(red: 0.22, green: 0.66, blue: 0.96), urlString: "googlechrome://", category: .google, keywords: "browser web クローム"),
    LaunchableApp(id: "gmail", name: "Gmail", icon: "envelope.badge.fill", accentColor: Color(red: 0.92, green: 0.26, blue: 0.22), urlString: "googlegmail://", category: .google, keywords: "mail email ジーメール"),
    LaunchableApp(id: "googlemaps", name: "Google マップ", icon: "location.fill", accentColor: Color(red: 0.20, green: 0.72, blue: 0.42), urlString: "comgooglemaps://", category: .google, keywords: "navigation 地図"),
    LaunchableApp(id: "googledrive", name: "Google ドライブ", icon: "externaldrive.fill", accentColor: Color(red: 0.24, green: 0.62, blue: 0.96), urlString: "googledrive://", category: .google, keywords: "cloud storage クラウド"),
    LaunchableApp(id: "googlephotos", name: "Google フォト", icon: "photo.stack.fill", accentColor: Color(red: 0.96, green: 0.64, blue: 0.16), urlString: "googlephotos://", category: .google, keywords: "photos backup 写真"),
    LaunchableApp(id: "googletranslate", name: "Google 翻訳", icon: "character.book.closed.fill", accentColor: Color(red: 0.24, green: 0.52, blue: 0.96), urlString: "googletranslate://", category: .google, keywords: "translate english 英語"),

    // 動画・音楽
    LaunchableApp(id: "youtube", name: "YouTube", icon: "play.rectangle.fill", accentColor: Color(red: 0.96, green: 0.16, blue: 0.16), urlString: "youtube://", category: .media, keywords: "video movie 動画"),
    LaunchableApp(id: "youtubemusic", name: "YT Music", icon: "music.quarternote.3", accentColor: Color(red: 0.94, green: 0.20, blue: 0.24), urlString: "youtubemusic://", category: .media, keywords: "music 音楽"),
    LaunchableApp(id: "spotify", name: "Spotify", icon: "waveform", accentColor: Color(red: 0.12, green: 0.84, blue: 0.38), urlString: "spotify://", category: .media, keywords: "music song 音楽"),
    LaunchableApp(id: "netflix", name: "Netflix", icon: "film.fill", accentColor: Color(red: 0.90, green: 0.12, blue: 0.16), urlString: "nflx://", category: .media, keywords: "movie drama 映画"),
    LaunchableApp(id: "primevideo", name: "Prime Video", icon: "play.tv.fill", accentColor: Color(red: 0.14, green: 0.64, blue: 0.96), urlString: "aiv://", category: .media, keywords: "amazon movie アニメ 映画"),
    LaunchableApp(id: "tver", name: "TVer", icon: "tv.fill", accentColor: Color(red: 0.18, green: 0.66, blue: 0.96), urlString: "tver://", category: .media, keywords: "tv drama テレビ"),
    LaunchableApp(id: "abema", name: "ABEMA", icon: "play.circle.fill", accentColor: Color(red: 0.22, green: 0.82, blue: 0.42), urlString: "abematv://", category: .media, keywords: "tv anime ニュース"),
    LaunchableApp(id: "tiktok", name: "TikTok", icon: "music.mic", accentColor: Color(red: 0.94, green: 0.22, blue: 0.46), urlString: "snssdk1233://", category: .media, keywords: "short video ショート動画"),
    LaunchableApp(id: "kindle", name: "Kindle", icon: "books.vertical.fill", accentColor: Color(red: 0.18, green: 0.60, blue: 0.94), urlString: "kindle://", category: .media, keywords: "amazon book manga 漫画 電子書籍"),

    // ツール・AI
    LaunchableApp(id: "chatgpt", name: "ChatGPT", icon: "sparkles", accentColor: Color(red: 0.16, green: 0.74, blue: 0.58), urlString: "chatgpt://", category: .tools, keywords: "openai ai chat"),
    LaunchableApp(id: "gemini", name: "Gemini", icon: "sparkle", accentColor: Color(red: 0.34, green: 0.54, blue: 0.98), urlString: "https://gemini.google.com", category: .tools, keywords: "google ai"),
    LaunchableApp(id: "claude", name: "Claude", icon: "wand.and.stars", accentColor: Color(red: 0.88, green: 0.48, blue: 0.28), urlString: "claude://", category: .tools, keywords: "anthropic ai"),
    LaunchableApp(id: "notion", name: "Notion", icon: "doc.text.fill", accentColor: Color(red: 0.36, green: 0.38, blue: 0.42), urlString: "notion://", category: .tools, keywords: "memo wiki docs ノーション"),
    LaunchableApp(id: "paypay", name: "PayPay", icon: "yensign.circle.fill", accentColor: Color(red: 0.96, green: 0.18, blue: 0.26), urlString: "paypay://", category: .tools, keywords: "payment qr 決済 ペイペイ"),
    LaunchableApp(id: "rakutenpay", name: "楽天ペイ", icon: "qrcode", accentColor: Color(red: 0.86, green: 0.14, blue: 0.18), urlString: "rakutenpay://", category: .tools, keywords: "payment qr 決済"),
    LaunchableApp(id: "amazon", name: "Amazon", icon: "cart.fill", accentColor: Color(red: 0.98, green: 0.62, blue: 0.14), urlString: "com.amazon.mobile.shopping://", category: .tools, keywords: "shopping 通販 買い物"),
    LaunchableApp(id: "github", name: "GitHub", icon: "chevron.left.forwardslash.chevron.right", accentColor: Color(red: 0.34, green: 0.36, blue: 0.42), urlString: "github://", category: .tools, keywords: "code git 開発"),
    LaunchableApp(id: "yahoo", name: "Yahoo! JAPAN", icon: "newspaper.fill", accentColor: Color(red: 0.94, green: 0.20, blue: 0.22), urlString: "yjnews://", category: .tools, keywords: "news ニュース ヤフー"),
    LaunchableApp(id: "yahoo_transit", name: "Yahoo!乗換案内", icon: "tram.fill", accentColor: Color(red: 0.20, green: 0.68, blue: 0.46), urlString: "yjtransit://", category: .tools, keywords: "train route 電車 乗り換え")
]

struct AppLauncherCategoryChip: View {
    let category: AppCategory
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            Text(category.rawValue)
                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected ? .black : .white.opacity(0.88))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(isSelected ? Color.white : Color.white.opacity(0.14))
                )
                .overlay(
                    Capsule()
                        .stroke(Color.white.opacity(isSelected ? 0 : 0.22), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

struct AppLauncherTileButton: View {
    let app: LaunchableApp
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    app.accentColor.opacity(0.95),
                                    app.accentColor.opacity(0.68)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 60, height: 60)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.white.opacity(0.32), lineWidth: 1)
                        )
                        .shadow(color: app.accentColor.opacity(0.30), radius: 8, x: 0, y: 4)

                    Image(systemName: app.icon)
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundColor(.white)
                }

                Text(app.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white.opacity(0.95))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}

struct AppLauncherSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var searchText: String = ""
    @State private var selectedCategory: AppCategory = .all

    private var filteredApps: [LaunchableApp] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return launchableAppsCatalog.filter { app in
            let matchesCategory = (selectedCategory == .all || app.category == selectedCategory)
            if query.isEmpty {
                return matchesCategory
            }
            return matchesCategory && (
                app.name.lowercased().contains(query) ||
                app.keywords.lowercased().contains(query)
            )
        }
    }

    private let columns: [GridItem] = [
        GridItem(.adaptive(minimum: 74, maximum: 92), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 16/255, green: 30/255, blue: 15/255),
                        Color(red: 24/255, green: 44/255, blue: 20/255),
                        Color(red: 14/255, green: 24/255, blue: 13/255)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                VStack(spacing: 12) {
                    searchBarSection
                    categoryFilterSection
                    appsGridSection
                }
                .padding(.top, 8)
            }
            .navigationTitle(AppStrings.apps)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 32, height: 32)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.18))
                            )
                            .overlay(
                                Circle()
                                    .stroke(Color.white.opacity(0.24), lineWidth: 1)
                            )
                    }
                    .tint(.white)
                    .buttonStyle(.plain)
                    .accessibilityLabel(AppStrings.close)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var searchBarSection: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white.opacity(0.65))

            TextField("アプリ名・キーワードで検索", text: $searchText)
                .font(.system(size: 15))
                .foregroundColor(.white)
                .tint(.white)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassCard(cornerRadius: 16)
        .padding(.horizontal, 18)
    }

    private var categoryFilterSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AppCategory.allCases) { category in
                    AppLauncherCategoryChip(
                        category: category,
                        isSelected: selectedCategory == category
                    ) {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedCategory = category
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
        }
    }

    private var appsGridSection: some View {
        ScrollView(showsIndicators: false) {
            if filteredApps.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "app.dashed")
                        .font(.system(size: 34))
                        .foregroundColor(.white.opacity(0.45))
                    Text("該当するアプリが見つかりません")
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
            } else {
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(filteredApps) { app in
                        AppLauncherTileButton(app: app) {
                            launch(app)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
    }

    private func launch(_ app: LaunchableApp) {
        guard let url = URL(string: app.urlString) else { return }
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            openURL(url)
        }
    }
}
