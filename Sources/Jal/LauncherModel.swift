import Foundation
import JalCore
import Observation

@MainActor @Observable
final class LauncherModel {
    private let history: LaunchHistory
    private var apps: [String: Application] = [:]
    private var index = SearchIndex(items: [])
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    var onResultsChanged: () -> Void = {}
    private(set) var isLoading = true
    private(set) var results: [Application] = []
    private(set) var selection = 0
    var query = "" {
        didSet {
            if query != oldValue { search() }
        }
    }

    var selectedApp: Application? {
        results.indices.contains(selection) ? results[selection] : nil
    }

    init(defaults: UserDefaults = .standard) {
        history = LaunchHistory(defaults: defaults)
    }

    @discardableResult
    func refresh(
        after delay: Duration = .zero,
        discover: @escaping @Sendable () async -> [Application] = AppDiscovery.installedApps
    ) -> Task<Void, Never> {
        refreshTask?.cancel()
        let task = Task(priority: .utility) { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            let discovered = await discover()
            guard !Task.isCancelled else { return }
            self?.replaceApps(discovered)
        }
        refreshTask = task
        return task
    }

    func replaceApps(_ discovered: [Application]) {
        isLoading = false
        let updated = Dictionary(
            discovered.lazy.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        guard updated != apps else { return }

        apps = updated
        index = SearchIndex(items: apps.values.map { app in
            let usage = history.usage(for: app.id)
            return SearchItem(id: app.id, name: app.name, launches: usage.launches, lastUsed: usage.lastUsed)
        })
        // A folder change between navigating and pressing Return must not switch apps.
        search(keeping: selectedApp?.id)
    }

    func recordLaunch(of app: Application) {
        let usage = history.record(app.id, at: Self.now)
        index.updateUsage(id: app.id, launches: usage.launches, lastUsed: usage.lastUsed)
        // Opening an app usually dismisses the panel before the launch completes.
        guard !query.isEmpty else { return }
        search(keeping: selection == 0 ? nil : selectedApp?.id)
    }

    func move(by offset: Int) {
        guard !results.isEmpty else { return }
        selection = (selection + offset + results.count) % results.count
    }

    private static var now: UInt64 {
        UInt64(Date.now.timeIntervalSince1970)
    }

    private func search(keeping selectedID: String? = nil) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let ids = trimmed.isEmpty ? [] : index.search(query: trimmed, limit: 100, now: Self.now)
        results = ids.compactMap { apps[$0] }
        selection = selectedID.flatMap { id in results.firstIndex { $0.id == id } } ?? 0
        onResultsChanged()
    }
}
