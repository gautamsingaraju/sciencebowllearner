import SwiftUI
import AppKit

@main
struct ScienceBowlLearnerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var hasStarted: Bool = false

    var body: some Scene {
        WindowGroup {
            if hasStarted {
                ContentView(onReturnHome: {
                    hasStarted = false
                })
            } else {
                WelcomeStartView(onStartSession: {
                    hasStarted = true
                })
            }
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1050, height: 720)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        AppLogger.shared.log(.info, category: "Lifecycle", "Science Bowl Learner application launched.")

        DispatchQueue.main.async {
            for window in NSApp.windows {
                window.styleMask.insert([.resizable, .miniaturizable, .closable, .titled])
                window.minSize = NSSize(width: 800, height: 550)
                window.showsResizeIndicator = true
                window.collectionBehavior.insert([.fullScreenPrimary])
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppLogger.shared.log(.info, category: "Lifecycle", "Application quitting. Terminating background LLM runners and releasing VRAM.")
        Task { @MainActor in
            LocalLLMManager.shared.unloadModel()
        }
    }
}
