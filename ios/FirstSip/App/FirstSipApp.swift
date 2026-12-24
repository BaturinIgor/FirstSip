import SwiftData
import SwiftUI

@main
struct FirstSipApp: App {
    @State private var store: Store?

    init() {
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let demo = Demo.state
        let container = try? Persistence.makeContainer(inMemory: testing || demo != nil)
        let opened = container.map { Store(context: $0.mainContext, live: !testing && demo == nil) }
        if let opened, let demo { Demo.fill(opened, state: demo) }
        _store = State(initialValue: opened)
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
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var tab = UserDefaults.standard.string(forKey: "tab") ?? "morning"

    var body: some View {
        if store.profile.onboarded {
            TabView(selection: $tab) {
                MorningView().tabItem { Label("Morning", systemImage: "sunrise") }.tag("morning")
                CourseView().tabItem { Label("Course", systemImage: "chart.xyaxis.line") }.tag("course")
                TabletView().tabItem { Label("My tablet", systemImage: "pills") }.tag("tablet")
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
