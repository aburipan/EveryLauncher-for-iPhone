import SwiftUI
import UIKit
import EventKit

// MARK: - Glass Card Modifier (ぼかしの透明度を抑えたクリアグラス)
struct GlassCardStyle: ViewModifier {
    var cornerRadius: CGFloat = 24
    var highlightColor: Color = .clear

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .opacity(0.18)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.black.opacity(0.12))
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(highlightColor == .clear ? Color.white.opacity(0.07) : highlightColor.opacity(0.24))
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

// MARK: - White X Close Button
struct WhiteCloseCircleButton: View {
    let action: () -> Void
    var size: CGFloat = 36
    var iconSize: CGFloat = 14

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(.white)
                .foregroundColor(.white)
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(Color.black.opacity(0.32))
                )
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.14))
                )
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.28), lineWidth: 1)
                )
        }
        .buttonStyle(MemoCompactPillButtonStyle())
        .accessibilityLabel(AppStrings.close)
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
            : (isDestructive ? Color.red.opacity(0.42) : Color.white.opacity(0.16))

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

    var canDecreaseMemoFontSize: Bool { memoFontSizeIndex > 0 }
    var canIncreaseMemoFontSize: Bool { memoFontSizeIndex < Self.memoFontSizes.count - 1 }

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
    case expandedStopwatch
    case expandedTimer
    case memoEditor
}

// MARK: - Main Content View
struct ContentView: View {
    @StateObject private var weatherVM = WeatherViewModel()
    @StateObject private var calendarVM = CalendarViewModel()
    @StateObject private var timerModel = TimerControllerModel()
    @ObservedObject private var shortcutNav = ShortcutNavigationController.shared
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
                hour: currentHour,
                weather: weatherVM.weather,
                now: now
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
                            withAnimation(.easeOut(duration: 0.22)) { activeOverlay = .clock }
                        },
                        onOpenForecast: {
                            withAnimation(.easeInOut(duration: 0.25)) { currentPage = 0 }
                        },
                        onOpenCalendar: {
                            withAnimation(.easeInOut(duration: 0.25)) { currentPage = 2 }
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
                            withAnimation(.easeOut(duration: 0.22)) {
                                activeOverlay = .memoEditor
                            }
                        }
                    )
                    .tag(2)

                    ToolsPageView(
                        timerModel: timerModel,
                        onExpandStopwatch: {
                            withAnimation(.easeOut(duration: 0.22)) { activeOverlay = .expandedStopwatch }
                        },
                        onExpandTimer: {
                            withAnimation(.easeOut(duration: 0.22)) { activeOverlay = .expandedTimer }
                        }
                    )
                    .tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .allowsHitTesting(activeOverlay == nil)

                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { index in
                        Capsule()
                            .fill(currentPage == index ? Color.white : Color.white.opacity(0.35))
                            .frame(width: currentPage == index ? 22 : 7, height: 7)
                            .animation(.easeInOut(duration: 0.2), value: currentPage)
                    }
                }
                .padding(.bottom, 12)
                .opacity(activeOverlay == nil ? 1 : 0.35)
            }
            .padding(.top, 10)

            if let overlay = activeOverlay {
                OverlayContainerView(
                    overlay: overlay,
                    now: now,
                    timerModel: timerModel,
                    onClose: {
                        timerModel.isMemoKeyboardFocused = false
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        withAnimation(.easeOut(duration: 0.20)) {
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
                .presentationDetents([.height(500), .large])
                .presentationDragIndicator(.visible)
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
            if shortcutNav.shouldOpenMemoEditor {
                openMemoEditorFromShortcut()
            }
        }
        .onChange(of: shortcutNav.shouldOpenMemoEditor) { _, shouldOpen in
            if shouldOpen {
                openMemoEditorFromShortcut()
            }
        }
        .onOpenURL { url in
            handleIncomingURL(url)
        }
    }

    private func openMemoEditorFromShortcut() {
        shortcutNav.consumeOpenMemoEditor()
        showAppLauncher = false
        timerModel.showDurationPicker = false
        currentPage = 2
        withAnimation(.easeOut(duration: 0.22)) {
            activeOverlay = .memoEditor
        }
    }

    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "everylauncher" else { return }
        let host = url.host?.lowercased() ?? ""
        let path = url.path.lowercased()
        if host == "memo" || host == "liveactivity-memo" || path.contains("memo") {
            openMemoEditorFromShortcut()
        }
    }
}

// MARK: - Fullscreen Overlay View
struct OverlayContainerView: View {
    let overlay: ActiveOverlay
    let now: Date
    @ObservedObject var timerModel: TimerControllerModel
    let onClose: () -> Void

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let sideInset = max(geo.safeAreaInsets.leading, geo.safeAreaInsets.trailing, 24)
            let topBottomInset = max(geo.safeAreaInsets.top, geo.safeAreaInsets.bottom, 24)

