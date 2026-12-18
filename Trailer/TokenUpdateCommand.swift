import Cocoa
@preconcurrency import UserNotifications

/**
 Handles the `update token` AppleScript command, which replaces a server's token and starts a refresh.

 It is deliberately write-only: no script command returns or reads a token.
 */
@objc(TokenUpdateCommand)
final class TokenUpdateCommand: NSScriptCommand {
    private enum Failure: Int {
        case databaseUnavailable = 1001
        case emptyToken = 1002
        case noSuchServer = 1003
        case ambiguousServer = 1004
        case keychainWriteFailed = 1005
        case importingSettings = 1006

        func message(server: String) -> String {
            switch self {
            case .databaseUnavailable:
                "Trailer's database is not available."
            case .emptyToken:
                "The token is empty."
            case .noSuchServer:
                "No saved server is named \"\(server)\"."
            case .ambiguousServer:
                "More than one server is named \"\(server)\"."
            case .keychainWriteFailed:
                "Trailer could not save the token to the keychain."
            case .importingSettings:
                "Trailer is importing settings. Try again when it finishes."
            }
        }
    }

    override func performDefaultImplementation() -> Any? {
        MainActor.assumeIsolated {
            let name = (evaluatedArguments?["server"] as? String).orEmpty.trim
            if let failure = updateToken(serverName: name) {
                scriptErrorNumber = failure.rawValue
                scriptErrorString = failure.message(server: name)
            }
        }
        return nil
    }

    @MainActor
    private func updateToken(serverName: String) -> Failure? {
        guard DataManager.main.persistentStoreCoordinator != nil else {
            return .databaseUnavailable
        }
        guard !API.isImportingSettings else {
            return .importingSettings
        }
        let token = (directParameter as? String).orEmpty.trim
        guard !token.isEmpty else {
            return .emptyToken
        }

        let matches = ApiServer.allApiServers(in: DataManager.main).filter { $0.label?.trim == serverName }
        guard matches.count < 2 else {
            return .ambiguousServer
        }
        guard let server = matches.first, !server.objectID.isTemporaryID else {
            return .noSuchServer
        }

        // The key must match the one `ApiServer.authToken` reads and writes.
        let serverKey = server.objectID.uriRepresentation().absoluteString
        guard keyVine.store(token, for: serverKey) == errSecSuccess else {
            return .keychainWriteFailed
        }
        // Only after the checked write, so a failure changes nothing, and the setter's own write finds the item and cannot race to add it.
        server.authToken = token

        Task { [label = server.label.orEmpty] in
            await Logging.shared.log("Token for \(label) was updated by a script")
        }
        app.tokenWasUpdated(for: server)
        return nil
    }
}

/** The banner that tells the user a script replaced a token, so that a swap they did not make is noticed. It never shows the token. */
enum TokenReplacedNotice {
    /** Posts the banner for the server named `label`. A repeat for the same server replaces the earlier banner. */
    static func post(for label: String) {
        let content = UNMutableNotificationContent()
        content.title = "Trailer token replaced"
        content.body = "A script replaced the token for \(label)."
        let request = UNNotificationRequest(identifier: "token-replaced-\(label)", content: content, trigger: nil)
        let center = UNUserNotificationCenter.current()

        Task {
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound, .badge]) else {
                    await Logging.shared.log("Notifications are not allowed, so the token replacement was not announced")
                    return
                }
                try await center.add(request)
            } catch {
                await Logging.shared.log("Could not announce the token replacement: \(error.localizedDescription)")
            }
        }
    }
}
