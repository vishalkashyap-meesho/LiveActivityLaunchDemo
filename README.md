# LiveActivityLaunchDemo

A minimal iOS app that shows this behavior: **when a Live Activity started by the app reaches its scheduled end while the app is not running, iOS launches the app in the background.**

- Apple Developer Forums: [thread 856831](https://developer.apple.com/forums/thread/856831)
- Feedback: FB25722823

## The issue

The app starts a local Live Activity (no push token) and right away calls `end(using:dismissalPolicy: .after(endTime))`, so the system removes the activity at `endTime`.

If the app is not running at `endTime` (killed by the system, or terminated from Xcode or the command line), `liveactivitiesd` dismisses the activity and then **launches the app in the background**:

- `application(_:didFinishLaunchingWithOptions:)` runs with `applicationState == .background`.
- `launchOptions` is `nil`, so the app cannot tell this launch apart from any other launch.
- The app runs its full startup with no UI.

When many devices hold an activity with the same end time (for example, a countdown to the end of an event), every one of them launches the app at the same second. Any startup network calls then arrive as one large burst.

Questions for Apple:
1. Is this launch intended?
2. Can an app opt out of it?
3. If not, how can an app detect this launch so it can skip full startup?

## Where the Live Activity is set up

| What | Where |
|---|---|
| Activity attributes (shared by the app and the widget) | [`Shared/DemoActivityAttributes.swift`](Shared/DemoActivityAttributes.swift): `DemoActivityAttributes` with an empty `ContentState`, a `title` and an `endDate` |
| Starting and ending the activity | [`LiveActivityLaunchDemo/LiveActivityStarter.swift`](LiveActivityLaunchDemo/LiveActivityStarter.swift), `start(endingIn:)` |
| — request | `Activity<DemoActivityAttributes>.request(attributes:contentState:)`, with no push type and no `staleDate` |
| — scheduled end | right after the request: `Task { await activity.end(using: initial, dismissalPolicy: .after(endTime)) }` |
| — clearing older activities | `endExistingActivities()` ends any running activity with `.immediate` before a new one starts |
| Lock Screen and Dynamic Island UI | [`DemoWidget/DemoLiveActivityWidget.swift`](DemoWidget/DemoLiveActivityWidget.swift): `ActivityConfiguration` showing a countdown to `endDate` |
| Live Activity support | [`Config/App-Info.plist`](Config/App-Info.plist): `NSSupportsLiveActivities = YES` |
| Start button and end time (60 / 120 / 180 s) | [`LiveActivityLaunchDemo/LogViewController.swift`](LiveActivityLaunchDemo/LogViewController.swift), `startActivity()` |

The deprecated `request(attributes:contentState:)` and `end(using:dismissalPolicy:)` calls are used on purpose, to match the production app where this was first seen.

## App setup that may matter

- **App lifecycle:** UIKit `UIApplicationDelegate` only, with no `UIApplicationSceneManifest` ([`AppDelegate.swift`](LiveActivityLaunchDemo/AppDelegate.swift)).
- **`UIBackgroundModes`:** `processing`, `remote-notification` ([`Config/App-Info.plist`](Config/App-Info.plist)).
- **`BGTaskSchedulerPermittedIdentifiers`:** two identifiers. One `BGProcessingTask` handler is registered at launch but never submitted, so a background-task launch would be logged and told apart from this one.
- **Entitlements:** none. No push or app group is needed.
- **Deployment target:** iOS 16.2.

## How the app shows the launch

A background launch has no UI, so the app records every app-delegate callback and shows them the next time it is opened.

- [`LaunchLog.swift`](LiveActivityLaunchDemo/LaunchLog.swift) writes each entry to `os_log` (subsystem `com.example.LiveActivityLaunchDemo`) and appends it to a file in the app's Documents folder. Each entry has the timestamp, pid, `applicationState` and the full `launchOptions`.
- [`AppDelegate.swift`](LiveActivityLaunchDemo/AppDelegate.swift) logs `willFinishLaunching`, `didFinishLaunching`, `applicationWillEnterForeground`, `applicationDidBecomeActive`, `applicationWillResignActive`, `applicationDidEnterBackground`, `applicationWillTerminate`, `applicationDidReceiveMemoryWarning`, `open url`, `continue userActivity`, `didReceiveRemoteNotification`, `handleEventsForBackgroundURLSession` and the BGTask handler.
- The main screen lists the entries grouped by process (pid), newest first. A section headed **"pid N — launched in background"** is this issue. **Clear log** empties the list.
- [`MemoryMonitor.swift`](LiveActivityLaunchDemo/MemoryMonitor.swift) shows the app's memory footprint, the memory still available to it, and the system memory-pressure level. **Fill memory until iOS kills the app** keeps allocating memory until iOS terminates the app (jetsam), so the app ends up killed by the system rather than by the user.

## Tested on

| | Version |
|---|---|
| Device | iPhone 15, iOS 26.6 (23G71) |
| Simulator | iPhone 16e, iOS 26.0 (23A343) |
| Xcode | 26.0.1 (17A400) |
| macOS | 26.6.2 (25G83) |

Requirements: Xcode 16 or newer, iOS 16.2 or newer, and a signing team for both targets when running on a device. No packages or other setup.

## Reproduce on an iPhone

1. Open `LiveActivityLaunchDemo.xcodeproj`, set your team for both targets, and run the `LiveActivityLaunchDemo` scheme on the device.
2. Pick **End in 120s** and tap **Start Live Activity**. The activity appears on the Lock Screen.
3. Tap **Fill memory until iOS kills the app**. Within a few seconds iOS kills the app for exceeding its memory limit.
4. Lock the phone and wait until the activity's end time passes. Don't open the app.
5. Open the app. A section **"pid N — launched in background"** shows `willFinishLaunchingWithOptions` and `didFinishLaunchingWithOptions` with `[state: background]` and `launchOptions=nil`, timed at the activity's end.

To see the system side, stream the device log before the end time (Console.app, or `idevicesyslog`) and search for `liveactivitiesd` and `com.example.LiveActivityLaunchDemo`.

## Reproduce on the simulator

1. Run the app on an iOS 26 simulator, pick **End in 120s** and tap **Start Live Activity**.
2. Terminate the app:
   ```bash
   xcrun simctl terminate <udid> com.example.LiveActivityLaunchDemo
   ```
3. After the end time, read the log (set `--start` to a time before step 2):
   ```bash
   xcrun simctl spawn <udid> log show --start '<yyyy-mm-dd hh:mm:ss>' --style compact --predicate '(process == "liveactivitiesd" AND eventMessage CONTAINS "Launching") OR subsystem == "com.example.LiveActivityLaunchDemo"'
   ```

Don't use the memory-fill button on the simulator: simulator apps have no memory limit, so it only uses up the Mac's memory.

## Captured logs

**iPhone 15, iOS 26.6.** The app was killed by iOS for memory, and then relaunched by `liveactivitiesd` at the activity's end:

```
16:17:54.075 SpringBoard  [app<com.example.LiveActivityLaunchDemo>:5917] Process exited: <RBSProcessExitContext| specific, status:<RBSProcessExitStatus| domain:jetsam(1) code:per-process-limit(7)>>.
16:17:54.326 ReportSystemMemory  Process LiveActivityLaunchDemo [5917] killed by jetsam reason per-process-limit
16:18:14.744 liveactivitiesd  Dismissing zombie activity: 8339DEE7-EAB3-401D-894C-214E6EC30C85
16:18:14.781 liveactivitiesd  Acquiring keep-alive with reason: Activity ended
16:18:14.785 liveactivitiesd  Launching <private>
16:18:14.866 liveactivitiesd  Executing task for 5923 with explanation "Activity ended"
16:18:15.024 LiveActivityLaunchDemo[5923]  willFinishLaunchingWithOptions pid=5923 applicationState=background launchOptions=nil
16:18:15.024 LiveActivityLaunchDemo[5923]  didFinishLaunchingWithOptions pid=5923 applicationState=background launchOptions=nil
```

**iOS 26.0 simulator.** The app was terminated with `simctl terminate`:

```
23:51:40.084 liveactivitiesd  [com.apple.activitykit:process] Launching com.example.LiveActivityLaunchDemo
23:51:40.086 liveactivitiesd  (SessionFoundation) Acquiring keep-alive with reason: Launching app
23:51:40.359 LiveActivityLaunchDemo[62464]  willFinishLaunchingWithOptions pid=62464 applicationState=background launchOptions=nil
23:51:40.361 LiveActivityLaunchDemo[62464]  didFinishLaunchingWithOptions pid=62464 applicationState=background launchOptions=nil
```