            ZStack(alignment: .center) {
                Color.black.opacity(overlay == .memoEditor ? 0.56 : 0.48)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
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
                WhiteCloseCircleButton(action: onClose, size: 38, iconSize: 15)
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

// MARK: - Smooth Memo Editor Overlay Content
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
                .frame(minHeight: 72, alignment: .topLeading)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.black.opacity(0.28))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 1)
                )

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
                            timerModel.decreaseMemoFontSize()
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
                                    timerModel.setMemoFontSizeIndex(idx)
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
                            timerModel.increaseMemoFontSize()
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
                        .fill(Color.black.opacity(0.20))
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

                    if isMemoFocused {
                        Button("完了") {
                            dismissKeyboard()
                        }
                        .buttonStyle(LauncherPillStyle(mode: .compact))
                    }
                }
                .padding(.top, 2)
            }
            .padding(22)
            .frame(maxWidth: 520)
            .glassCard(
                cornerRadius: 26,
                highlight: hasActiveMemo ? Color.white.opacity(0.16) : .clear
            )
            .shadow(color: .black.opacity(0.35), radius: 24, x: 0, y: 12)
            .padding(.top, isLandscape ? 36 : 56)
            .padding(.bottom, 20)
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
        if totalMinutes >= 300 && totalMinutes < 600 {
            return "おはようございます"
        } else if totalMinutes >= 600 && totalMinutes < 990 {
            return "こんにちは"
        } else {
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

// MARK: - Page 2: Calendar Page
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
            .glassCard(cornerRadius: 999)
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

// MARK: - Modern Timer Duration Picker Sheet
struct TimerDurationPickerSheet: View {
    @ObservedObject var timerModel: TimerControllerModel
    @Environment(\.dismiss) private var dismiss

    private struct QuickPreset: Identifiable {
        let id: Int
        let label: String
        let hours: Int
        let minutes: Int
        let seconds: Int
    }

    private let quickPresets: [QuickPreset] = [
        QuickPreset(id: 60, label: "1分", hours: 0, minutes: 1, seconds: 0),
        QuickPreset(id: 180, label: "3分", hours: 0, minutes: 3, seconds: 0),
        QuickPreset(id: 300, label: "5分", hours: 0, minutes: 5, seconds: 0),
        QuickPreset(id: 600, label: "10分", hours: 0, minutes: 10, seconds: 0),
        QuickPreset(id: 900, label: "15分", hours: 0, minutes: 15, seconds: 0),
        QuickPreset(id: 1800, label: "30分", hours: 0, minutes: 30, seconds: 0),
        QuickPreset(id: 2700, label: "45分", hours: 0, minutes: 45, seconds: 0),
        QuickPreset(id: 3600, label: "1時間", hours: 1, minutes: 0, seconds: 0)
    ]

    private var totalSelectedSeconds: Int {
        timerModel.pickerHours * 3600 + timerModel.pickerMinutes * 60 + timerModel.pickerSeconds
    }

    private var formattedPreview: String {
        if timerModel.pickerHours > 0 {
            return String(format: "%02d : %02d : %02d", timerModel.pickerHours, timerModel.pickerMinutes, timerModel.pickerSeconds)
        } else {
            return String(format: "%02d : %02d", timerModel.pickerMinutes, timerModel.pickerSeconds)
        }
    }

    private var summaryText: String {
        var parts: [String] = []
        if timerModel.pickerHours > 0 { parts.append("\(timerModel.pickerHours)時間") }
        if timerModel.pickerMinutes > 0 { parts.append("\(timerModel.pickerMinutes)分") }
        if timerModel.pickerSeconds > 0 || parts.isEmpty { parts.append("\(timerModel.pickerSeconds)秒") }
        return parts.joined(separator: " ")
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 13/255, green: 20/255, blue: 18/255),
                    Color(red: 20/255, green: 32/255, blue: 27/255),
                    Color(red: 11/255, green: 16/255, blue: 15/255)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "timer")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color(red: 0.45, green: 0.88, blue: 0.68))
                        Text(AppStrings.timerDuration)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                    }

                    Spacer()

                    WhiteCloseCircleButton(action: { dismiss() }, size: 34, iconSize: 13)
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)

                VStack(spacing: 4) {
                    Text(formattedPreview)
                        .font(.system(size: 42, weight: .ultraLight))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.15), value: totalSelectedSeconds)

                    Text(summaryText)
                        .font(.caption.weight(.medium))
                        .foregroundColor(Color(red: 0.55, green: 0.90, blue: 0.74))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .glassCard(cornerRadius: 20)
                .padding(.horizontal, 20)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickPresets) { preset in
                            let isSelected = (totalSelectedSeconds == preset.id)
                            Button {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                    timerModel.pickerHours = preset.hours
                                    timerModel.pickerMinutes = preset.minutes
                                    timerModel.pickerSeconds = preset.seconds
                                }
                            } label: {
                                Text(preset.label)
                                    .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                                    .foregroundColor(isSelected ? Color(red: 14/255, green: 26/255, blue: 20/255) : .white.opacity(0.9))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? Color.white : Color.white.opacity(0.12))
                                    )
                                    .overlay(
                                        Capsule()
                                            .stroke(Color.white.opacity(isSelected ? 0 : 0.20), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }

                VStack(spacing: 6) {
                    HStack(spacing: 0) {
                        Text(AppStrings.hoursUnit)
                            .frame(maxWidth: .infinity)
                        Text(AppStrings.minutesUnit)
                            .frame(maxWidth: .infinity)
                        Text(AppStrings.secondsUnit)
                            .frame(maxWidth: .infinity)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(.top, 10)

                    HStack(spacing: 0) {
                        Picker(AppStrings.hoursUnit, selection: $timerModel.pickerHours) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(String(format: "%02d", h))
                                    .font(.system(size: 22, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundColor(.white)
                                    .tag(h)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)

                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 1, height: 110)

                        Picker(AppStrings.minutesUnit, selection: $timerModel.pickerMinutes) {
                            ForEach(0..<60, id: \.self) { m in
                                Text(String(format: "%02d", m))
                                    .font(.system(size: 22, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundColor(.white)
                                    .tag(m)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)

                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 1, height: 110)

                        Picker(AppStrings.secondsUnit, selection: $timerModel.pickerSeconds) {
                            ForEach(0..<60, id: \.self) { s in
                                Text(String(format: "%02d", s))
                                    .font(.system(size: 22, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundColor(.white)
                                    .tag(s)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)
                    }
                    .frame(height: 148)
                    .clipped()
                }
                .glassCard(cornerRadius: 22)
                .padding(.horizontal, 20)

                HStack(spacing: 12) {
                    Button {
                        timerModel.applyPickerDuration(startImmediately: false)
                        dismiss()
                    } label: {
                        Text(AppStrings.set)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LauncherPillStyle(mode: .standard, vPad: 12, fontSize: 15))
                    .disabled(totalSelectedSeconds == 0)
                    .opacity(totalSelectedSeconds == 0 ? 0.45 : 1.0)

                    Button {
                        timerModel.applyPickerDuration(startImmediately: true)
                        dismiss()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 13, weight: .bold))
                            Text(AppStrings.start)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LauncherPillStyle(mode: .primary, vPad: 12, fontSize: 15))
                    .disabled(totalSelectedSeconds == 0)
                    .opacity(totalSelectedSeconds == 0 ? 0.45 : 1.0)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Temperature Range Bar (コンパクト幅で降水確率を圧迫しない)
struct WeatherTempRangeBar: View {
    let lowTemp: Int
    let highTemp: Int
    let weekLow: Int
    let weekHigh: Int

    var body: some View {
        GeometryReader { geo in
            let totalWidth = geo.size.width
            let span = max(1, weekHigh - weekLow)
            let startRatio = CGFloat(max(0, lowTemp - weekLow)) / CGFloat(span)
            let endRatio = CGFloat(min(span, highTemp - weekLow)) / CGFloat(span)
            let barStart = totalWidth * startRatio
            let barWidth = max(6, totalWidth * (endRatio - startRatio))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.18))
                    .frame(height: 5)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.36, green: 0.78, blue: 1.0),
                                Color(red: 1.0, green: 0.70, blue: 0.24)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: barWidth, height: 5)
                    .offset(x: min(barStart, max(0, totalWidth - barWidth)))
            }
        }
        .frame(height: 5)
    }
}

// MARK: - Page 0: Integrated Weather Page (横スクロール24時間予報 + 縦スクロール7日間予報)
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
                        .foregroundColor(.white.opacity(0.78))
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
            .glassCard(cornerRadius: 999)
        }
        .buttonStyle(.plain)
        .disabled(weatherVM.isRefreshing)
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    Text("天気予報")
                        .font(.title3.weight(.semibold))
                        .foregroundColor(.white)

                    if let w = weatherVM.weather {
                        Text("\(w.currentTemp)° \(w.condition.label)")
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.white.opacity(0.85))
                            .lineLimit(1)
                    }

                    Spacer()

                    refreshButton
                }
                .padding(.top, 10)

                if let w = weatherVM.weather, (!w.hourly.isEmpty || !w.daily.isEmpty) {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 16) {
                            // 1. 24時間天気予報（横スクロール）
                            if !w.hourly.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "clock")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.75))
                                        Text(AppStrings.weatherNext24Hours)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.88))
                                    }

                                    Rectangle()
                                        .fill(Color.white.opacity(0.15))
                                        .frame(height: 0.5)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 12) {
                                            ForEach(Array(w.hourly.enumerated()), id: \.element.id) { index, item in
                                                VStack(spacing: 7) {
                                                    Text(index == 0 ? "現在" : item.timeLabel)
                                                        .font(.system(size: 13, weight: index == 0 ? .bold : .medium))
                                                        .monospacedDigit()
                                                        .foregroundColor(.white)
                                                        .lineLimit(1)

                                                    Text(item.condition.emoji(isDay: item.isDay))
                                                        .font(.system(size: 26))

                                                    Text(item.precipitationProbability > 0 ? "💧\(item.precipitationProbability)%" : " ")
                                                        .font(.system(size: 11, weight: .semibold))
                                                        .monospacedDigit()
                                                        .foregroundColor(Color(red: 0.54, green: 0.85, blue: 1.0))
                                                        .lineLimit(1)
                                                        .fixedSize(horizontal: true, vertical: false)
                                                        .frame(height: 14)

                                                    Text("\(item.temperature)°")
                                                        .font(.system(size: 16, weight: .semibold))
                                                        .monospacedDigit()
                                                        .foregroundColor(.white)
                                                        .lineLimit(1)
                                                }
                                                .frame(width: 54)
                                                .padding(.vertical, 6)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                        .fill(index == 0 ? Color.white.opacity(0.14) : Color.clear)
                                                )
                                            }
                                        }
                                        .padding(.horizontal, 2)
                                    }
                                }
                                .padding(16)
                                .glassCard(cornerRadius: 22)
                            }

                            // 2. 7日間天気予報（縦スクロール内に縦並び）
                            if !w.daily.isEmpty {
                                let weekLow = w.daily.map(\.lowTemp).min() ?? 0
                                let weekHigh = w.daily.map(\.highTemp).max() ?? 30

                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "calendar")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.75))
                                        Text(AppStrings.forecast7Days)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.88))
                                    }

                                    Rectangle()
                                        .fill(Color.white.opacity(0.15))
                                        .frame(height: 0.5)

                                    VStack(spacing: 0) {
                                        ForEach(Array(w.daily.enumerated()), id: \.element.id) { index, day in
                                            HStack(spacing: 5) {
                                                Text(day.dateLabel)
                                                    .font(.system(size: 14.5, weight: index == 0 ? .bold : .medium))
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.85)
                                                    .frame(width: 72, alignment: .leading)

                                                Text(day.condition.emoji(isDay: true))
                                                    .font(.system(size: 22))
                                                    .frame(width: 28, alignment: .center)

                                                Text("💧\(day.precipitationProbability)%")
                                                    .font(.system(size: 12.5, weight: .semibold))
                                                    .monospacedDigit()
                                                    .foregroundColor(
                                                        day.precipitationProbability > 0
                                                        ? Color(red: 0.54, green: 0.85, blue: 1.0)
                                                        : .white.opacity(0.62)
                                                    )
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                    .frame(width: 48, alignment: .leading)

                                                Spacer(minLength: 2)

                                                Text("\(day.lowTemp)°")
                                                    .font(.system(size: 14.5, weight: .medium))
                                                    .monospacedDigit()
                                                    .foregroundColor(.white.opacity(0.74))
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                    .frame(width: 30, alignment: .trailing)

                                                WeatherTempRangeBar(
                                                    lowTemp: day.lowTemp,
                                                    highTemp: day.highTemp,
                                                    weekLow: weekLow,
                                                    weekHigh: weekHigh
                                                )
                                                .frame(width: isLandscape ? 92 : 50, height: 5)

                                                Text("\(day.highTemp)°")
                                                    .font(.system(size: 14.5, weight: .semibold))
                                                    .monospacedDigit()
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                    .frame(width: 30, alignment: .trailing)
                                            }
                                            .padding(.vertical, 11)

                                            if index < w.daily.count - 1 {
                                                Rectangle()
                                                    .fill(Color.white.opacity(0.12))
                                                    .frame(height: 0.5)
                                            }
                                        }
                                    }
                                }
                                .padding(16)
                                .glassCard(cornerRadius: 22)
                            }
                        }
                        .padding(.bottom, 18)
                    }
                } else {
                    Text(weatherVM.statusMessage)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.85))
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard()
                    Spacer()
                }
            }
            .padding(.horizontal, isLandscape ? 24 : 20)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .onAppear {
                weatherVM.refreshIfNeeded()
            }
        }
    }
}

