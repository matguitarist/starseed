import AppKit
import AppTestKit
import ModManagerCore

/// Self-test: drives the app model on sample data in /tmp, prints PASS or
/// FAIL per check, and quits with 0 or 1. Run it with tools/selftest.sh.
/// Add a check for each fix the core tests can't reach.
extension SelfTest {
    static func runIfRequested(model: AppModel) {
        guard requested else { return }
        // Right after launch, before the Nexus key has been read.
        let link = URL(string: "nxm://stardewvalley/mods/1063/files/11?key=k&expires=1")!
        model.handleOpenURL(link)
        let waited = model.pendingLinks == [link] && model.message == nil
        run {
            check("the test home is in /tmp", HomeFolder.url.path.hasPrefix("/tmp/") || HomeFolder.url.path.hasPrefix("/private/tmp/"))
            check("a link that opens the app waits for the Nexus key", waited)
            await check("the link is handled once the key was read", within: .seconds(3)) {
                model.isReadyForLinks && model.pendingLinks.isEmpty && model.message != nil
            }
            model.message = nil
            requirements(model)
            await downloads(model)
            await profiles(model)
            await saves(model)
            settings(model)
        }
    }

    private static func requirements(_ model: AppModel) {
        check("the sample mods are listed", model.mods.count == 9, "\(model.mods.count)")
        check("a requirement that's too old is found", model.outdatedDependencies.count == 1, "\(model.outdatedDependencies.count)")
        check("a missing requirement is found", model.missingDependencies.count == 1, "\(model.missingDependencies.count)")
    }

    private static func downloads(_ model: AppModel) async {
        let first = BrowserQueueItem(title: "First", url: URL(string: "https://example.com/1")!, modID: 541, fileID: 1, profile: "Default")
        let second = BrowserQueueItem(title: "Second", url: URL(string: "https://example.com/2")!, modID: 1063, fileID: 2, profile: "Co-op farm")
        let link = URL(string: "nxm://stardewvalley/mods/1063/files/2?key=k&expires=1")!
        model.browserQueue = [first, second]
        model.handleOpenURL(link)
        check("a page whose download can't start stays in the queue", model.browserQueue == [first, second])
        model.message = nil

        model.nexusAPIKey = "self-test"
        model.handleOpenURL(link)
        // Stopped before it has asked Nexus for anything.
        let item = model.downloads.first
        check("a download can be stopped", item?.canCancel == true)
        if let item { model.cancel(item) }
        check("a link takes its own page off the queue, not the first one", model.browserQueue == [first])
        check("a download joins the profile it was queued for", item?.source?.profile == "Co-op farm", item?.source?.profile ?? "none")
        await check("a stopped download leaves the list", within: .seconds(3)) { model.downloads.isEmpty }
        item?.state = .failed("offline")
        check("a failed download can be tried again", item?.canRetry == true)
        model.nexusAPIKey = nil
        model.browserQueue = []
    }

    private static func profiles(_ model: AppModel) async {
        // Undo goes to the active window.
        NSApp.activate()
        WindowShot.mainWindow()?.makeKeyAndOrderFront(nil)
        _ = await wait(upTo: .seconds(3)) { NSApp.mainWindow != nil }
        func enabled() -> Set<String> { model.enabledIDs }
        check("the profile in use is Default", model.activeProfile == "Default", model.activeProfile ?? "none")
        let before = enabled()

        model.startBisection()
        check("a broken-mod search starts", model.bisection != nil && enabled() != before)
        check("no profile switch during a broken-mod search", !model.switchProfile(to: "Co-op farm") && model.activeProfile == "Default" && model.message != nil)
        model.message = nil
        model.endBisection(disablingCulprit: false)
        check("the search puts the mods back", enabled() == before)

        if let mod = model.mods.first(where: { $0.uniqueID == "Pathoschild.LookupAnything" }), let window = NSApp.keyWindow ?? NSApp.mainWindow {
            model.setEnabled([mod.id], !mod.isEnabled)
            try? await Task.sleep(for: .milliseconds(200))  // undo steps close at the end of an event
            let canUndo = window.undoManager?.canUndo == true
            model.switchProfile(to: "Co-op farm")
            try? await Task.sleep(for: .milliseconds(200))
            let canStillUndo = window.undoManager?.canUndo == true
            check("⌘Z can't bring one profile's mods into another", canUndo && !canStillUndo, "before: \(canUndo), after: \(canStillUndo)")
        } else {
            skip("⌘Z after a profile switch (no active window)")
            model.switchProfile(to: "Co-op farm")
        }
        model.message = nil
        let wanted = Set((model.profiles["Co-op farm"] ?? []).map { $0.lowercased() })
        check("a switch turns on the profile's mods", model.activeProfile == "Co-op farm" && enabled().isSubset(of: wanted))
        check("the overview lists what isn't installed", model.missingMods(inProfile: "Co-op farm") == ["spacechase0.SpaceCore"],
              model.missingMods(inProfile: "Co-op farm").joined(separator: ","))

        let automate = model.mods.filter { $0.uniqueID == "Pathoschild.Automate" }
        model.moveToTrash(automate, suggestUnused: false)
        check("a deleted mod leaves the profile in use", model.profiles["Co-op farm"]?.contains("Pathoschild.Automate") == false)
        check("and stays in the others", model.missingMods(inProfile: "Default") == ["Pathoschild.Automate"])
        model.message = nil
    }

    private static func saves(_ model: AppModel) async {
        let revision = model.backupsRevision
        await model.backUpAllSaves()
        check("a backup tells the list of backups", model.backupsRevision == revision + 1)
        model.message = nil
    }

    private static func settings(_ model: AppModel) {
        guard let mod = model.mods.first(where: { $0.uniqueID == "Pathoschild.LookupAnything" }) else {
            check("Lookup Anything is installed", false)
            return
        }
        try? model.configStore.savePendingSettings(["pathoschild.lookupanything": "{ \"HideOnKeyUp\": true }"])
        model.applyPendingSettings(to: [mod.folderURL])
        let text = (try? String(contentsOf: mod.folderURL.appending(path: "config.json"), encoding: .utf8)) ?? ""
        check("a mod gets the settings an imported profile had for it", text.contains("HideOnKeyUp"))
        check("only once", model.configStore.loadPendingSettings().isEmpty)
    }
}
