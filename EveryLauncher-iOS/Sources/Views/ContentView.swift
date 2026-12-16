import SwiftUI
import UIKit
import EventKit
import CoreLocation

// MARK: - Glass Card Modifier
struct GlassCardStyle: ViewModifier {
    var cornerRadius: CGFloat = 24
    var highlightColor: Color = .clear

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.thinMaterial)
                        .opacity(0.92)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.black.opacity(0.22))
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(highlightColor == .clear ? Color.white.opacity(0.10) : highlightColor.opacity(0.32))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.24), lineWidth: 1)
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 24, highlight: Color = .clear) -> some View {
        modifier(GlassCardStyle(cornerRadius: cornerRadius, highlightColor: highlight))
    }
}

// MARK: - Calendar Events ViewModel
struct CalendarEventItem: Identifiable {
    let id: String
    let title: String
    let timeRangeLabel: String
    let isAllDay: Bool
}

@MainActor
final class CalendarEventsViewModel: ObservableObject {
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

// MARK: - Main ContentView
struct ContentView: View {
    @StateObject private var weatherVM = WeatherViewModel()
    @StateObject private var calendarVM = CalendarEventsViewModel()
    @StateObject private var timerModel = TimerControllerModel()
    @ObservedObject private var shortcutNav = ShortcutNavigationController.shared

    @State private var now = Date()
    @State private var currentPage = 0
    @State private var showAppLauncher = false
    @State private var activeOverlay: ActiveOverlay? = nil

    @Environment(\.scenePhase) private var scenePhase

    private let uiTicker = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    var body: some View {
        let hour = Calendar.current.component(.hour, from: now)
        let condition = weatherVM.weather?.condition ?? .clear

        ZStack {
            WeatherBackgroundView(
                condition: condition,
                hour: hour,
                weather: weatherVM.weather,
                now: now
            )

            VStack(spacing: 0) {
                TabView(selection: $currentPage) {
                    OverviewPageView(
                        now: now,
                        weatherVM: weatherVM,
                        calendarVM: calendarVM,
                        timerModel: timerModel,
                        onExpandClock: {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                activeOverlay = .clock
                            }
                        },
                        onExpandForecast: {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                activeOverlay = .forecast7Days
                            }
                        },
                        onOpenMemoEditor: {
                            withAnimation(.easeOut(duration: 0.22)) {
                                activeOverlay = .memoEditor
                            }
                        }
                    )
                    .tag(0)

                    ToolsPageView(
                        timerModel: timerModel,
                        onExpandStopwatch: {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                activeOverlay = .expandedStopwatch
                            }
                        },
                        onExpandTimer: {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                activeOverlay = .expandedTimer
                            }
                        }
                    )
                    .tag(1)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                bottomControls
            }

            if let overlay = activeOverlay {
                OverlayContainerView(
                    overlay: overlay,
                    now: now,
                    weatherVM: weatherVM,
                    timerModel: timerModel,
                    onClose: {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        withAnimation(.easeOut(duration: 0.2)) {
                            activeOverlay = nil
                        }
                    }
                )
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .sheet(isPresented: $showAppLauncher) {
            AppLauncherSheet()
        }
        .sheet(isPresented: $timerModel.showDurationPicker) {
            TimerDurationPickerSheet(timerModel: timerModel)
                .presentationDetents([.height(480), .medium])
                .presentationCornerRadius(32)
                .presentationBackground(.thinMaterial)
                .preferredColorScheme(.dark)
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            weatherVM.start()
            calendarVM.load()
            timerModel.recalculate()
            timerModel.syncLiveActivity()
            handleShortcutNavigationIfNeeded()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: shortcutNav.shouldOpenMemoEditor) { _, shouldOpen in
            if shouldOpen {
                handleShortcutNavigationIfNeeded()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                UIApplication.shared.isIdleTimerDisabled = true
                now = Date()
                weatherVM.refreshIfNeeded()
                calendarVM.load()
                timerModel.recalculate()
                timerModel.syncLiveActivity()
                handleShortcutNavigationIfNeeded()
            }
        }
        .onReceive(uiTicker) { tickDate in
            now = tickDate
            timerModel.recalculate()
        }
    }

    private func handleShortcutNavigationIfNeeded() {
        guard shortcutNav.shouldOpenMemoEditor else { return }
        shortcutNav.consumeOpenMemoEditor()
        showAppLauncher = false
        timerModel.showDurationPicker = false
        currentPage = 0
        withAnimation(.easeOut(duration: 0.22)) {
            activeOverlay = .memoEditor
        }
    }

