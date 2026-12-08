// A profile made from a Nexus collection follows its revisions: each update check asks Nexus for the
// latest one, a new revision is announced once, and the profile's card offers to install it.

import ModManagerCore
import SwiftUI
import UserNotifications

extension AppModel {
    /// The newer revision of the profile's collection, when Nexus has one.
    func newerRevision(forProfile name: String) -> CollectionRevision? {
        guard let link = profileCollections[name], let latest = collectionRevisions[link.slug],
              let have = link.revision, latest.revisionNumber > have else { return nil }
        return latest
    }

    /// Asks Nexus for the latest revision of every collection a profile came from, and notifies about
    /// revisions not announced yet.
    func checkCollectionRevisions() async {
        let slugs = Set(profileCollections.values.map(\.slug))
        guard !slugs.isEmpty else { return }
        var fresh: [(profile: String, revision: CollectionRevision)] = []
        for slug in slugs.sorted() {
            guard let latest = try? await nexusClient.collectionRevision(slug: slug) else { continue }
            collectionRevisions[slug] = latest
            for (name, link) in profileCollections where link.slug == slug {
                if link.revision == nil {
                    profileCollections[name]?.revision = latest.revisionNumber
                } else if newerRevision(forProfile: name) != nil {
                    fresh.append((name, latest))
                }
            }
        }
        notifyAboutNewRevisions(fresh)
    }

    private func notifyAboutNewRevisions(_ fresh: [(profile: String, revision: CollectionRevision)]) {
        guard Preferences.bool(Preferences.notifyUpdates, default: true) else { return }
        var announced = UserDefaults.standard.stringArray(forKey: Preferences.notifiedRevisions) ?? []
        for (profile, revision) in fresh {
            let key = "\(revision.collection.slug)@\(revision.revisionNumber)"
            guard !announced.contains(key) else { continue }
            announced.append(key)
            let content = UNMutableNotificationContent()
            content.title = String(localized: "“\(revision.collection.name)” has a new revision")
            content.body = String(localized: "Revision \(revision.revisionNumber). Click to see what changed and install it.")
            content.sound = .default
            content.userInfo = ["open": "collection:\(profile)"]
            let request = UNNotificationRequest(identifier: "revision-\(key)", content: content, trigger: nil)
            Task {
                let center = UNUserNotificationCenter.current()
                guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
                try? await center.add(request)
            }
        }
        UserDefaults.standard.set(Array(announced.suffix(200)), forKey: Preferences.notifiedRevisions)
    }

    /// One click: puts the profile in use with the new revision's mods, downloads what's missing or older,
    /// and records the revision.
    func updateCollection(forProfile name: String) {
        guard let revision = newerRevision(forProfile: name) else { return }
        let required = revision.mods.filter { !$0.isOptional }
        let needed = required.filter { mod in
            switch state(of: mod) {
            case .missing, .olderInstalled: true
            case .installed, .newerInstalled: false
            }
        }
        if !needed.isEmpty, nexusAccount.user == nil {
            return show("Nexus API Key Needed", "Add your personal Nexus Mods API key in Settings → Nexus Mods to download mods.")
        }
        if name == revision.collection.name {
            useCollectionProfile(revision, mods: required)
        } else {
            profileCollections[name]?.revision = revision.revisionNumber
        }
        installCollection(needed)
    }

    /// The collection sheet installed from this revision: profiles made from it are now on it.
    func markInstalled(_ revision: CollectionRevision) {
        for (name, link) in profileCollections where link.slug == revision.collection.slug {
            if (link.revision ?? 0) < revision.revisionNumber { profileCollections[name]?.revision = revision.revisionNumber }
        }
    }
}
