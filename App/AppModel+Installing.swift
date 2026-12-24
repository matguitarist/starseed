// Installing archives (one at a time), Nexus downloads, and the in-app
// browser's download queue.

import AppKit
import ModManagerCore
import SwiftUI
import UniformTypeIdentifiers

extension AppModel {
    // MARK: Installing

    func presentInstallPanel() {
        guard manager != nil else { return }
        let panel = NSOpenPanel()
        panel.message = String(localized: "Select downloaded mod archives (.zip, .7z, .rar)")
        panel.allowedContentTypes = ModManager.archiveExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = true
        panel.directoryURL = .downloadsDirectory
        if panel.runModal() == .OK {
            install(panel.urls)
        }
    }

    /// Queues archives for installation. Installs run one at a time, so
    /// conflict prompts never overlap.
    ///
    /// - Parameters:
    ///   - replaceExisting: skip the "already installed" prompt and replace
    ///     (used for downloads the user explicitly picked, i.e. updates).
    ///   - quiet: don't show a summary alert on success.
    @discardableResult
    func install(_ urls: [URL], replaceExisting: Bool = false, quiet: Bool = false) -> Task<InstallResult, Never> {
        let previous = installQueue
        pendingInstalls += 1
        let task = Task {
            await previous?.value
            defer { pendingInstalls -= 1 }
            return await performInstall(urls, replaceExisting: replaceExisting, quiet: quiet)
        }
        installQueue = Task { _ = await task.value }
        return task
    }

    private func performInstall(_ urls: [URL], replaceExisting: Bool, quiet: Bool) async -> InstallResult {
        var total = InstallResult()
        guard let manager else {
            total.errors.append(String(localized: "Choose your Mods folder first."))
            report(total)
            return total
        }
        let archives = urls.filter { ModManager.archiveExtensions.contains($0.pathExtension.lowercased()) }
        guard !archives.isEmpty else {
            show("Nothing to install", "Drop or choose mod archives (.zip, .7z, .rar) downloaded from Nexus or elsewhere.")
            return total
        }

        let missingBefore = Set(missingDependencies.map(\.id))
        for archive in archives {
            do {
                let prepared = try await manager.prepareInstall(archive: archive)
                var overwrite = replaceExisting
                if !prepared.conflicts.isEmpty && !replaceExisting {
                    guard let choice = await askAboutConflicts(prepared) else {
                        prepared.discard()  // cancelled this archive
                        continue
                    }
                    overwrite = choice
                }
                total.merge(await manager.commit(prepared, overwrite: overwrite))
            } catch let error as ModManagerError where error.revealURL != nil {
                // SMAPI's installer: unpacked to Downloads rather than installed.
                NSWorkspace.shared.activateFileViewerSelecting([error.revealURL!])
                show("SMAPI Installer Ready", detail: error.message)
            } catch {
                total.errors.append(error.localizedDescription)
            }
        }

        applyPendingSettings(to: total.installedFolders)  // from an imported profile
        refresh()
        if !total.installed.isEmpty {
            Task { await checkForUpdates() }
            let newlyMissing = missingDependencies.filter { !missingBefore.contains($0.id) }
            if !newlyMissing.isEmpty {
                Task {
                    await resolveMissingDependencies()
                    requirementsPrompt = newlyMissing
                }
            }
        }
        if !quiet || !total.errors.isEmpty {
            report(total)
        }
        return total
    }

    func resolveConflict(_ overwrite: Bool?) {
        guard let prompt = conflictPrompt else { return }
        conflictPrompt = nil
        prompt.continuation.resume(returning: overwrite)
    }

    private func askAboutConflicts(_ prepared: PreparedInstall) async -> Bool? {
        await withCheckedContinuation { continuation in
            conflictPrompt = ConflictPrompt(
                archiveName: prepared.archiveName,
                names: prepared.conflicts,
                continuation: continuation
            )
        }
    }

    private func report(_ result: InstallResult) {
        guard !result.isEmpty else { return }
        var lines: [String] = []
        if !result.installed.isEmpty { lines.append(String(localized: "Installed/updated: \(result.installed.joined(separator: ", "))")) }
        if !result.skipped.isEmpty { lines.append(String(localized: "Skipped: \(result.skipped.joined(separator: ", "))")) }
        if !result.errors.isEmpty { lines.append(String(localized: "Errors:\n\(result.errors.joined(separator: "\n"))")) }
        let title = result.errors.isEmpty ? String(localized: "Install Complete") : String(localized: "Install Finished with Problems")
        show(localizedTitle: title, detail: lines.joined(separator: "\n\n"))
    }