    private var bottomControls: some View {
        HStack {
            HStack(spacing: 8) {
                ForEach(0..<2, id: \.self) { idx in
                    Circle()
                        .fill(currentPage == idx ? Color.white : Color.white.opacity(0.35))
                        .frame(width: 8, height: 8)
                }
            }

            Spacer()

            Button(AppStrings.appsButton) {
                showAppLauncher = true
            }
            .buttonStyle(LauncherPillStyle(mode: .standard))
        }
        .padding(.horizontal, 24)
        .padding(.top, 4)
        .padding(.bottom, 10)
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
            let sideInset = max(geo.safeAreaInsets.leading, geo.safeAreaInsets.trailing, 20)
            let topBottomInset = max(geo.safeAreaInsets.top, geo.safeAreaInsets.bottom, 24)

            ZStack(alignment: .center) {
                Color.black.opacity(overlay == .memoEditor ? 0.64 : 0.56)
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
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(
                            ZStack {
                                Circle()
                                    .fill(.thinMaterial)
                                    .opacity(0.90)
                                Circle()
                                    .fill(Color.black.opacity(0.24))
                                Circle()
                                    .fill(Color.white.opacity(0.14))
                            }
                        )
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.28), lineWidth: 1)
                        )
                }
                .tint(.white)
                .buttonStyle(MemoCompactPillButtonStyle())
                .accessibilityLabel(AppStrings.close)
                .padding(.top, max(geo.safeAreaInsets.top + 8, 16))
                .padding(.trailing, max(geo.safeAreaInsets.trailing + 16, 20))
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

    private func normalizedDayLabel(_ raw: String, index: Int) -> String {
        if index == 0 || raw == "Today" { return "今日" }
        if index == 1 || raw == "Tomorrow" { return "明日" }
        return raw
    }

    var body: some View {
        VStack(spacing: isLandscape ? 12 : 16) {
            Text(AppStrings.forecast7Days)
                .font(.title3.weight(.semibold))
                .foregroundColor(.white)
                .frame(minHeight: isLandscape ? 28 : 38)

            if let w = weatherVM.weather, !w.daily.isEmpty {
                let weekMin = w.daily.map(\.lowTemp).min() ?? 0
                let weekMax = w.daily.map(\.highTemp).max() ?? 30

                if isLandscape {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(Array(w.daily.enumerated()), id: \.element.id) { index, day in
                                VStack(spacing: 6) {
                                    Text(normalizedDayLabel(day.dateLabel, index: index))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)

                                    Text(day.condition.emoji(isDay: true))
                                        .font(.system(size: 32))

                                    Text(day.condition.label)
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.88))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)

                                    Text("\(day.highTemp)°")
                                        .font(.title3.weight(.semibold))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .foregroundColor(.white)

                                    Text("\(day.lowTemp)°")
                                        .font(.subheadline.weight(.regular))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .foregroundColor(.white.opacity(0.75))

                                    Text("💧\(day.precipitationProbability)%")
                                        .font(.caption.weight(.semibold))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .foregroundColor(Color(red: 0.52, green: 0.88, blue: 1.0))
                                }
                                .padding(.vertical, 12)
                                .padding(.horizontal, 12)
                                .frame(width: 118)
                                .glassCard(
                                    cornerRadius: 20,
                                    highlight: index == 0 ? Color.white.opacity(0.24) : .clear
                                )
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 10) {
                            ForEach(Array(w.daily.enumerated()), id: \.element.id) { index, day in
                                HStack(spacing: 8) {
                                    Text(normalizedDayLabel(day.dateLabel, index: index))
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .frame(width: 68, alignment: .leading)

                                    Text(day.condition.emoji(isDay: true))
                                        .font(.system(size: 24))
                                        .fixedSize(horizontal: true, vertical: false)

                                    Text("💧\(day.precipitationProbability)%")
                                        .font(.system(size: 12, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundColor(
                                            day.precipitationProbability > 0
                                            ? Color(red: 0.52, green: 0.88, blue: 1.0)
                                            : .white.opacity(0.6)
                                        )
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .frame(width: 48, alignment: .leading)
                                        .layoutPriority(2)

                                    Spacer(minLength: 2)

                                    HStack(spacing: 6) {
                                        Text("\(day.lowTemp)°")
                                            .font(.system(size: 14, weight: .medium))
                                            .monospacedDigit()
                                            .foregroundColor(.white.opacity(0.75))
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                            .frame(width: 30, alignment: .trailing)

                                        CompactTempRangeBar(
                                            low: day.lowTemp,
                                            high: day.highTemp,
                                            weekMin: weekMin,
                                            weekMax: weekMax
                                        )
                                        .frame(width: 48, height: 6)

                                        Text("\(day.highTemp)°")
                                            .font(.system(size: 15, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                            .frame(width: 30, alignment: .trailing)
                                    }
                                    .layoutPriority(2)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 13)
                                .glassCard(
                                    cornerRadius: 18,
                                    highlight: index == 0 ? Color.white.opacity(0.22) : .clear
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

private struct CompactTempRangeBar: View {
    let low: Int
    let high: Int
    let weekMin: Int
    let weekMax: Int

    var body: some View {
        GeometryReader { geo in
            let span = max(1, weekMax - weekMin)
            let startRatio = CGFloat(max(0, low - weekMin)) / CGFloat(span)
            let endRatio = CGFloat(min(span, high - weekMin)) / CGFloat(span)
            let barX = geo.size.width * startRatio
            let barW = max(8, geo.size.width * max(0.08, endRatio - startRatio))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.18))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.42, green: 0.80, blue: 1.0),
                                Color(red: 1.0, green: 0.72, blue: 0.34)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: min(geo.size.width - barX, barW))
                    .offset(x: barX)
            }
        }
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

        ScrollView(showsIndicators: false) {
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
                        .fill(Color.black.opacity(0.28))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 1)
                )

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
                    }

                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) {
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
                                    withAnimation(.easeOut(duration: 0.2)) {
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
                            withAnimation(.easeOut(duration: 0.2)) {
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
                        .fill(Color.black.opacity(0.22))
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
            .glassCard(
                cornerRadius: 26,
                highlight: hasActiveMemo ? Color.white.opacity(0.18) : .clear
            )
            .shadow(color: .black.opacity(0.35), radius: 24, x: 0, y: 12)
            .padding(.top, isLandscape ? 36 : 52)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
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

// MARK: - Page 1: Overview Page
struct OverviewPageView: View {
    let now: Date
    @ObservedObject var weatherVM: WeatherViewModel
    @ObservedObject var calendarVM: CalendarEventsViewModel
    @ObservedObject var timerModel: TimerControllerModel
    let onExpandClock: () -> Void
    let onExpandForecast: () -> Void
    let onOpenMemoEditor: () -> Void

    private var timeString: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ja_JP")
        fmt.dateFormat = "H:mm"
        return fmt.string(from: now)
    }

    private var dateString: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ja_JP")
        fmt.dateFormat = "M月d日 (E)"
        return fmt.string(from: now)
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height

            if isLandscape {
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        clockSection(isLandscape: true)
                        weatherCard(isLandscape: true)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .trailing, spacing: 10) {
                        topActionControlsRow
                        calendarCard(isLandscape: true)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 6)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 12) {
                        clockSection(isLandscape: false)
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 6) {
                            liveActivityMemoCompactButton
                            refreshButton
                        }
                        .padding(.top, 6)
                    }
                    weatherCard(isLandscape: false)
                    calendarCard(isLandscape: false)
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 6)
            }
        }
    }

    private var topActionControlsRow: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            liveActivityMemoCompactButton
            refreshButton
        }
    }

    private var liveActivityMemoCompactButton: some View {
        let trimmed = timerModel.liveActivityMemo.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasMemo = !trimmed.isEmpty

        return Button {
            onOpenMemoEditor()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: hasMemo ? "note.text" : "square.and.pencil")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(hasMemo ? .yellow : .white.opacity(0.9))

                Text(hasMemo ? trimmed : "メモ")
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: hasMemo ? 88 : nil)
            }
            .foregroundColor(.white.opacity(0.92))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                ZStack {
                    Capsule()
                        .fill(.thinMaterial)
                        .opacity(0.92)
                    Capsule()
                        .fill(Color.black.opacity(0.20))
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                }
            )
            .overlay(
                Capsule()
                    .stroke(hasMemo ? Color.yellow.opacity(0.45) : Color.white.opacity(0.22), lineWidth: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(MemoCompactPillButtonStyle())
    }

    private var refreshButton: some View {
        Button {
            weatherVM.refresh()
            calendarVM.load()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.clockwise")
                    .font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(weatherVM.isRefreshing ? 360 : 0))
                    .animation(
                        weatherVM.isRefreshing
                            ? .linear(duration: 0.9).repeatForever(autoreverses: false)
                            : .default,
                        value: weatherVM.isRefreshing
                    )

                if let updated = weatherVM.lastUpdatedText {
                    Text(updated)
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                }
            }
            .foregroundColor(.white.opacity(0.9))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                ZStack {
                    Capsule()
                        .fill(.thinMaterial)
                        .opacity(0.92)
                    Capsule()
                        .fill(Color.black.opacity(0.20))
                    Capsule()
                        .fill(Color.white.opacity(0.12))
                }
            )
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(weatherVM.isRefreshing)
    }

    private func clockSection(isLandscape: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(timeString)
                .font(.system(size: isLandscape ? 54 : 62, weight: .ultraLight))
                .minimumScaleFactor(0.75)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundColor(.white)

            HStack(spacing: 8) {
                Text(dateString)
                    .font(.title3.weight(.light))
                    .lineLimit(1)
                    .foregroundColor(.white.opacity(0.9))
                    .layoutPriority(1)

                Text(AppStrings.tapToExpand)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundColor(.white.opacity(0.55))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onExpandClock)
    }

    private func weatherCard(isLandscape: Bool) -> some View {
        VStack(alignment: .leading, spacing: isLandscape ? 8 : 12) {
            if let w = weatherVM.weather {
                HStack(alignment: .center, spacing: 10) {
                    Text(w.condition.emoji(isDay: w.isDay))
                        .font(.system(size: isLandscape ? 32 : 38))

                    Text("\(w.currentTemp)°C")
                        .font(.system(size: isLandscape ? 28 : 34, weight: .light))
                        .monospacedDigit()
                        .foregroundColor(.white)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.condition.label)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .foregroundColor(.white)

                        Text(AppStrings.highLow(w.todayHigh, w.todayLow))
                            .font(.caption)
                            .lineLimit(1)
                            .foregroundColor(.white.opacity(0.82))
                    }

                    Spacer(minLength: 4)

                    Text(AppStrings.tapFor7Days)
                        .font(.caption2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundColor(.white.opacity(0.65))
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(w.hourly.prefix(12)) { item in
                            VStack(spacing: 4) {
                                Text(item.timeLabel)
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.78))

                                Text(item.condition.emoji(isDay: item.isDay))
                                    .font(.body)

                                Text("\(item.temperature)°")
                                    .font(.caption.weight(.medium))
                                    .monospacedDigit()
                                    .foregroundColor(.white)

                                if item.precipitationProbability > 0 {
                                    Text("💧\(item.precipitationProbability)%")
                                        .font(.system(size: 10))
                                        .foregroundColor(Color(red: 0.45, green: 0.85, blue: 1.0))
                                } else {
                                    Text(" ")
                                        .font(.system(size: 10))
                                }
                            }
                            .frame(minWidth: 38)
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(.white)
                    Text(weatherVM.statusMessage)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.85))
                }
                .padding(.vertical, 12)
            }
        }
        .padding(isLandscape ? 14 : 18)
        .glassCard()
        .contentShape(Rectangle())
        .onTapGesture(perform: onExpandForecast)
    }

    private func calendarCard(isLandscape: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(AppStrings.upcomingEvents)
                .font(.headline)
                .foregroundColor(.white)

            if calendarVM.events.isEmpty {
                Spacer(minLength: 4)
                Text(calendarVM.permissionGranted ? AppStrings.noEvents : AppStrings.calendarPermissionHint)
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.75))
                Spacer(minLength: 4)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(calendarVM.events) { ev in
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color.white.opacity(0.8))
                                    .frame(width: 3, height: 28)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ev.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundColor(.white)
                                        .lineLimit(1)

                                    Text(ev.timeRangeLabel)
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.75))
                                }

                                Spacer()
                            }
                        }
                    }
                }
            }
        }
        .padding(isLandscape ? 14 : 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassCard()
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

    private let quickPresets: [(label: String, hours: Int, minutes: Int, seconds: Int)] = [
        ("1分", 0, 1, 0),
        ("3分", 0, 3, 0),
        ("5分", 0, 5, 0),
        ("10分", 0, 10, 0),
        ("15分", 0, 15, 0),
        ("30分", 0, 30, 0)
    ]

    private var formattedPreview: String {
        String(format: "%02d : %02d : %02d", timerModel.pickerHours, timerModel.pickerMinutes, timerModel.pickerSeconds)
    }

    private var isZeroDuration: Bool {
        timerModel.pickerHours == 0 && timerModel.pickerMinutes == 0 && timerModel.pickerSeconds == 0
    }

    var body: some View {
        VStack(spacing: 18) {
            // ヘッダー（タイトル + 白のバツ閉じるボタン）
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "timer")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white.opacity(0.85))
                    Text(AppStrings.timerDuration)
                        .font(.headline.weight(.semibold))
                        .foregroundColor(.white)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.16)))
                        .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))
                }
                .tint(.white)
                .buttonStyle(.plain)
                .accessibilityLabel(AppStrings.close)
            }
            .padding(.top, 6)

            // モダン・デジタルプレビュー表示
            VStack(spacing: 4) {
                Text(formattedPreview)
                    .font(.system(size: 38, weight: .ultraLight, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.16), value: formattedPreview)

                HStack(spacing: 44) {
                    Text(AppStrings.hoursUnit)
                    Text(AppStrings.minutesUnit)
                    Text(AppStrings.secondsUnit)
                }
                .font(.caption2.weight(.medium))
                .foregroundColor(.white.opacity(0.55))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.black.opacity(0.28))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )

            // クイックプリセットチップ
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickPresets, id: \.label) { preset in
                        let isSelected = timerModel.pickerHours == preset.hours
                            && timerModel.pickerMinutes == preset.minutes
                            && timerModel.pickerSeconds == preset.seconds

                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                timerModel.pickerHours = preset.hours
                                timerModel.pickerMinutes = preset.minutes
                                timerModel.pickerSeconds = preset.seconds
                            }
                        } label: {
                            Text(preset.label)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(isSelected ? Color(red: 24/255, green: 48/255, blue: 16/255) : .white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? Color.white.opacity(0.95) : Color.white.opacity(0.14))
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(Color.white.opacity(0.22), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 2)
            }

            // ドラムロールピッカー（ガラス枠コンテナ）
            HStack(spacing: 0) {
                Picker(AppStrings.hoursUnit, selection: $timerModel.pickerHours) {
                    ForEach(0..<24, id: \.self) { h in
                        Text("\(h) \(AppStrings.hoursUnit)")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.white)
                            .tag(h)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)

                Picker(AppStrings.minutesUnit, selection: $timerModel.pickerMinutes) {
                    ForEach(0..<60, id: \.self) { m in
                        Text("\(m) \(AppStrings.minutesUnit)")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.white)
                            .tag(m)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)

                Picker(AppStrings.secondsUnit, selection: $timerModel.pickerSeconds) {
                    ForEach(0..<60, id: \.self) { s in
                        Text("\(s) \(AppStrings.secondsUnit)")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.white)
                            .tag(s)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
            }
            .frame(height: 140)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.black.opacity(0.24))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )

            // アクションボタン群
            HStack(spacing: 10) {
                Button(AppStrings.cancel) {
                    dismiss()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard, hPad: 16, vPad: 11, fontSize: 14))

                Spacer()

                Button(AppStrings.set) {
                    timerModel.applyPickerDuration(startImmediately: false)
                    dismiss()
                }
                .buttonStyle(LauncherPillStyle(mode: .standard, hPad: 18, vPad: 11, fontSize: 14))
                .disabled(isZeroDuration)
                .opacity(isZeroDuration ? 0.45 : 1.0)

                Button {
                    timerModel.applyPickerDuration(startImmediately: true)
                    dismiss()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(AppStrings.start)
                    }
                }
                .buttonStyle(LauncherPillStyle(mode: .primary, hPad: 22, vPad: 11, fontSize: 14))
                .disabled(isZeroDuration)
                .opacity(isZeroDuration ? 0.45 : 1.0)
            }
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(Color.black.opacity(0.52).ignoresSafeArea())
    }
}

