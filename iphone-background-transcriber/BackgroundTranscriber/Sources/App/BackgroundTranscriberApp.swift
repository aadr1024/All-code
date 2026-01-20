import SwiftUI
import BackgroundTasks

@main
struct BackgroundTranscriberApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var transcriptionState = TranscriptionState.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(transcriptionState)
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                    // App going to background - ensure transcription continues
                    TranscriptionCoordinator.shared.ensureBackgroundContinuation()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                    // App returning to foreground - verify status
                    TranscriptionCoordinator.shared.verifyAndRecover()
                }
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Register background tasks
        BackgroundTaskManager.shared.registerBackgroundTasks()

        // Setup audio session immediately
        AudioSessionManager.shared.configureForBackgroundRecording()

        // Start health monitor
        HealthMonitor.shared.startMonitoring()

        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Schedule background tasks
        BackgroundTaskManager.shared.scheduleAppRefresh()
        BackgroundTaskManager.shared.scheduleProcessingTask()

        // Ensure transcription continues
        TranscriptionCoordinator.shared.handleBackgroundTransition()
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Save current state
        PersistenceManager.shared.saveEmergencyState()
    }
}
