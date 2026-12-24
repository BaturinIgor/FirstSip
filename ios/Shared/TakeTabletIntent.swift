import AppIntents
import Foundation

/// "Taken" from a widget, the Lock Screen timer or Shortcuts.
///
/// A `LiveActivityIntent` runs in the app's process: the app logs on its own store, exactly like the
/// reminder's button. The widget extension only needs the type to build its button.
struct TakeTabletIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log my tablet"
    static let description = IntentDescription("Logs today's tablet and starts the wait.")
    static let openAppWhenRun = false

    /// Set by the app at launch. Nil in the widget extension.
    @MainActor static var handler: (() async -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        await Self.handler?()
        return .result()
    }
}