// MARK: - App Launcher Sheet (純正カレンダー, Googleカレンダー, 設定, カメラのみ)
enum LauncherTargetApp: String, CaseIterable, Identifiable {
    case appleCalendar
    case googleCalendar
    case settings
    case camera

    var id: String { rawValue }

    var name: String {
        switch self {
        case .appleCalendar: return "カレンダー"
        case .googleCalendar: return "Google カレンダー"
        case .settings: return "設定"
        case .camera: return "カメラ"
        }
    }

    var icon: String {
        switch self {
        case .appleCalendar: return "calendar"
        case .googleCalendar: return "calendar.badge.clock"
        case .settings: return "gearshape.fill"
        case .camera: return "camera.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .appleCalendar: return Color(red: 0.96, green: 0.28, blue: 0.26)
        case .googleCalendar: return Color(red: 0.24, green: 0.54, blue: 0.96)
        case .settings: return Color(red: 0.52, green: 0.55, blue: 0.60)
        case .camera: return Color(red: 0.30, green: 0.32, blue: 0.36)
        }
    }
}

struct SystemCameraView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
        }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(dismiss: dismiss)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let dismiss: DismissAction

        init(dismiss: DismissAction) {
            self.dismiss = dismiss
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
            }
            dismiss()
        }
    }
}