    // MARK: Downloads

    /// Handles nxm:// links from the website's "Mod Manager Download" button,
    /// and archive files opened with the app.
    func handleOpenURL(_ url: URL) {
        if url.isFileURL {
            install([url])
            return
        }
        guard isReadyForLinks else {
            pendingLinks.append(url)  // the Nexus key is still being read
            return
        }
        // Baldur's Gate 3 links go on to Tadpole (which passes Stardew Valley
        // links back), so either app can be the browser's nxm handler.
        if url.scheme?.lowercased() == "nxm", url.host?.lowercased() == "baldursgate3",
           let tadpole = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "local.tadpole") {
            NSWorkspace.shared.open([url], withApplicationAt: tadpole, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        if let collection = NXMCollectionLink(url: url), collection.gameDomain == NexusClient.gameDomain {
            collectionSheet = CollectionSheetRequest(slug: collection.slug, revision: collection.revision)
            NSApp.activate()
            return
        }
        guard let link = NXMLink(url: url) else {
            show("Unsupported Link", detail: url.absoluteString)
            return
        }
        guard link.gameDomain == NexusClient.gameDomain else {
            show("Not a Stardew Valley Mod", "This link is for “\(link.gameDomain)”. Only Stardew Valley mods can be installed here.")
            return
        }
        // A page of the download queue, from the app's browser or another one.
        let queued = browserQueue.first { $0.modID == link.modID && $0.fileID == link.fileID } ?? browserQueue.first { $0.modID == link.modID }
        let started = downloadAndInstall(modID: link.modID, fileID: link.fileID, title: queued?.title ?? "Nexus mod \(link.modID)",
                                         key: link.key, expires: link.expires, profile: queued?.profile)
        if started, let queued { finishQueuedPage(queued) }
    }

    /// Downloads one Nexus file and installs it, replacing an older copy.
    /// `profile` is the one it's for when that isn't the profile in use.
    /// Returns whether the download started.
    @discardableResult
    func downloadAndInstall(modID: Int, fileID: Int, title: String, key: String? = nil, expires: String? = nil, profile: String? = nil) -> Bool {
        guard manager != nil else {
            show("Choose Your Mods Folder", "Pick your Mods folder before installing mods.")
            return false
        }
        guard nexusAPIKey != nil else {
            show("Nexus API Key Needed", "Add your personal Nexus Mods API key in Settings → Nexus Mods to download mods.")
            return false
        }

        // The profile this download is for (it may not be in use when it finishes).
        let item = DownloadItem(title: title, source: .init(modID: modID, fileID: fileID, key: key, expires: expires, profile: profile ?? activeProfile))
        downloads.insert(item, at: 0)
        start(item)

        let client = nexusClient
        Task {
            if title.hasPrefix("Nexus mod "), let mod = try? await client.mod(id: modID) {
                item.title = mod.name
            }
        }
        return true
    }

    /// Runs a download, or runs it again after it failed.
    func start(_ item: DownloadItem) {
        guard let source = item.source else { return }
        item.state = .waiting
        item.progress = 0
        let client = nexusClient
        let gate = downloadGate
        item.task = Task {
            var folder: URL?
            do {
                // A few at a time. The link is asked for once it's this
                // download's turn: Nexus's links stop working after a while.
                let file = try await gate.run {
                    let url = try await client.downloadURL(modID: source.modID, fileID: source.fileID, key: source.key, expires: source.expires)
                    await MainActor.run { item.state = .downloading }
                    return try await FileDownloader.download(url) { fraction in
                        Task { @MainActor in item.progress = max(item.progress, fraction) }
                    }
                }
                folder = file.deletingLastPathComponent()
                try Task.checkCancellation()
                item.state = .installing
                // What the profile in use had before the install (the rescan after it adds new mods).
                let inUseBefore = profiles[activeProfile ?? ""] ?? []
                let result = await install([file], replaceExisting: true, quiet: true).value
                assignInstalled(result.installedFolders, to: source.profile, inUseBefore: inUseBefore)
                item.state = result.errors.isEmpty ? .installed : .failed(result.errors.joined(separator: "\n"))
            } catch {
                if Task.isCancelled {
                    downloads.removeAll { $0 === item }
                } else {
                    item.state = .failed(error.localizedDescription)
                }
            }
            if let folder { try? FileManager.default.removeItem(at: folder) }
        }
    }

    /// Stops a download that hasn't been installed yet and takes it off the list.
    func cancel(_ item: DownloadItem) {
        guard item.canCancel else { return }
        item.task?.cancel()
    }

    func clearFinishedDownloads() {
        downloads.removeAll { $0.isFinished }
    }

    /// Installs the best file for each Nexus mod: directly for Premium
    /// accounts, otherwise by walking the in-app browser through each mod's
    /// "Mod Manager Download" page.
    func queueNexusInstalls(_ requests: [NexusInstallRequest]) {
        guard !requests.isEmpty else { return }
        guard nexusAPIKey != nil else {
            show("Nexus API Key Needed", "Add your personal Nexus Mods API key in Settings → Nexus Mods to download mods.")
            return
        }
        let client = nexusClient
        let isPremium = nexusAccount.user?.isPremium == true

        let ids = Set(requests.map(\.modID))
        preparingNexusIDs.formUnion(ids)
        let profile = activeProfile  // the downloads join it, even after a switch
        Task {
            defer { preparingNexusIDs.subtract(ids) }
            // Mods without a pinned file (a collection's have one): all their
            // file lists together, not one request each.
            let files: [Int: [NexusFile]]
            do {
                files = try await client.files(forMods: requests.filter { $0.fileID == nil }.map(\.modID))
            } catch {
                return show("Some Mods Couldn't Be Queued", detail: error.localizedDescription)
            }
            var pages: [BrowserQueueItem] = []
            var failures: [String] = []
            for request in requests {
                guard let fileID = request.fileID ?? NexusFile.bestMatch(in: files[request.modID] ?? [], version: request.version)?.fileId else {
                    failures.append(String(localized: "\(request.title): no downloadable file"))
                    continue
                }
                if isPremium {
                    downloadAndInstall(modID: request.modID, fileID: fileID, title: request.title, profile: profile)
                } else {
                    pages.append(BrowserQueueItem(
                        title: request.title,
                        url: NexusClient.modManagerDownloadPageURL(modID: request.modID, fileID: fileID),
                        modID: request.modID,
                        fileID: fileID,
                        profile: profile
                    ))
                }
            }
            if !pages.isEmpty {
                browserQueue += pages
                openInBrowser(browserQueue[0].url)
            }
            if !failures.isEmpty {
                show("Some Mods Couldn't Be Queued", detail: failures.joined(separator: "\n"))
            }
        }
    }

    // MARK: In-app browser

    func openInBrowser(_ url: URL) {
        browserRequest = BrowserRequest(url: url)
    }

    /// A queued page's download started: goes to the next one, unless another
    /// page is on screen (its mod was downloaded from somewhere else).
    private func finishQueuedPage(_ page: BrowserQueueItem) {
        if browserQueue.first == page {
            advanceBrowserQueue()
        } else {
            browserQueue.removeAll { $0 == page }
        }
    }

    func advanceBrowserQueue() {
        guard !browserQueue.isEmpty else { return }
        browserQueue.removeFirst()
        if let next = browserQueue.first {
            openInBrowser(next.url)
        } else {
            browserQueueFinished += 1  // every download started: close the browser
        }
    }

    func cancelBrowserQueue() {
        browserQueue = []
    }

    /// A mod archive downloaded directly in the browser (e.g. "Manual download").
    func installBrowserDownload(_ file: URL) {
        let item = DownloadItem(title: file.lastPathComponent)
        item.state = .installing
        downloads.insert(item, at: 0)
        Task {
            let result = await install([file], replaceExisting: true, quiet: true).value
            item.state = result.errors.isEmpty ? .installed : .failed(result.errors.joined(separator: "\n"))
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        }
    }

    /// Mods that downloaded for a profile that's no longer in use: add them
    /// to that profile, and keep them off in the profile in use (unless it
    /// already had them).
    func assignInstalled(_ folders: [URL], to profile: String?, inUseBefore: [String]) {
        guard let profile, profile != activeProfile, let saved = profiles[profile] else { return }
        let ids = folders.map { ManifestParser.parse(modFolder: $0).uniqueID }.filter { !$0.isEmpty }
        guard !ids.isEmpty else { return }
        profiles[profile] = ProfileRules.merged(saved, adding: ids)
        persistProfiles()
        let wanted = Set(ids.map { $0.lowercased() })
        let inUse = Set(inUseBefore.map { $0.lowercased() })
        let toTurnOff = mods.filter { $0.isEnabled && wanted.contains($0.uniqueID.lowercased()) && !inUse.contains($0.uniqueID.lowercased()) }
        guard !toTurnOff.isEmpty else { return }
        _ = toggle(toTurnOff, to: false)
        refresh()
    }
}
