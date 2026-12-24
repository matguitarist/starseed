// Pictures of installed mods from their Nexus pages: a small thumbnail in
// the Installed list and a larger picture in the details panel.

import AppKit
import ModManagerCore
import PictureKitUI
import SwiftUI

extension AppModel {
    /// Fetches Nexus info (pictures) for installed mods not looked up yet.
    func loadNexusModInfo() async {
        let ids = Array(Set(mods.compactMap { nexusID(for: $0) })).filter { nexusModInfo[$0] == nil }.sorted()
        guard !ids.isEmpty, let found = try? await nexusClient.mods(ids: ids) else { return }
        for mod in found { nexusModInfo[mod.modId] = mod }
    }

    /// The Nexus page info for a row: the first part with a known page.
    func nexusInfo(for mods: [ModInfo]) -> NexusMod? {
        mods.lazy.compactMap { self.nexusID(for: $0) }.compactMap { self.nexusModInfo[$0] }.first
    }
}

/// Decoded Nexus pictures kept in PictureCache (bounded memory, decoded at display size off the main thread).
@MainActor
final class ImageCache {
    static let shared = ImageCache()
    private var loading: [String: Task<CGImage?, Never>] = [:]

    func cached(_ url: URL, maxPixels: Int = 1024) -> CGImage? {
        PictureCache.shared.cached(PictureSource(id: url.absoluteString) { _ in nil }, maxPixels: maxPixels)
    }

    func image(for url: URL, maxPixels: Int = 1024) async -> CGImage? {
        if let hit = cached(url, maxPixels: maxPixels) { return hit }
        let key = "\(PictureCache.step(maxPixels))|\(url.absoluteString)"
        if let task = loading[key] { return await task.value }
        let task = Task<CGImage?, Never> {
            guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
            let source = PictureSource.data(id: url.absoluteString) { data }
            return await PictureCache.shared.image(source, maxPixels: maxPixels)
        }
        loading[key] = task
        let image = await task.value
        loading[key] = nil
        return image
    }

    /// Shows a view's picture: the cached one at once, or the downloaded one
    /// unless the view has moved on to another picture meanwhile.
    func load(_ url: URL?, maxPixels: Int, show: (CGImage?) -> Void) async {
        guard let url else { return show(nil) }
        let hit = cached(url, maxPixels: maxPixels)
        show(hit)
        guard hit == nil else { return }
        let image = await image(for: url, maxPixels: maxPixels)
        if !Task.isCancelled { show(image) }
    }
}

/// A mod picture from Nexus, filling its frame; a puzzle piece meanwhile
/// and for mods without one.
struct ModPicture: View {
    let url: URL?
    var cornerRadius: CGFloat = 4
    var maxPixels = 256
    @State private var image: CGImage?

    var body: some View {
        // An overlay takes the frame's size, so a wide picture is cropped
        // instead of widening the row.
        Rectangle()
            .fill(.quaternary.opacity(0.5))
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "puzzlepiece.extension")
                        .foregroundStyle(.tertiary)
                        .imageScale(.small)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .task(id: url) {
            await ImageCache.shared.load(url, maxPixels: maxPixels) { image = $0 }
        }
    }
}

/// The large picture at the top of the details panel.
struct ModHeaderPicture: View {
    @AppModelEnvironment private var model
    @AppStorage(Preferences.showModPictures) private var showModPictures = true
    let mods: [ModInfo]

    var body: some View {
        if showModPictures, let info = model.nexusInfo(for: mods), let url = info.pictureURL ?? info.thumbnailURL {
            ShapedPicture(url: url)
        }
    }
}

/// A picture as wide as its container, in its own shape: landscape pictures
/// fill the width; portrait ones are shown whole (up to 4:5), over a blurred
/// copy of themselves.
struct ShapedPicture: View {
    let url: URL
    var cornerRadius: CGFloat = 8
    @State private var image: CGImage?

    /// Tallest box for portrait pictures (width / height).
    private static let tallestAspect: CGFloat = 0.8

    var body: some View {
        Group {
            if let image, image.width > 0, image.height > 0 {
                let aspect = CGFloat(image.width) / CGFloat(image.height)
                ZStack {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .blur(radius: 24)
                        .opacity(0.6)
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(max(aspect, Self.tallestAspect), contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            } else {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.quaternary.opacity(0.5))
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
            }
        }
        .task(id: url) {
            await ImageCache.shared.load(url, maxPixels: 1024) { image = $0 }
        }
    }
}

/// A picture shown whole in a fixed box (list rows, headers), over a blurred
/// copy of itself, so pictures of any shape line up at the same size.
struct FittedPicture: View {
    let url: URL?
    var cornerRadius: CGFloat = 8
    @State private var image: CGImage?

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(.quaternary.opacity(0.5))
            .overlay {
                if let image {
                    ZStack {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .blur(radius: 12)
                            .opacity(0.6)
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .task(id: url) {
                await ImageCache.shared.load(url, maxPixels: 512) { image = $0 }
            }
    }
}