struct AppLauncherSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showInAppCamera = false

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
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

            VStack(spacing: 24) {
                HStack {
                    Text(AppStrings.apps)
                        .font(.title3.weight(.semibold))
                        .foregroundColor(.white)

                    Spacer()

                    WhiteCloseCircleButton(action: { dismiss() }, size: 36, iconSize: 14)
                }
                .padding(.horizontal, 22)
                .padding(.top, 20)

                Spacer(minLength: 0)

                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(LauncherTargetApp.allCases) { app in
                        Button {
                            launch(app)
                        } label: {
                            VStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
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
                                        .frame(width: 64, height: 64)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                                .stroke(Color.white.opacity(0.32), lineWidth: 1)
                                        )
                                        .shadow(color: app.accentColor.opacity(0.30), radius: 8, x: 0, y: 4)

                                    Image(systemName: app.icon)
                                        .font(.system(size: 27, weight: .semibold))
                                        .foregroundColor(.white)
                                }

                                Text(app.name)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .padding(.horizontal, 12)
                            .glassCard(cornerRadius: 22)
                        }
                        .buttonStyle(MemoCompactPillButtonStyle())
                    }
                }
                .padding(.horizontal, 22)
                .frame(maxWidth: 460)

                Spacer(minLength: 0)
            }
        }
        .fullScreenCover(isPresented: $showInAppCamera) {
            SystemCameraView()
                .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
    }

    private func launch(_ app: LauncherTargetApp) {
        switch app {
        case .appleCalendar:
            guard let url = URL(string: "calshow://") else { return }
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                openURL(url)
            }

        case .googleCalendar:
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                if let appURL = URL(string: "com.google.calendar://"),
                   UIApplication.shared.canOpenURL(appURL) {
                    openURL(appURL)
                } else if let altURL = URL(string: "googlecalendar://"),
                          UIApplication.shared.canOpenURL(altURL) {
                    openURL(altURL)
                } else if let webURL = URL(string: "https://calendar.google.com") {
                    openURL(webURL)
                }
            }

        case .settings:
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                openURL(url)
            }

        case .camera:
            if let cameraURL = URL(string: "camera://") {
                UIApplication.shared.open(cameraURL, options: [:]) { success in
                    if success {
                        DispatchQueue.main.async {
                            dismiss()
                        }
                    } else if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        DispatchQueue.main.async {
                            showInAppCamera = true
                        }
                    }
                }
            } else if UIImagePickerController.isSourceTypeAvailable(.camera) {
                showInAppCamera = true
            }
        }
    }
}import SwiftUI
import UIKit
import EventKit

