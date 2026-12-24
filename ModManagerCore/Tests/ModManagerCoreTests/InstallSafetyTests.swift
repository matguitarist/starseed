import Foundation
import Testing
@testable import ModManagerCore

/// Installs, updates and toggles that must never cost the user a mod.
@Suite struct InstallSafetyTests {
    private struct Refused: Error {}

    private func modsFolder(_ tmp: TempDir) throws -> URL {
        let mods = tmp.url.appending(path: "Mods", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mods, withIntermediateDirectories: true)
        return mods
    }

    @Test func aFailedCopyLeavesTheInstalledVersion() async throws {
        let tmp = try TempDir()
        let mods = try modsFolder(tmp)
        try tmp.makeMod("Cheats", manifest: manifest("cheats", version: "1.0.0"), in: mods)
        let new = try tmp.makeMod("Cheats", manifest: manifest("cheats", version: "2.0.0"), in: tmp.url.appending(path: "staging"))
        let manager = ModManager.forTesting(mods)
        let prepared = try await manager.prepareInstall(archive: try tmp.zip(new, named: "Cheats.zip"))
        // The unpacked files are gone by the time they're copied (as with a full disk).
        try FileManager.default.removeItem(at: prepared.mods[0].source)

        let result = await manager.commit(prepared, overwrite: true)
        #expect(result.installed.isEmpty)
        #expect(result.errors.count == 1)
        #expect(try manager.scan().map(\.version) == ["1.0.0"])
    }

    @Test func anUpdateFinishesWhenOldVersionsCantBePruned() async throws {
        let tmp = try TempDir()
        let mods = try modsFolder(tmp)
        try tmp.makeMod("Cheats", manifest: manifest("cheats", version: "1.0.0"), in: mods)
        let archive = ModArchive(directory: tmp.url.appending(path: "Archive"), keep: 1, recycle: { _ in throw Refused() })
        let manager = ModManager(modsURL: mods, archive: archive, recycle: { _ in throw Refused() })

        for version in ["2.0.0", "3.0.0"] {
            let new = try tmp.makeMod("Cheats", manifest: manifest("cheats", version: version), in: tmp.url.appending(path: "staging-\(version)"))
            let prepared = try await manager.prepareInstall(archive: try tmp.zip(new, named: "Cheats \(version).zip"))
            let result = await manager.commit(prepared, overwrite: true)
            #expect(result.errors.isEmpty)
            #expect(try manager.scan().map(\.version) == [version])
        }
        #expect(archive.versions(of: "cheats").count == 2)  // kept, since the Trash refused them
    }

    @Test func enablingOneModInADisabledFolderLeavesTheOthersOff() throws {
        let tmp = try TempDir()
        let off = tmp.url.appending(path: ".Expansions")
        try tmp.makeMod("SVE", manifest: manifest("sve"), in: off)
        try tmp.makeMod("Ridgeside", manifest: manifest("rsv"), in: off)
        try tmp.makeMod(".East Scarp", manifest: manifest("es"), in: off)
        try tmp.makeMod("Deep", manifest: manifest("deep"), in: off.appending(path: "More"))
        try tmp.makeMod("Deeper", manifest: manifest("deeper"), in: off.appending(path: ".Later"))
        let manager = ModManager.forTesting(tmp.url)
        let sve = try #require(try manager.scan().first { $0.uniqueID == "sve" })

        try manager.setEnabled(sve, true)
        let mods = try manager.scan()
        #expect(mods.filter(\.isEnabled).map(\.uniqueID) == ["sve"])
        #expect(Set(mods.map(\.id)) == [
            "Expansions/SVE", "Expansions/.Ridgeside", "Expansions/.East Scarp", "Expansions/More/.Deep", "Expansions/.Later/Deeper",
        ])
    }

    @Test func groupsKeepTheirIDWhenPartsAreTurnedOff() {
        func mod(_ folder: String, container: [String] = []) -> ModInfo {
            var mod = ModInfo(folderURL: URL(filePath: "/Mods/\(folder)"))
            mod.uniqueID = "me." + mod.bareFolderName
            mod.containerPath = container
            return mod
        }
        func id(_ mods: [ModInfo]) -> [String] { ModGrouping.groups(mods, nexusID: { _ in nil }).map(\.id) }
        #expect(id([mod("[CP] Big Mod"), mod("Big Mod Code")]) == id([mod(".[CP] Big Mod"), mod("Big Mod Code")]))
        #expect(id([mod("A", container: ["Pack"])]) == id([mod("A", container: [".Pack"])]))
        // Two folders that differ only by the dot stay two groups.
        #expect(Set(id([mod("A", container: ["Pack"]), mod("B", container: [".Pack"])])).count == 2)
    }
}

