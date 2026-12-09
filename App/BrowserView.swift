// In-app web browser for Nexus Mods, powered by NexusKitUI.

import ModManagerCore
import NexusKitUI
import SwiftUI

struct BrowserView: View {
    @AppModelEnvironment private var model
    @State private var browser = NexusBrowserController()
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        NexusBrowserView(game: .stardewValley, controller: browser) {
            if let current = model.browserQueue.first {
                queueBanner(current)
                Divider()
            }
        }
        .overlay(alignment: .bottom) {
            if let active = model.downloads.first(where: { !$0.isFinished }) {
                DownloadToast(item: active)
                    .padding()
            }
        }
        .onAppear {
            browser.archiveExtensions = ModManager.archiveExtensions
            browser.onNXMLink = { _, url in model.browserDidReceiveNXM(url) }
            browser.onArchiveDownloaded = { model.installBrowserDownload($0) }
            browser.onDownloadFailed = { model.show("Download Failed", detail: $0) }
            if let request = model.browserRequest {
                browser.load(request.url)
            } else {
                browser.load(NexusGame.stardewValley.homeURL)
            }
        }
        .onChange(of: model.browserRequest) { _, request in
            if let request { browser.load(request.url) }
        }
        .onChange(of: model.browserQueueFinished) {
            // The queue's last download has started (it continues in Starseed).
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                dismissWindow(id: BrowserWindow.id)
            }
        }
    }

    private func queueBanner(_ current: BrowserQueueItem) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(.tint)
                .font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(current.title) — \(model.browserQueue.count) left")
                    .font(.headline)
                Text("Click **Slow download** below. The next mod opens automatically after each download starts.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Skip") { model.advanceBrowserQueue() }
            Button("Stop", role: .cancel) { model.cancelBrowserQueue() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

private struct DownloadToast: View {
    let item: DownloadItem

    var body: some View {
        HStack(spacing: 8) {
            ProgressView(value: item.state == .downloading ? item.progress : nil)
                .progressViewStyle(.circular)
                .controlSize(.small)
            Text(item.state == .installing ? "Installing \(item.title)…" : "Downloading \(item.title)…")
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(radius: 4)
    }
}