// MARK: - Glass Card Modifier (ぼかしの透明度を抑えたクリアグラス)
struct GlassCardStyle: ViewModifier {
    var cornerRadius: CGFloat = 24
    var highlightColor: Color = .clear

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .opacity(0.18)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.black.opacity(0.12))
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(highlightColor == .clear ? Color.white.opacity(0.07) : highlightColor.opacity(0.24))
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

// MARK: - White X Close Button
struct WhiteCloseCircleButton: View {
    let action: () -> Void
    var size: CGFloat = 36
    var iconSize: CGFloat = 14

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(.white)
                .foregroundColor(.white)
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(Color.black.opacity(0.32))
                )
                .background(
                    Circle()
                        .fill(Color.white.opacity(0.14))
                )
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.28), lineWidth: 1)
                )
        }
        .buttonStyle(MemoCompactPillButtonStyle())
        .accessibilityLabel(AppStrings.close)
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
            : (isDestructive ? Color.red.opacity(0.42) : Color.white.opacity(0.16))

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

    var canDecreaseMemoFontSize: Bool { memoFontSizeIndex > 0 }
    var canIncreaseMemoFontSize: Bool { memoFontSizeIndex < Self.memoFontSizes.count - 1 }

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
    case expandedStopwatch
    case expandedTimer
    case memoEditor
}

// MARK: - Main Content View
struct ContentView: View {
    @StateObject private var weatherVM = WeatherViewModel()
    @StateObject private var calendarVM = CalendarViewModel()
    @StateObject private var timerModel = TimerControllerModel()
    @ObservedObject private var shortcutNav = ShortcutNavigationController.shared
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
                hour: currentHour,
                weather: weatherVM.weather,
                now: now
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
                            withAnimation(.easeOut(duration: 0.22)) { activeOverlay = .clock }
                        },
                        onOpenForecast: {
                            withAnimation(.easeInOut(duration: 0.25)) { currentPage = 0 }
                        },
                        onOpenCalendar: {
                            withAnimation(.easeInOut(duration: 0.25)) { currentPage = 2 }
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
                            withAnimation(.easeOut(duration: 0.22)) {
                                activeOverlay = .memoEditor
                            }
                        }
                    )
                    .tag(2)

                    ToolsPageView(
                        timerModel: timerModel,
                        onExpandStopwatch: {
                            withAnimation(.easeOut(duration: 0.22)) { activeOverlay = .expandedStopwatch }
                        },
                        onExpandTimer: {
                            withAnimation(.easeOut(duration: 0.22)) { activeOverlay = .expandedTimer }
                        }
                    )
                    .tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .allowsHitTesting(activeOverlay == nil)

                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { index in
                        Capsule()
                            .fill(currentPage == index ? Color.white : Color.white.opacity(0.35))
                            .frame(width: currentPage == index ? 22 : 7, height: 7)
                            .animation(.easeInOut(duration: 0.2), value: currentPage)
                    }
                }
                .padding(.bottom, 12)
                .opacity(activeOverlay == nil ? 1 : 0.35)
            }
            .padding(.top, 10)

            if let overlay = activeOverlay {
                OverlayContainerView(
                    overlay: overlay,
                    now: now,
                    timerModel: timerModel,
                    onClose: {
                        timerModel.isMemoKeyboardFocused = false
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        withAnimation(.easeOut(duration: 0.20)) {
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
                .presentationDetents([.height(500), .large])
                .presentationDragIndicator(.visible)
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
            if shortcutNav.shouldOpenMemoEditor {
                openMemoEditorFromShortcut()
            }
        }
        .onChange(of: shortcutNav.shouldOpenMemoEditor) { _, shouldOpen in
            if shouldOpen {
                openMemoEditorFromShortcut()
            }
        }
        .onOpenURL { url in
            handleIncomingURL(url)
        }
    }

    private func openMemoEditorFromShortcut() {
        shortcutNav.consumeOpenMemoEditor()
        showAppLauncher = false
        timerModel.showDurationPicker = false
        currentPage = 2
        withAnimation(.easeOut(duration: 0.22)) {
            activeOverlay = .memoEditor
        }
    }

    private func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "everylauncher" else { return }
        let host = url.host?.lowercased() ?? ""
        let path = url.path.lowercased()
        if host == "memo" || host == "liveactivity-memo" || path.contains("memo") {
            openMemoEditorFromShortcut()
        }
    }
}

// MARK: - Fullscreen Overlay View
struct OverlayContainerView: View {
    let overlay: ActiveOverlay
    let now: Date
    @ObservedObject var timerModel: TimerControllerModel
    let onClose: () -> Void

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let sideInset = max(geo.safeAreaInsets.leading, geo.safeAreaInsets.trailing, 24)
            let topBottomInset = max(geo.safeAreaInsets.top, geo.safeAreaInsets.bottom, 24)

