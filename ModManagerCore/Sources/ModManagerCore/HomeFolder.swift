// Where the app's and the game's files are. A test run of the app (started with
// APP_STORE=/tmp/<name>.json, see DEVELOPMENT.md) gets a home folder of its own
// next to that file, so it never reads or changes your settings, mods and saves.

import Foundation

public enum HomeFolder {
    /// The test store, when the app was started with one.
    private static let testStore = ProcessInfo.processInfo.environment["APP_STORE"].flatMap { $0.isEmpty ? nil : $0 }

    public static let isTestRun = testStore != nil

    /// Your home folder, or "/tmp/<name>-home" in a test run.
    public static let url: URL = testStore.map {
        URL(filePath: ($0 as NSString).deletingPathExtension + "-home", directoryHint: .isDirectory)
    } ?? .homeDirectory

    public static let applicationSupport: URL = isTestRun
        ? url.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        : .applicationSupportDirectory

    /// Moves a file to the Trash. A test run deletes its own files instead.
    @Sendable public static func recycle(_ file: URL) throws {
        if isTestRun {
            try FileManager.default.removeItem(at: file)
        } else {
            try FileManager.default.trashItem(at: file, resultingItemURL: nil)
        }
    }
}