@Suite struct MinimumVersionTests {
    @Test func flagsRequirementsThatAreTooOld() throws {
        let tmp = try TempDir()
        try tmp.makeMod("Core", manifest: manifest("core", version: "1.2.0"))
        try tmp.makeMod("CP", manifest: manifest("cp", version: "2.0.0"))
        func needs(_ version: String, required: Bool = true) -> String {
            #", "Dependencies": [{"UniqueID": "Core", "MinimumVersion": "\#(version)", "IsRequired": \#(required)}]"#
        }
        try tmp.makeMod("Fine", manifest: manifest("fine", extra: needs("1.2")))
        try tmp.makeMod("TooNew", manifest: manifest("toonew", extra: needs("1.3.0")))
        try tmp.makeMod("Optional", manifest: manifest("optional", extra: needs("2.0.0", required: false)))
        try tmp.makeMod(".Off", manifest: manifest("off", extra: needs("9.0.0")))
        try tmp.makeMod("Pack", manifest: manifest("pack", extra: #", "ContentPackFor": {"UniqueID": "cp", "MinimumVersion": "2.5.0"}"#))

        let mods = Dictionary(uniqueKeysWithValues: try ModManager.forTesting(tmp.url).scan().map { ($0.uniqueID, $0) })
        #expect(mods["fine"]?.status == .enabled)
        #expect(mods["toonew"]?.status == .outdatedDependency)
        #expect(mods["toonew"]?.outdatedDependencies.first?.minimumVersion == "1.3.0")
        #expect(mods["optional"]?.status == .outdatedDependency)  // SMAPI checks optional ones too
        #expect(mods["off"]?.status == .disabled)
        #expect(mods["off"]?.outdatedDependencies.isEmpty == false)  // its details say it before it's turned on
        #expect(mods["pack"]?.outdatedDependencies.map(\.uniqueID) == ["cp"])

        // One entry per requirement, with the highest version asked for.
        let outdated = OutdatedDependency.find(in: Array(mods.values))
        #expect(outdated.map(\.id) == ["core", "cp"])
        #expect(outdated.first?.minimumVersion == "2.0.0")
        #expect(outdated.first?.requiredBy == ["optional", "toonew"])
    }
}

@Suite struct PendingSettingsTests {
    @Test func keepsSettingsForModsNotInstalledYet() throws {
        let tmp = try TempDir()
        let store = ConfigStore(directory: tmp.url)
        var here = ModInfo(folderURL: tmp.url.appending(path: "Here"))
        here.uniqueID = "me.here"
        func entry(_ id: String, _ settings: String?) -> ModListEntry {
            ModListEntry(name: id, uniqueID: id, version: "1.0", author: nil, nexusID: nil, enabled: true, settings: settings)
        }
        let list = ModList(name: "Farm", gameVersion: nil, smapiVersion: nil, mods: [
            entry("Me.Here", "{}"), entry("Me.Later", #"{"a": 1}"#), entry("Me.Plain", nil),
        ])
        let pending = list.pendingSettings(installed: [here])
        #expect(pending == ["me.later": #"{"a": 1}"#])
        try store.savePendingSettings(pending)
        #expect(store.loadPendingSettings() == pending)
        try store.savePendingSettings([:])
        #expect(store.loadPendingSettings().isEmpty)
    }
}

@Suite struct DownloadGateTests {
    private actor Peak {
        var now = 0, highest = 0
        func start() { now += 1; highest = max(highest, now) }
        func end() { now -= 1 }
    }

    @Test func runsAFewAtATime() async throws {
        let gate = DownloadGate(limit: 3), peak = Peak()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<12 {
                group.addTask {
                    try await gate.run {
                        await peak.start()
                        try await Task.sleep(for: .milliseconds(5))
                        await peak.end()
                    }
                }
            }
            try await group.waitForAll()
        }
        #expect(await peak.highest <= 3)
    }

    @Test func aCancelledWaitGivesUpItsPlace() async throws {
        let gate = DownloadGate(limit: 1)
        let (hold, release) = AsyncStream<Void>.makeStream()
        let first = Task { try await gate.run { for await _ in hold {} } }
        try await Task.sleep(for: .milliseconds(20))
        let second = Task { try await gate.run { true } }
        try await Task.sleep(for: .milliseconds(20))
        second.cancel()
        await #expect(throws: CancellationError.self) { try await second.value }
        release.finish()
        try await first.value
        #expect(try await gate.run { true })  // the place is free again
    }
}