            ZStack(alignment: .center) {
                Color.black.opacity(overlay == .memoEditor ? 0.56 : 0.48)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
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
                WhiteCloseCircleButton(action: onClose, size: 38, iconSize: 15)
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

// MARK: - Smooth Memo Editor Overlay Content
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
                .frame(minHeight: 72, alignment: .topLeading)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.black.opacity(0.28))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 1)
                )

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
                            timerModel.decreaseMemoFontSize()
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
                                    timerModel.setMemoFontSizeIndex(idx)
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
                            timerModel.increaseMemoFontSize()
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
                        .fill(Color.black.opacity(0.20))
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

                    if isMemoFocused {
                        Button("完了") {
                            dismissKeyboard()
                        }
                        .buttonStyle(LauncherPillStyle(mode: .compact))
                    }
                }
                .padding(.top, 2)
            }
            .padding(22)
            .frame(maxWidth: 520)
            .glassCard(
                cornerRadius: 26,
                highlight: hasActiveMemo ? Color.white.opacity(0.16) : .clear
            )
            .shadow(color: .black.opacity(0.35), radius: 24, x: 0, y: 12)
            .padding(.top, isLandscape ? 36 : 56)
            .padding(.bottom, 20)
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
        if totalMinutes >= 300 && totalMinutes < 600 {
            return "おはようございます"
        } else if totalMinutes >= 600 && totalMinutes < 990 {
            return "こんにちは"
        } else {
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

// MARK: - Page 2: Calendar Page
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
            .glassCard(cornerRadius: 999)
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

// MARK: - Modern Timer Duration Picker Sheet
struct TimerDurationPickerSheet: View {
    @ObservedObject var timerModel: TimerControllerModel
    @Environment(\.dismiss) private var dismiss

    private struct QuickPreset: Identifiable {
        let id: Int
        let label: String
        let hours: Int
        let minutes: Int
        let seconds: Int
    }

    private let quickPresets: [QuickPreset] = [
        QuickPreset(id: 60, label: "1分", hours: 0, minutes: 1, seconds: 0),
        QuickPreset(id: 180, label: "3分", hours: 0, minutes: 3, seconds: 0),
        QuickPreset(id: 300, label: "5分", hours: 0, minutes: 5, seconds: 0),
        QuickPreset(id: 600, label: "10分", hours: 0, minutes: 10, seconds: 0),
        QuickPreset(id: 900, label: "15分", hours: 0, minutes: 15, seconds: 0),
        QuickPreset(id: 1800, label: "30分", hours: 0, minutes: 30, seconds: 0),
        QuickPreset(id: 2700, label: "45分", hours: 0, minutes: 45, seconds: 0),
        QuickPreset(id: 3600, label: "1時間", hours: 1, minutes: 0, seconds: 0)
    ]

    private var totalSelectedSeconds: Int {
        timerModel.pickerHours * 3600 + timerModel.pickerMinutes * 60 + timerModel.pickerSeconds
    }

    private var formattedPreview: String {
        if timerModel.pickerHours > 0 {
            return String(format: "%02d : %02d : %02d", timerModel.pickerHours, timerModel.pickerMinutes, timerModel.pickerSeconds)
        } else {
            return String(format: "%02d : %02d", timerModel.pickerMinutes, timerModel.pickerSeconds)
        }
    }

    private var summaryText: String {
        var parts: [String] = []
        if timerModel.pickerHours > 0 { parts.append("\(timerModel.pickerHours)時間") }
        if timerModel.pickerMinutes > 0 { parts.append("\(timerModel.pickerMinutes)分") }
        if timerModel.pickerSeconds > 0 || parts.isEmpty { parts.append("\(timerModel.pickerSeconds)秒") }
        return parts.joined(separator: " ")
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 13/255, green: 20/255, blue: 18/255),
                    Color(red: 20/255, green: 32/255, blue: 27/255),
                    Color(red: 11/255, green: 16/255, blue: 15/255)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "timer")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color(red: 0.45, green: 0.88, blue: 0.68))
                        Text(AppStrings.timerDuration)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                    }

                    Spacer()

                    WhiteCloseCircleButton(action: { dismiss() }, size: 34, iconSize: 13)
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)

                VStack(spacing: 4) {
                    Text(formattedPreview)
                        .font(.system(size: 42, weight: .ultraLight))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.15), value: totalSelectedSeconds)

                    Text(summaryText)
                        .font(.caption.weight(.medium))
                        .foregroundColor(Color(red: 0.55, green: 0.90, blue: 0.74))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .glassCard(cornerRadius: 20)
                .padding(.horizontal, 20)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickPresets) { preset in
                            let isSelected = (totalSelectedSeconds == preset.id)
                            Button {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                    timerModel.pickerHours = preset.hours
                                    timerModel.pickerMinutes = preset.minutes
                                    timerModel.pickerSeconds = preset.seconds
                                }
                            } label: {
                                Text(preset.label)
                                    .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                                    .foregroundColor(isSelected ? Color(red: 14/255, green: 26/255, blue: 20/255) : .white.opacity(0.9))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? Color.white : Color.white.opacity(0.12))
                                    )
                                    .overlay(
                                        Capsule()
                                            .stroke(Color.white.opacity(isSelected ? 0 : 0.20), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }

                VStack(spacing: 6) {
                    HStack(spacing: 0) {
                        Text(AppStrings.hoursUnit)
                            .frame(maxWidth: .infinity)
                        Text(AppStrings.minutesUnit)
                            .frame(maxWidth: .infinity)
                        Text(AppStrings.secondsUnit)
                            .frame(maxWidth: .infinity)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white.opacity(0.6))
                    .padding(.top, 10)

                    HStack(spacing: 0) {
                        Picker(AppStrings.hoursUnit, selection: $timerModel.pickerHours) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(String(format: "%02d", h))
                                    .font(.system(size: 22, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundColor(.white)
                                    .tag(h)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)

                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 1, height: 110)

                        Picker(AppStrings.minutesUnit, selection: $timerModel.pickerMinutes) {
                            ForEach(0..<60, id: \.self) { m in
                                Text(String(format: "%02d", m))
                                    .font(.system(size: 22, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundColor(.white)
                                    .tag(m)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)

                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 1, height: 110)

                        Picker(AppStrings.secondsUnit, selection: $timerModel.pickerSeconds) {
                            ForEach(0..<60, id: \.self) { s in
                                Text(String(format: "%02d", s))
                                    .font(.system(size: 22, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundColor(.white)
                                    .tag(s)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)
                    }
                    .frame(height: 148)
                    .clipped()
                }
                .glassCard(cornerRadius: 22)
                .padding(.horizontal, 20)

                HStack(spacing: 12) {
                    Button {
                        timerModel.applyPickerDuration(startImmediately: false)
                        dismiss()
                    } label: {
                        Text(AppStrings.set)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LauncherPillStyle(mode: .standard, vPad: 12, fontSize: 15))
                    .disabled(totalSelectedSeconds == 0)
                    .opacity(totalSelectedSeconds == 0 ? 0.45 : 1.0)

                    Button {
                        timerModel.applyPickerDuration(startImmediately: true)
                        dismiss()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 13, weight: .bold))
                            Text(AppStrings.start)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LauncherPillStyle(mode: .primary, vPad: 12, fontSize: 15))
                    .disabled(totalSelectedSeconds == 0)
                    .opacity(totalSelectedSeconds == 0 ? 0.45 : 1.0)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Temperature Range Bar (コンパクト幅で降水確率を圧迫しない)
struct WeatherTempRangeBar: View {
    let lowTemp: Int
    let highTemp: Int
    let weekLow: Int
    let weekHigh: Int

    var body: some View {
        GeometryReader { geo in
            let totalWidth = geo.size.width
            let span = max(1, weekHigh - weekLow)
            let startRatio = CGFloat(max(0, lowTemp - weekLow)) / CGFloat(span)
            let endRatio = CGFloat(min(span, highTemp - weekLow)) / CGFloat(span)
            let barStart = totalWidth * startRatio
            let barWidth = max(6, totalWidth * (endRatio - startRatio))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.18))
                    .frame(height: 5)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.36, green: 0.78, blue: 1.0),
                                Color(red: 1.0, green: 0.70, blue: 0.24)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: barWidth, height: 5)
                    .offset(x: min(barStart, max(0, totalWidth - barWidth)))
            }
        }
        .frame(height: 5)
    }
}

