import SwiftData
import SwiftUI
import UserNotifications

@main
struct MorgentaktApp: App {
    @State private var store: Store?
    @Environment(\.scenePhase) private var phase

    init() {
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let demo = Demo.state
        let container = try? Persistence.makeContainer(inMemory: testing || demo != nil)
        let opened = container.map { Store(container: $0, live: !testing && demo == nil) }
        if let opened, let demo { Demo.fill(opened, state: demo) }
        _store = State(initialValue: opened)
        guard let opened, opened.live else { return }
        Store.current = opened
        // Both run before a reminder's button or a widget's button can reach the app.
        UNUserNotificationCenter.current().delegate = NotificationActions.shared
        ReminderScheduler.registerActions()
        TakeTabletIntent.handler = { Store.current?.quickTake() }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let store {
                    RootView().environment(store)
                } else {
                    // Never start over when saved data can't be opened: show this and write nothing.
                    StorageProblemView()
                }
            }
            .tint(Palette.action)
            .preferredColorScheme(Demo.dark ? .dark : nil)
            .task { await PlusStore.shared.load() }
        }
        .onChange(of: phase) { _, new in
            // A tablet logged from a widget or a reminder while the app was in the background.
            if new == .active, let store, store.live {
                store.reload()
                store.refreshOutside()
            }
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var tab = UserDefaults.standard.string(forKey: "tab") ?? "today"

    var body: some View {
        if store.profile.onboarded {
            TabView(selection: $tab) {
                TodayView().tabItem { Label("Today", systemImage: "sun.horizon") }.tag("today")
                HistoryView().tabItem { Label("History", systemImage: "calendar") }.tag("history")
                PlanView().tabItem { Label("Plan", systemImage: "list.bullet.rectangle") }.tag("plan")
            }
        } else {
            OnboardingView()
        }
    }
}

struct StorageProblemView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "externaldrive.badge.exclamationmark").font(.largeTitle).accessibilityHidden(true)
            Text("Your data can't be opened right now").font(.title2.bold())
            Text("Nothing was deleted. Restart the iPhone and open the app again. If this stays, check that the iPhone has free space.")
        }
        .multilineTextAlignment(.center)
        .padding(24)
    }
}
