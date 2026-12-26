import AppKit
import Observation

@MainActor @Observable
final class AppIcons {
    static let shared = AppIcons()
    private var cache = makeCache()

    func image(for app: Application) -> NSImage {
        let key = app.url as NSURL
        if let image = cache.object(forKey: key) { return image }
        let image = NSWorkspace.shared.icon(forFile: app.url.path)
        cache.setObject(image, forKey: key)
        return image
    }

    func invalidate() {
        // Replacing the cache also refreshes visible rows after an in-place app update.
        cache = Self.makeCache()
    }

    private static func makeCache() -> NSCache<NSURL, NSImage> {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 64
        return cache
    }
}