// MARK: - Page 0: Integrated Weather Page (横スクロール24時間予報 + 縦スクロール7日間予報)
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
                        .foregroundColor(.white.opacity(0.78))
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
            .glassCard(cornerRadius: 999)
        }
        .buttonStyle(.plain)
        .disabled(weatherVM.isRefreshing)
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    Text("天気予報")
                        .font(.title3.weight(.semibold))
                        .foregroundColor(.white)

                    if let w = weatherVM.weather {
                        Text("\(w.currentTemp)° \(w.condition.label)")
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.white.opacity(0.85))
                            .lineLimit(1)
                    }

                    Spacer()

                    refreshButton
                }
                .padding(.top, 10)

                if let w = weatherVM.weather, (!w.hourly.isEmpty || !w.daily.isEmpty) {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 16) {
                            // 1. 24時間天気予報（横スクロール）
                            if !w.hourly.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "clock")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.75))
                                        Text(AppStrings.weatherNext24Hours)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.88))
                                    }

                                    Rectangle()
                                        .fill(Color.white.opacity(0.15))
                                        .frame(height: 0.5)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 12) {
                                            ForEach(Array(w.hourly.enumerated()), id: \.element.id) { index, item in
                                                VStack(spacing: 7) {
                                                    Text(index == 0 ? "現在" : item.timeLabel)
                                                        .font(.system(size: 13, weight: index == 0 ? .bold : .medium))
                                                        .monospacedDigit()
                                                        .foregroundColor(.white)
                                                        .lineLimit(1)

                                                    Text(item.condition.emoji(isDay: item.isDay))
                                                        .font(.system(size: 26))

                                                    Text(item.precipitationProbability > 0 ? "💧\(item.precipitationProbability)%" : " ")
                                                        .font(.system(size: 11, weight: .semibold))
                                                        .monospacedDigit()
                                                        .foregroundColor(Color(red: 0.54, green: 0.85, blue: 1.0))
                                                        .lineLimit(1)
                                                        .fixedSize(horizontal: true, vertical: false)
                                                        .frame(height: 14)

                                                    Text("\(item.temperature)°")
                                                        .font(.system(size: 16, weight: .semibold))
                                                        .monospacedDigit()
                                                        .foregroundColor(.white)
                                                        .lineLimit(1)
                                                }
                                                .frame(width: 54)
                                                .padding(.vertical, 6)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                        .fill(index == 0 ? Color.white.opacity(0.14) : Color.clear)
                                                )
                                            }
                                        }
                                        .padding(.horizontal, 2)
                                    }
                                }
                                .padding(16)
                                .glassCard(cornerRadius: 22)
                            }

                            // 2. 7日間天気予報（縦スクロール内に縦並び）
                            if !w.daily.isEmpty {
                                let weekLow = w.daily.map(\.lowTemp).min() ?? 0
                                let weekHigh = w.daily.map(\.highTemp).max() ?? 30

                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "calendar")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.75))
                                        Text(AppStrings.forecast7Days)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.88))
                                    }

                                    Rectangle()
                                        .fill(Color.white.opacity(0.15))
                                        .frame(height: 0.5)

                                    VStack(spacing: 0) {
                                        ForEach(Array(w.daily.enumerated()), id: \.element.id) { index, day in
                                            HStack(spacing: 5) {
                                                Text(day.dateLabel)
                                                    .font(.system(size: 14.5, weight: index == 0 ? .bold : .medium))
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.85)
                                                    .frame(width: 72, alignment: .leading)

                                                Text(day.condition.emoji(isDay: true))
                                                    .font(.system(size: 22))
                                                    .frame(width: 28, alignment: .center)

                                                Text("💧\(day.precipitationProbability)%")
                                                    .font(.system(size: 12.5, weight: .semibold))
                                                    .monospacedDigit()
                                                    .foregroundColor(
                                                        day.precipitationProbability > 0
                                                        ? Color(red: 0.54, green: 0.85, blue: 1.0)
                                                        : .white.opacity(0.62)
                                                    )
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                    .frame(width: 48, alignment: .leading)

                                                Spacer(minLength: 2)

                                                Text("\(day.lowTemp)°")
                                                    .font(.system(size: 14.5, weight: .medium))
                                                    .monospacedDigit()
                                                    .foregroundColor(.white.opacity(0.74))
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                    .frame(width: 30, alignment: .trailing)

                                                WeatherTempRangeBar(
                                                    lowTemp: day.lowTemp,
                                                    highTemp: day.highTemp,
                                                    weekLow: weekLow,
                                                    weekHigh: weekHigh
                                                )
                                                .frame(width: isLandscape ? 92 : 50, height: 5)

                                                Text("\(day.highTemp)°")
                                                    .font(.system(size: 14.5, weight: .semibold))
                                                    .monospacedDigit()
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                    .fixedSize(horizontal: true, vertical: false)
                                                    .frame(width: 30, alignment: .trailing)
                                            }
                                            .padding(.vertical, 11)

                                            if index < w.daily.count - 1 {
                                                Rectangle()
                                                    .fill(Color.white.opacity(0.12))
                                                    .frame(height: 0.5)
                                            }
                                        }
                                    }
                                }
                                .padding(16)
                                .glassCard(cornerRadius: 22)
                            }
                        }
                        .padding(.bottom, 18)
                    }
                } else {
                    Text(weatherVM.statusMessage)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.85))
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard()
                    Spacer()
                }
            }
            .padding(.horizontal, isLandscape ? 24 : 20)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .onAppear {
                weatherVM.refreshIfNeeded()
            }
        }
    }
}

