import AppKit
import AppTestKit
import ModManagerCore
import SwiftUI

/// Snapshots: shoots the pages on sample data in /tmp, in light and dark, then
/// quits. Run it with tools/snap.sh; APP_SNAPSHOT_PAGES=installed,log picks pages.
enum Snapshot {
    @MainActor
    static func runIfRequested(model: AppModel, openSettings: @escaping @MainActor @Sendable () -> Void) {
        guard let run = SnapshotRun.requested() else { return }
        Task {
            await run.start(mainFrame: NSRect(x: 80, y: 80, width: 1240, height: 760))
            showSampleDownloads(model)
            await run.shootPages(pages.map(\.name), settle: { ["browse", "collections"].contains($0) ? .seconds(4) : nil }) { name in
                pages.first { $0.name == name }?.show(model)
            }
            model.sidebarSelection = .installed
            await run.shoot("profiles", window: { WindowShot.mainWindow()?.attachedSheet },
                            show: { model.showProfiles = true }, hide: { model.showProfiles = false })
            await shootConfigEditor("config-editor", of: "Pathoschild.LookupAnything", model: model, run: run)
            await shootConfigEditor("config-editor-broken", of: "spacechase0.GenericModConfigMenu", model: model, run: run)
            await run.shootSettings(tabs: ["general", "game", "updates", "nexus", "storage"], open: openSettings,
                                    select: { Preferences.store.set($0, forKey: "settingsTab") })
            run.finish()
        }
    }

    @MainActor
    private static func shootConfigEditor(_ name: String, of uniqueID: String, model: AppModel, run: SnapshotRun) async {
        guard run.wants(name), let mod = model.mods.first(where: { $0.uniqueID == uniqueID }) else { return }
        let window = NSWindow(contentViewController: NSHostingController(rootView: ConfigEditorView(mod: mod).environment(model)))
        window.isReleasedWhenClosed = false
        await run.shoot(name, window: { window }, show: { window.makeKeyAndOrderFront(nil) })
        window.close()
    }

    /// One download per state, in the sidebar.
    @MainActor
    private static func showSampleDownloads(_ model: AppModel) {
        func item(_ title: String, _ modID: Int, _ state: DownloadItem.State, progress: Double = 0) -> DownloadItem {
            let item = DownloadItem(title: title, source: .init(modID: modID, fileID: 1, key: nil, expires: nil, profile: nil))
            item.task = Task {}
            item.progress = progress
            item.state = state
            return item
        }
        model.downloads = [
            item("Stardew Valley Expanded", 3753, .downloading, progress: 0.4),
            item("Farm Type Manager", 3231, .waiting),
            item("Better Crafting", 11115, .failed("The Internet connection appears to be offline.")),
        ]
    }

    private struct Page {
        let name: String
        let show: @MainActor (AppModel) -> Void

        static func open(_ item: SidebarItem, name: String) -> Page {
            Page(name: name) { $0.sidebarSelection = item }
        }
    }

    private static var pages: [Page] {
        [
            Page(name: "installed") { model in
                model.sidebarSelection = .installed
                model.selection = []
                model.switchProfile(to: "Co-op farm")
                model.message = nil  // the note about its missing mod
            },
            Page(name: "mod-details") { model in
                model.sidebarSelection = .installed
                model.switchProfile(to: "Default")
                model.selection = Set(model.mods.filter { $0.uniqueID == "Sample.CozyFarmhouse" }.map(\.id))
            },
            .open(.requirements, name: "requirements"),
            .open(.updates, name: "updates"),
            .open(.browse, name: "browse"),
            .open(.collections, name: "collections"),
            Page(name: "saves") { model in
                model.sidebarSelection = .saves
                model.selectedSaveID = SaveGame.list().first?.id
            },
            .open(.log, name: "log"),
        ]
    }
}
