import Cocoa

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

        server.authToken = token
        // The key must match the one `ApiServer.authToken` reads and writes.
        let serverKey = server.objectID.uriRepresentation().absoluteString
        guard keyVine.store(token, for: serverKey) == errSecSuccess else {
            return .keychainWriteFailed
        }

        Task { [label = server.label.orEmpty] in
            await Logging.shared.log("Token for \(label) was updated by a script")
        }
        Task {
            await app.startRefresh()
        }
        return nil
    }
}