// MARK: - App Launcher Sheet (純正カレンダー, Googleカレンダー, 設定, カメラのみ)
enum LauncherTargetApp: String, CaseIterable, Identifiable {
    case appleCalendar
    case googleCalendar
    case settings
    case camera

    var id: String { rawValue }

    var name: String {
        switch self {
        case .appleCalendar: return "カレンダー"
        case .googleCalendar: return "Google カレンダー"
        case .settings: return "設定"
        case .camera: return "カメラ"
        }
    }

    var icon: String {
        switch self {
        case .appleCalendar: return "calendar"
        case .googleCalendar: return "calendar.badge.clock"
        case .settings: return "gearshape.fill"
        case .camera: return "camera.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .appleCalendar: return Color(red: 0.96, green: 0.28, blue: 0.26)
        case .googleCalendar: return Color(red: 0.24, green: 0.54, blue: 0.96)
        case .settings: return Color(red: 0.52, green: 0.55, blue: 0.60)
        case .camera: return Color(red: 0.30, green: 0.32, blue: 0.36)
        }
    }
}

struct SystemCameraView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
        }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(dismiss: dismiss)
    }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let dismiss: DismissAction

        init(dismiss: DismissAction) {
            self.dismiss = dismiss
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
            }
            dismiss()
        }
    }
}

struct AppLauncherSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showInAppCamera = false

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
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

            VStack(spacing: 24) {
                HStack {
                    Text(AppStrings.apps)
                        .font(.title3.weight(.semibold))
                        .foregroundColor(.white)

                    Spacer()

                    WhiteCloseCircleButton(action: { dismiss() }, size: 36, iconSize: 14)
                }
                .padding(.horizontal, 22)
                .padding(.top, 20)

                Spacer(minLength: 0)

                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(LauncherTargetApp.allCases) { app in
                        Button {
                            launch(app)
                        } label: {
                            VStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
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
                                        .frame(width: 64, height: 64)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                                .stroke(Color.white.opacity(0.32), lineWidth: 1)
                                        )
                                        .shadow(color: app.accentColor.opacity(0.30), radius: 8, x: 0, y: 4)

                                    Image(systemName: app.icon)
                                        .font(.system(size: 27, weight: .semibold))
                                        .foregroundColor(.white)
                                }

                                Text(app.name)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .padding(.horizontal, 12)
                            .glassCard(cornerRadius: 22)
                        }
                        .buttonStyle(MemoCompactPillButtonStyle())
                    }
                }
                .padding(.horizontal, 22)
                .frame(maxWidth: 460)

                Spacer(minLength: 0)
            }
        }
        .fullScreenCover(isPresented: $showInAppCamera) {
            SystemCameraView()
                .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
    }

    private func launch(_ app: LauncherTargetApp) {
        switch app {
        case .appleCalendar:
            guard let url = URL(string: "calshow://") else { return }
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                openURL(url)
            }

        case .googleCalendar:
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                if let appURL = URL(string: "com.google.calendar://"),
                   UIApplication.shared.canOpenURL(appURL) {
                    openURL(appURL)
                } else if let altURL = URL(string: "googlecalendar://"),
                          UIApplication.shared.canOpenURL(altURL) {
                    openURL(altURL)
                } else if let webURL = URL(string: "https://calendar.google.com") {
                    openURL(webURL)
                }
            }

        case .settings:
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                openURL(url)
            }

        case .camera:
            if let cameraURL = URL(string: "camera://") {
                UIApplication.shared.open(cameraURL, options: [:]) { success in
                    if success {
                        DispatchQueue.main.async {
                            dismiss()
                        }
                    } else if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        DispatchQueue.main.async {
                            showInAppCamera = true
                        }
                    }
                }
            } else if UIImagePickerController.isSourceTypeAvailable(.camera) {
                showInAppCamera = true
            }
        }
    }
}
