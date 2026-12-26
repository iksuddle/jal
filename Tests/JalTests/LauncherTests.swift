import Foundation
import Testing
@testable import Jal

@MainActor
struct LauncherTests {
    private let safari = Application(id: "safari", name: "Safari", url: URL(filePath: "/Safari.app"))
    private let spotify = Application(id: "spotify", name: "Spotify", url: URL(filePath: "/Spotify.app"))

    private func withHistory(_ test: (LauncherModel, UserDefaults) -> Void) {
        let suite = "JalTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = LauncherModel(defaults: defaults)
        model.replaceApps([safari, spotify])
        test(model, defaults)
    }

    @Test func navigationWrapsAndEditingResetsSelection() {
        withHistory { model, _ in
            #expect(model.results.isEmpty)
            model.query = "s"
            #expect(model.selectedApp == safari)
            model.move(by: -1)
            #expect(model.selectedApp == spotify)
            model.move(by: 1)
            #expect(model.selectedApp == safari)
            model.move(by: 1)
            model.query = "sa"
            #expect(model.selectedApp == safari)
            model.query = "no such app"
            model.move(by: -1)
            #expect(model.selectedApp == nil)
        }
    }

    @Test func updatesWhileSearching() {
        withHistory { model, _ in
            model.query = "s"
            model.replaceApps([spotify, spotify])
            #expect(model.results == [spotify])
            model.replaceApps([])
            #expect(model.selectedApp == nil)
        }
    }

    @Test func refreshKeepsTheSelectedAppWhenItsPositionChanges() {
        withHistory { model, _ in
            model.query = "s"
            model.move(by: 1)
            let slack = Application(id: "slack", name: "Slack", url: URL(filePath: "/Slack.app"))
            model.replaceApps([slack, safari, spotify])
            #expect(model.selection == 2)
            #expect(model.selectedApp == spotify)
            model.replaceApps([slack, safari])
            #expect(model.selection == 0)
            #expect(model.selectedApp == slack)
        }
    }

    @Test func unchangedCatalogAndHiddenLaunchSkipRedundantSearches() {
        withHistory { model, _ in
            model.onResultsChanged = { Issue.record("Unexpected search") }
            model.replaceApps([spotify, safari])
            model.recordLaunch(of: spotify)
        }
    }

    @Test func supersededScanReceivesCancellationAndCannotReplaceNewerResults() async {
        let model = LauncherModel()
        let (started, signal) = AsyncStream<Void>.makeStream()
        let first = model.refresh { [safari] in
            signal.yield(())
            try? await Task.sleep(for: .seconds(2))
            #expect(Task.isCancelled)
            return [safari]
        }
        for await _ in started { break }
        let second = model.refresh { [spotify] in [spotify] }
        await second.value
        await first.value
        model.query = "s"
        #expect(model.results == [spotify])
    }

    @Test func burstsOfChangesCoalesceBeforeScanning() async {
        let model = LauncherModel()
        let pending = model.refresh(after: .seconds(1)) {
            Issue.record("Superseded scan should never start")
            return []
        }
        await model.refresh { [spotify] in [spotify] }.value
        await pending.value
        model.query = "s"
        #expect(model.selectedApp == spotify)
    }

    @Test func historyRetainsPreviousCountsAndWritesOnlyTheLaunchedApp() {
        withHistory { _, defaults in
            let data = Data(#"{"safari":{"launches":4,"lastUsed":42}}"#.utf8)
            defaults.set(data, forKey: "history")
            let history = LaunchHistory(defaults: defaults)
            #expect(history.usage(for: safari.id).lastUsed == 42)
            let usage = history.record(safari.id, at: 100)
            #expect(usage.launches == 5)
            #expect(defaults.data(forKey: "history") == data)
            let restored = LaunchHistory(defaults: defaults)
            #expect(restored.usage(for: safari.id).launches == 5)
            #expect(restored.usage(for: safari.id).lastUsed == 100)
        }
    }

    @Test func corruptHistoryDoesNotPreventLearning() {
        withHistory { _, defaults in
            defaults.set(Data("invalid".utf8), forKey: "history")
            defaults.set(Data("invalid".utf8), forKey: "usage.spotify")
            let history = LaunchHistory(defaults: defaults)
            #expect(history.usage(for: spotify.id).launches == 0)
            #expect(history.record(spotify.id, at: 100).launches == 1)
            #expect(LaunchHistory(defaults: defaults).usage(for: spotify.id).launches == 1)
        }
    }

    @Test func successfulLaunchesAffectSubsequentSessions() {
        withHistory { model, defaults in
            model.recordLaunch(of: spotify)
            let restarted = LauncherModel(defaults: defaults)
            restarted.replaceApps([spotify, safari])
            restarted.query = "s"
            #expect(restarted.selectedApp == spotify)
        }
    }

    @Test func frequentChromeLaunchesChangeTheDefaultForCH() {
        let chess = Application(id: "chess", name: "Chess", url: URL(filePath: "/Chess.app"))
        let chrome = Application(id: "chrome", name: "Google Chrome", url: URL(filePath: "/Google Chrome.app"))
        withHistory { model, defaults in
            model.replaceApps([chess, chrome])
            model.query = "ch"
            #expect(model.selectedApp == chess)

            for _ in 0..<5 { model.recordLaunch(of: chrome) }
            #expect(model.selectedApp == chrome)

            let restarted = LauncherModel(defaults: defaults)
            restarted.replaceApps([chess, chrome])
            restarted.query = "ch"
            #expect(restarted.selectedApp == chrome)
        }
    }

    @Test func findsSystemAppsAndNestedUtilities() async {
        let apps = await AppDiscovery.installedApps()
        let ids = Set(apps.map(\.id))
        #expect(ids.contains("com.apple.finder"))
        #expect(ids.contains("com.apple.TextEdit"))
        #expect(ids.contains("com.apple.Terminal"))
        #expect(ids.count == apps.count)
        #expect(!apps.contains { $0.name.hasSuffix(".app") })
    }
}
