import AppKit
import AppShellUpdates
import AppTestKit
import ModManagerCore
import SwiftUI
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Set by the app once its model exists: opens what a notification is
    /// about ("log", "crash-log", or the Updates section by default).
    var openFromNotification: ((String?) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        AppTheme.current.apply()
    }

    /// With the menu bar icon on, closing the window keeps the app (and its
    /// background update checks) running.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !Preferences.bool(Preferences.showMenuBarIcon, default: true)
    }

    // Clicking an update notification opens the Updates section.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let target = response.notification.request.content.userInfo["open"] as? String
        await MainActor.run { openFromNotification?(target) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@main
enum Main {
    static func main() {
        // A test run outside /tmp stops here, before anything is read.
        _ = TestRun.store()
        StardewModManagerApp.main()
    }
}

struct StardewModManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared
    private let appUpdater = AppUpdater.shared
    @AppStorage(Preferences.showMenuBarIcon, store: Preferences.store) private var showMenuBarIcon = true

    @Environment(\.openSettings) private var openSettings

    var body: some Scene {
        Window("Starseed", id: "main") {
            RootView()
                .environment(model)
                .defaultAppStorage(Preferences.store)
                .whatsNew(app: "Starseed", repository: "matguitarist/starseed")
                .frame(minWidth: 1080, minHeight: 560)
                .task {
                    model.start()
                    SelfTest.runIfRequested(model: model)
                    Snapshot.runIfRequested(model: model) { openSettings() }
                    appDelegate.openFromNotification = { [model] target in
                        switch target {
                        case "log": model.openLogFromNotification(crash: false)
                        case "crash-log": model.openLogFromNotification(crash: true)
                        case let target? where target.hasPrefix("collection:"):
                            model.showCollection(forProfile: String(target.dropFirst("collection:".count)))
                            NSApp.activate()
                        default:
                            model.sidebarSelection = .updates
                            NSApp.activate()
                        }
                    }
                }
                // nxm:// links from Nexus "Mod Manager Download", and archives opened with the app.
                .onOpenURL { model.handleOpenURL($0) }
        }
        .defaultSize(width: 1240, height: 760)
        .commands {
            StandardCommands(app: "Starseed", repository: "matguitarist/starseed",
                             updates: AppUpdates(isAvailable: appUpdater.canCheckForUpdates) { appUpdater.checkForUpdates() },
                             about: { AboutPanel.show(StarseedAbout.credits) },
                             help: .window(HelpView.windowID)) {
                HelpCommands(model: model)
            }
            PageCommands(pages: SidebarItem.menuPages, title: \.menuTitle, isEnabled: model.manager != nil) {
                model.sidebarSelection = $0
            }
            AppMenus(model: model)
        }

        Window("Starseed Help", id: HelpView.windowID) {
            HelpView()
                .frame(minWidth: 640, minHeight: 420)
        }
        .defaultSize(width: 900, height: 640)
        .commandsRemoved()  // opened from the Help menu, not listed under Window

        Window("Nexus Mods", id: BrowserWindow.id) {
            BrowserView()
                .environment(model)
                .defaultAppStorage(Preferences.store)
                .frame(minWidth: 700, minHeight: 500)
        }
        .defaultSize(width: 1180, height: 820)

        MenuBarExtra(isInserted: $showMenuBarIcon) {
            MenuBarContent()
                .environment(model)
                .defaultAppStorage(Preferences.store)
        } label: {
            // The number of mod updates next to the leaf, when there are some.
            let updates = model.modsWithUpdates.count
            if updates > 0 {
                Label("\(updates)", systemImage: "leaf.fill")
                    .labelStyle(.titleAndIcon)
            } else {
                Image(systemName: "leaf.fill")
            }
        }

        Settings {
            SettingsView()
                .opensWebLinksInApp()  // must be inside .environment(model): it reads the model
                .environment(model)
                .defaultAppStorage(Preferences.store)
        }
    }
}

/// About Starseed's credits, under the shared About panel's icon, name and version.
@MainActor
enum StarseedAbout {
    static var credits: [AboutPanel.Credit] {
        [
            .text(String(localized: "Mod manager for Stardew Valley.")),
            .text(String(localized: "Mod updates and info come from SMAPI's web API and Nexus Mods. Not affiliated with ConcernedApe, SMAPI or Nexus Mods.")),
            // The project page (not translated: it's an address).
            .links([("github.com/matguitarist/starseed", URL(string: "https://github.com/matguitarist/starseed")!)]),
        ]
    }
}
