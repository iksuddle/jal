import Foundation

struct Application: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let url: URL
}

enum AppDiscovery {
    static let folders = [
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications"),
        URL(filePath: "/Applications"),
        URL(filePath: "/System/Applications"),
        URL(filePath: "/System/Library/CoreServices/Applications"),
    ]

    @concurrent
    static func installedApps() async -> [Application] {
        var apps = scan(folders)
        guard !Task.isCancelled else { return [] }
        if let finder = application(at: URL(filePath: "/System/Library/CoreServices/Finder.app")),
           !apps.contains(where: { $0.id == finder.id }) {
            apps.append(finder)
        }
        return apps
    }

    static func scan(_ folders: [URL]) -> [Application] {
        let files = FileManager()
        var apps: [String: Application] = [:]

        // Earlier roots win (user, shared, then system). Resolve duplicates
        // within a root by path, independent of directory enumeration order.
        for folder in folders {
            guard !Task.isCancelled else { return [] }
            guard let contents = files.enumerator(
                at: folder,
                includingPropertiesForKeys: [],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }

            var candidates: [String: Application] = [:]
            for case let url as URL in contents {
                guard !Task.isCancelled else { return [] }
                guard url.pathExtension.lowercased() == "app" else { continue }
                // Even a partially installed bundle may contain helper apps.
                contents.skipDescendants()
                guard let app = application(at: url, files: files) else { continue }
                if let existing = candidates[app.id], existing.url.path < url.path { continue }
                candidates[app.id] = app
            }
            apps.merge(candidates, uniquingKeysWith: { first, _ in first })
        }
        return Array(apps.values)
    }

    private static func application(at url: URL, files: FileManager = FileManager()) -> Application? {
        guard let bundle = Bundle(url: url),
              let id = bundle.bundleIdentifier,
              id != Bundle.main.bundleIdentifier,
              bundle.object(forInfoDictionaryKey: "LSBackgroundOnly") as? Bool != true,
              bundle.executableURL != nil
        else { return nil }

        var name = files.displayName(atPath: url.path)
        if name.hasSuffix(".app") { name.removeLast(4) }
        return Application(id: id, name: name, url: url)
    }
}