// MARK: - Launcher Pill Button Style
struct LauncherPillStyle: ButtonStyle {
    enum Mode { case primary, standard, compact, destructive }
    let mode: Mode
    var hPad: CGFloat? = nil
    var vPad: CGFloat? = nil
    var fontSize: CGFloat? = nil

    func makeBody(configuration: Configuration) -> some View {
        let defaultHPad: CGFloat = mode == .compact ? 11 : 18
        let defaultVPad: CGFloat = mode == .compact ? 6 : 10
        let defaultFontSize: CGFloat = mode == .compact ? 12 : 14

        configuration.label
            .font(.system(size: fontSize ?? defaultFontSize, weight: .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundColor(foregroundColor)
            .padding(.horizontal, hPad ?? defaultHPad)
            .padding(.vertical, vPad ?? defaultVPad)
            .background(Capsule().fill(backgroundColor))
            .overlay(Capsule().stroke(borderColor, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }

    private var foregroundColor: Color {
        switch mode {
        case .primary: return Color(red: 24/255, green: 48/255, blue: 16/255)
        case .standard, .compact, .destructive: return .white
        }
    }

    private var backgroundColor: Color {
        switch mode {
        case .primary: return Color.white.opacity(0.92)
        case .standard: return Color.white.opacity(0.20)
        case .compact: return Color.white.opacity(0.16)
        case .destructive: return Color(red: 0.85, green: 0.25, blue: 0.28).opacity(0.65)
        }
    }

    private var borderColor: Color {
        switch mode {
        case .primary: return Color.clear
        case .standard, .compact: return Color.white.opacity(0.26)
        case .destructive: return Color(red: 1.0, green: 0.55, blue: 0.55).opacity(0.45)
        }
    }
}

// MARK: - App Launcher Sheet
struct LaunchableApp: Identifiable {
    let id = UUID()
    let name: String
    let subtitle: String
    let symbol: String
    let accentColor: Color
    let urlString: String
}

struct AppLauncherSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var searchText = ""

    private let apps: [LaunchableApp] = [
        // 検索・ブラウザ・AI
        LaunchableApp(name: "Safari", subtitle: "Webブラウザ", symbol: "safari.fill", accentColor: Color(red: 0.16, green: 0.56, blue: 0.98), urlString: "https://www.google.com"),
        LaunchableApp(name: "Google", subtitle: "検索・Discover", symbol: "magnifyingglass.circle.fill", accentColor: Color(red: 0.26, green: 0.52, blue: 0.96), urlString: "google://"),
        LaunchableApp(name: "Chrome", subtitle: "Google Chrome", symbol: "globe.americas.fill", accentColor: Color(red: 0.20, green: 0.66, blue: 0.33), urlString: "googlechrome://"),
        LaunchableApp(name: "ChatGPT", subtitle: "OpenAI アシスタント", symbol: "sparkles", accentColor: Color(red: 0.06, green: 0.64, blue: 0.50), urlString: "chatgpt://"),
        LaunchableApp(name: "Gemini", subtitle: "Google AI アシスタント", symbol: "wand.and.stars", accentColor: Color(red: 0.45, green: 0.42, blue: 0.96), urlString: "googlegemini://"),
        LaunchableApp(name: "Claude", subtitle: "Anthropic AI", symbol: "brain.head.profile", accentColor: Color(red: 0.85, green: 0.46, blue: 0.32), urlString: "claude://"),

        // コミュニケーション・SNS
        LaunchableApp(name: "電話", subtitle: "通話・履歴", symbol: "phone.fill", accentColor: Color(red: 0.20, green: 0.78, blue: 0.35), urlString: "tel://"),
        LaunchableApp(name: "メッセージ", subtitle: "SMS / iMessage", symbol: "message.fill", accentColor: Color(red: 0.22, green: 0.80, blue: 0.38), urlString: "sms://"),
        LaunchableApp(name: "FaceTime", subtitle: "ビデオ通話", symbol: "video.fill", accentColor: Color(red: 0.18, green: 0.76, blue: 0.34), urlString: "facetime://"),
        LaunchableApp(name: "メール", subtitle: "Apple Mail", symbol: "envelope.fill", accentColor: Color(red: 0.20, green: 0.58, blue: 0.96), urlString: "mailto:"),
        LaunchableApp(name: "Gmail", subtitle: "Google メール", symbol: "envelope.badge.fill", accentColor: Color(red: 0.92, green: 0.26, blue: 0.21), urlString: "googlegmail://"),
        LaunchableApp(name: "LINE", subtitle: "トーク・通話", symbol: "bubble.left.and.bubble.right.fill", accentColor: Color(red: 0.02, green: 0.78, blue: 0.33), urlString: "line://"),
        LaunchableApp(name: "X (Twitter)", subtitle: "タイムライン", symbol: "at.circle.fill", accentColor: Color(red: 0.28, green: 0.32, blue: 0.38), urlString: "twitter://"),
        LaunchableApp(name: "Instagram", subtitle: "写真・リール", symbol: "camera.aperture", accentColor: Color(red: 0.88, green: 0.24, blue: 0.52), urlString: "instagram://"),
        LaunchableApp(name: "Threads", subtitle: "テキストSNS", symbol: "number.circle.fill", accentColor: Color(red: 0.32, green: 0.34, blue: 0.40), urlString: "barcelona://"),
        LaunchableApp(name: "Discord", subtitle: "ボイス・チャット", symbol: "headphones.circle.fill", accentColor: Color(red: 0.35, green: 0.40, blue: 0.95), urlString: "discord://"),
        LaunchableApp(name: "Slack", subtitle: "ワークスペース", symbol: "number.square.fill", accentColor: Color(red: 0.48, green: 0.20, blue: 0.52), urlString: "slack://"),
        LaunchableApp(name: "Zoom", subtitle: "オンライン会議", symbol: "video.bubble.left.fill", accentColor: Color(red: 0.18, green: 0.55, blue: 0.98), urlString: "zoomus://"),

        // 動画・音楽・エンタメ
        LaunchableApp(name: "YouTube", subtitle: "動画・配信", symbol: "play.rectangle.fill", accentColor: Color(red: 0.96, green: 0.18, blue: 0.18), urlString: "youtube://"),
        LaunchableApp(name: "YouTube Music", subtitle: "音楽ストリーミング", symbol: "play.circle.fill", accentColor: Color(red: 0.92, green: 0.20, blue: 0.22), urlString: "youtubemusic://"),
        LaunchableApp(name: "ミュージック", subtitle: "Apple Music", symbol: "music.note", accentColor: Color(red: 0.96, green: 0.24, blue: 0.36), urlString: "music://"),
        LaunchableApp(name: "Spotify", subtitle: "音楽・ポッドキャスト", symbol: "dot.radiowaves.left.and.right", accentColor: Color(red: 0.11, green: 0.73, blue: 0.33), urlString: "spotify://"),
        LaunchableApp(name: "Podcast", subtitle: "Apple Podcast", symbol: "antenna.radiowaves.left.and.right", accentColor: Color(red: 0.62, green: 0.28, blue: 0.92), urlString: "podcasts://"),
        LaunchableApp(name: "Netflix", subtitle: "映画・ドラマ", symbol: "film.fill", accentColor: Color(red: 0.88, green: 0.10, blue: 0.14), urlString: "nflx://"),
        LaunchableApp(name: "Prime Video", subtitle: "Amazon プライムビデオ", symbol: "play.tv.fill", accentColor: Color(red: 0.08, green: 0.62, blue: 0.88), urlString: "aiv://"),
        LaunchableApp(name: "TVer", subtitle: "見逃し配信", symbol: "tv.fill", accentColor: Color(red: 0.16, green: 0.64, blue: 0.94), urlString: "tver://"),
        LaunchableApp(name: "ABEMA", subtitle: "テレビ・アニメ", symbol: "sparkles.tv.fill", accentColor: Color(red: 0.20, green: 0.78, blue: 0.36), urlString: "abematv://"),
        LaunchableApp(name: "TikTok", subtitle: "ショート動画", symbol: "music.note.tv.fill", accentColor: Color(red: 0.16, green: 0.18, blue: 0.24), urlString: "snssdk1233://"),
        LaunchableApp(name: "Kindle", subtitle: "電子書籍", symbol: "book.fill", accentColor: Color(red: 0.18, green: 0.56, blue: 0.88), urlString: "kindle://"),

        // 地図・移動・天気
        LaunchableApp(name: "マップ", subtitle: "Apple マップ・ナビ", symbol: "map.fill", accentColor: Color(red: 0.22, green: 0.74, blue: 0.42), urlString: "maps://"),
        LaunchableApp(name: "Google マップ", subtitle: "ナビ・周辺検索", symbol: "mappin.and.ellipse", accentColor: Color(red: 0.24, green: 0.68, blue: 0.42), urlString: "comgooglemaps://"),
        LaunchableApp(name: "Yahoo!乗換案内", subtitle: "路線・時刻表", symbol: "tram.fill", accentColor: Color(red: 0.94, green: 0.22, blue: 0.22), urlString: "yjtransit://"),
        LaunchableApp(name: "天気", subtitle: "Apple 天気予報", symbol: "cloud.sun.fill", accentColor: Color(red: 0.24, green: 0.64, blue: 0.96), urlString: "weather://"),

        // 仕事効率化・ノート・クラウド
        LaunchableApp(name: "カレンダー", subtitle: "予定・スケジュール", symbol: "calendar", accentColor: Color(red: 0.94, green: 0.26, blue: 0.24), urlString: "calshow://"),
        LaunchableApp(name: "リマインダー", subtitle: "タスク・ToDo", symbol: "checklist", accentColor: Color(red: 0.20, green: 0.58, blue: 0.96), urlString: "x-apple-reminderkit://"),
        LaunchableApp(name: "メモ", subtitle: "Apple メモ", symbol: "note.text", accentColor: Color(red: 0.95, green: 0.74, blue: 0.14), urlString: "mobilenotes://"),
        LaunchableApp(name: "Notion", subtitle: "ドキュメント・Wiki", symbol: "doc.text.fill", accentColor: Color(red: 0.30, green: 0.32, blue: 0.36), urlString: "notion://"),
        LaunchableApp(name: "Google ドライブ", subtitle: "クラウドストレージ", symbol: "externaldrive.fill.badge.icloud", accentColor: Color(red: 0.22, green: 0.64, blue: 0.92), urlString: "googledrive://"),
        LaunchableApp(name: "ファイル", subtitle: "iCloud Drive / ローカル", symbol: "folder.fill", accentColor: Color(red: 0.20, green: 0.58, blue: 0.96), urlString: "shareddocuments://"),
        LaunchableApp(name: "翻訳", subtitle: "Apple 翻訳", symbol: "character.bubble.fill", accentColor: Color(red: 0.18, green: 0.64, blue: 0.88), urlString: "translate://"),

        // 写真・決済・ショッピング・システム
        LaunchableApp(name: "写真", subtitle: "アルバム・ライブラリ", symbol: "photo.on.rectangle.angled", accentColor: Color(red: 0.95, green: 0.52, blue: 0.22), urlString: "photos-redirect://"),
        LaunchableApp(name: "カメラ", subtitle: "写真・ビデオ撮影", symbol: "camera.fill", accentColor: Color(red: 0.42, green: 0.45, blue: 0.50), urlString: "camera://"),
        LaunchableApp(name: "PayPay", subtitle: "スマホ決済", symbol: "qrcode.viewfinder", accentColor: Color(red: 0.96, green: 0.18, blue: 0.24), urlString: "paypay://"),
        LaunchableApp(name: "ウォレット", subtitle: "Apple Pay / カード", symbol: "wallet.pass.fill", accentColor: Color(red: 0.22, green: 0.24, blue: 0.28), urlString: "shoebox://"),
        LaunchableApp(name: "Amazon", subtitle: "ショッピング", symbol: "cart.fill", accentColor: Color(red: 0.96, green: 0.60, blue: 0.14), urlString: "com.amazon.mobile.shopping://"),
        LaunchableApp(name: "楽天市場", subtitle: "ネットショッピング", symbol: "bag.fill", accentColor: Color(red: 0.78, green: 0.12, blue: 0.16), urlString: "rakutenichiba://"),
        LaunchableApp(name: "時計", subtitle: "アラーム・タイマー", symbol: "alarm.fill", accentColor: Color(red: 0.96, green: 0.58, blue: 0.14), urlString: "clock-alarm://"),
        LaunchableApp(name: "ヘルスケア", subtitle: "歩数・睡眠データ", symbol: "heart.fill", accentColor: Color(red: 0.96, green: 0.24, blue: 0.34), urlString: "x-apple-health://"),
        LaunchableApp(name: "App Store", subtitle: "アプリの入手・更新", symbol: "apple.logo", accentColor: Color(red: 0.16, green: 0.54, blue: 0.96), urlString: "itms-apps://"),
        LaunchableApp(name: "ショートカット", subtitle: "オートメーション", symbol: "square.stack.3d.up.fill", accentColor: Color(red: 0.34, green: 0.38, blue: 0.92), urlString: "shortcuts://"),
        LaunchableApp(name: "設定", subtitle: "iOS システム設定", symbol: "gearshape.fill", accentColor: Color(red: 0.48, green: 0.52, blue: 0.58), urlString: UIApplication.openSettingsURLString)
    ]

    private var filteredApps: [LaunchableApp] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return apps }
        return apps.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed) ||
            $0.subtitle.localizedCaseInsensitiveContains(trimmed)
        }
    }

    private let columns = [
        GridItem(.adaptive(minimum: 102, maximum: 140), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 14/255, green: 20/255, blue: 26/255)
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.white.opacity(0.6))
                            TextField(AppStrings.searchAppsPlaceholder, text: $searchText)
                                .foregroundColor(.white)
                                .autocorrectionDisabled()
                            if !searchText.isEmpty {
                                Button {
                                    searchText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.white.opacity(0.6))
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.1))
                        )

                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(filteredApps) { app in
                                Button {
                                    launch(app)
                                } label: {
                                    VStack(spacing: 10) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                .fill(app.accentColor.gradient)
                                                .frame(width: 56, height: 56)
                                                .shadow(color: app.accentColor.opacity(0.35), radius: 8, x: 0, y: 4)

                                            Image(systemName: app.symbol)
                                                .font(.system(size: 24, weight: .semibold))
                                                .foregroundColor(.white)
                                        }

                                        VStack(spacing: 2) {
                                            Text(app.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundColor(.white)
                                                .lineLimit(1)

                                            Text(app.subtitle)
                                                .font(.caption2)
                                                .foregroundColor(.white.opacity(0.6))
                                                .lineLimit(1)
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .padding(.horizontal, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                                            .fill(Color.white.opacity(0.08))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                                            .stroke(Color.white.opacity(0.14), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(AppStrings.launcherTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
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

    private func launch(_ app: LaunchableApp) {
        guard let url = URL(string: app.urlString) else { return }
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            openURL(url)
        }
    }
}
