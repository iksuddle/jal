import Foundation
import Testing
@testable import Jal

struct DiscoveryTests {
    @Test func duplicateBundlesRespectRootPriorityThenPath() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = directory.appending(path: "User")
        let shared = directory.appending(path: "Shared")
        try makeBundle(at: user.appending(path: "Zulu.app"))
        try makeBundle(at: user.appending(path: "Alpha.app"))
        try makeBundle(at: shared.appending(path: "Other.app"))

        #expect(AppDiscovery.scan([user, shared]).map { $0.url.lastPathComponent } == ["Alpha.app"])
        #expect(AppDiscovery.scan([shared, user]).map { $0.url.lastPathComponent } == ["Other.app"])
    }

    private func makeBundle(at url: URL) throws {
        let contents = url.appending(path: "Contents")
        let binaries = contents.appending(path: "MacOS")
        try FileManager.default.createDirectory(at: binaries, withIntermediateDirectories: true)
        let info = [
            "CFBundleIdentifier": "app.jal.test.duplicate",
            "CFBundleExecutable": "Fixture",
            "CFBundlePackageType": "APPL",
        ]
        let data = try PropertyListEncoder().encode(info)
        try data.write(to: contents.appending(path: "Info.plist"))
        try Data().write(to: binaries.appending(path: "Fixture"))
    }
}
