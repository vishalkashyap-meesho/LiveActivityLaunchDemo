import BackgroundTasks
import UIKit

// No UIScene manifest: the app uses the UIApplicationDelegate lifecycle only.
@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    static let maintenanceTaskIdentifier = "com.example.LiveActivityLaunchDemo.dailyMaintenance"

    var window: UIWindow?

    func application(_ application: UIApplication,
                     willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        LaunchLog.record("willFinishLaunchingWithOptions", details: LaunchLog.describe(launchOptions))
        return true
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        LaunchLog.record("didFinishLaunchingWithOptions", details: LaunchLog.describe(launchOptions))
        registerBackgroundTask()
        MemoryMonitor.shared.startObservingPressure()

        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UINavigationController(rootViewController: LogViewController())
        window.makeKeyAndVisible()
        self.window = window
        return true
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        LaunchLog.record("applicationWillEnterForeground")
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        LaunchLog.record("applicationDidBecomeActive")
    }

    func applicationWillResignActive(_ application: UIApplication) {
        LaunchLog.record("applicationWillResignActive")
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        LaunchLog.record("applicationDidEnterBackground")
    }

    func applicationWillTerminate(_ application: UIApplication) {
        LaunchLog.record("applicationWillTerminate")
    }

    func applicationDidReceiveMemoryWarning(_ application: UIApplication) {
        LaunchLog.record("applicationDidReceiveMemoryWarning", details: MemoryMonitor.shared.statusText())
    }

    func application(_ app: UIApplication,
                     open url: URL,
                     options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        let optionText = options.map { "\($0.key.rawValue): \($0.value)" }.sorted().joined(separator: ", ")
        LaunchLog.record("open url", details: "url=\(url) options={\(optionText)}")
        return true
    }

    func application(_ application: UIApplication,
                     continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        LaunchLog.record("continue userActivity",
                         details: "activityType=\(userActivity.activityType) webpageURL=\(String(describing: userActivity.webpageURL))")
        return true
    }

    func application(_ application: UIApplication,
                     didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        LaunchLog.record("didReceiveRemoteNotification", details: "userInfo=\(userInfo)")
        completionHandler(.noData)
    }

    func application(_ application: UIApplication,
                     handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        LaunchLog.record("handleEventsForBackgroundURLSession", details: "identifier=\(identifier)")
        completionHandler()
    }

    /// Registered (not submitted) during launch, like the production app, so that a
    /// BGTask launch would be logged and told apart from the Live Activity launch.
    private func registerBackgroundTask() {
        _ = BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.maintenanceTaskIdentifier,
                                            using: nil) { task in
            DispatchQueue.main.async {
                LaunchLog.record("BGTask launch handler", details: "identifier=\(task.identifier) type=\(type(of: task))")
                task.setTaskCompleted(success: true)
            }
        }
    }
}
