import AppTestKit
import FileKit
import Foundation

/// Stores the user's personal Nexus Mods API key in the login Keychain.
enum Keychain {
    private static let store = FileKit.Keychain(service: "local.stardew-mod-manager.nexus", label: "Starseed – Nexus Mods API key")
    private static let account = "api-key"

    /// Nil only when no key was saved. A locked Keychain or a cancelled
    /// prompt throws, so the app doesn't treat a saved key as missing.
    static func readNexusAPIKey() throws -> String? {
        guard !TestRun.isTestRun() else { return nil }  // never the real key
        return try store.readString(for: account)
    }

    static func saveNexusAPIKey(_ key: String) throws {
        guard !TestRun.isTestRun() else { return }
        try store.set(key, for: account)
    }

    static func deleteNexusAPIKey() {
        guard !TestRun.isTestRun() else { return }
        try? store.remove(account)
    }
}
