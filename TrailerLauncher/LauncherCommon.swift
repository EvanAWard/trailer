import Cocoa

extension Notification.Name {
    static let KillHelper = Notification.Name("KillTrailerLauncher")
}

@MainActor
enum LauncherCommon {
    /**
     The helper's bundle ID. The Debug and Release values must match the TrailerLauncher target's
     `PRODUCT_BUNDLE_IDENTIFIER`, so that each build starts and stops only its own helper.
     */
    static let helperAppId: String = {
        #if DEBUG
            "com.eaw.Trailer.debug.Launcher"
        #else
            "com.eaw.Trailer.Launcher"
        #endif
    }()

    static var isHelperRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == helperAppId }
    }

    /**
     The main app's bundle ID. The Debug and Release values must match the Trailer target's
     `PRODUCT_BUNDLE_IDENTIFIER`, so that each helper launches the app of its own build.
     */
    static let mainAppId: String = {
        #if DEBUG
            "com.eaw.Trailer.debug"
        #else
            "com.eaw.Trailer"
        #endif
    }()

    static var isMainAppRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == mainAppId }
    }

    static func killHelper() {
        if isHelperRunning {
            DistributedNotificationCenter.default().post(name: .KillHelper, object: mainAppId)
        }
    }

    static func launchMainApp() {
        if isMainAppRunning { return }
        var finalPathComponents = [String.SubSequence]()
        for component in Bundle.main.bundlePath.split(separator: "/") {
            finalPathComponents.append(component)
            if component.hasSuffix(".app") {
                break
            }
        }
        let path = "/" + finalPathComponents.joined(separator: "/")
        let config = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: config) { _, _ in }
    }
}
