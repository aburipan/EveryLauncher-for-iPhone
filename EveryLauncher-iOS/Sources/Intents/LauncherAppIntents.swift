import AppIntents
import Foundation

@MainActor
final class ShortcutNavigationController: ObservableObject {
    static let shared = ShortcutNavigationController()

    @Published var shouldOpenMemoEditor: Bool = false

    private init() {}

    func requestOpenMemoEditor() {
        shouldOpenMemoEditor = true
    }

    func consumeOpenMemoEditor() {
        shouldOpenMemoEditor = false
    }
}

struct OpenLiveActivityMemoIntent: AppIntent {
    static var title: LocalizedStringResource = "ライブアクティビティのメモ設定を開く"
    static var description = IntentDescription("Every Launcherを開き、ライブアクティビティのメモ設定画面を直接表示します。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            ShortcutNavigationController.shared.requestOpenMemoEditor()
        }
        return .result()
    }
}

struct EveryLauncherAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppIntents.AppShortcut] {
        AppIntents.AppShortcut(
            intent: OpenLiveActivityMemoIntent(),
            phrases: [
                "\(.applicationName)でライブアクティビティのメモ設定を開く",
                "\(.applicationName)のライブアクティビティメモを開く",
                "\(.applicationName)のメモ設定を開く"
            ],
            shortTitle: "ライブアクティビティ メモ設定",
            systemImageName: "note.text"
        )
    }
}
