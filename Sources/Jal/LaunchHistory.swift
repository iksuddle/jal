import Foundation

struct LaunchHistory {
    struct Usage: Codable {
        var launches: UInt32 = 0
        var lastUsed: UInt64 = 0
    }

    private let defaults: UserDefaults
    private let legacy: [String: Usage]
    private let decoder: JSONDecoder
    private let encoder = JSONEncoder()

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let decoder = JSONDecoder()
        self.decoder = decoder
        // Older releases saved all apps together. Upgrade each app on its next launch.
        let data = defaults.data(forKey: "history")
        legacy = data.flatMap { try? decoder.decode([String: Usage].self, from: $0) } ?? [:]
    }

    func usage(for id: String) -> Usage {
        if let data = defaults.data(forKey: "usage.\(id)"),
           let usage = try? decoder.decode(Usage.self, from: data) {
            return usage
        }
        return legacy[id] ?? Usage()
    }

    func record(_ id: String, at time: UInt64) -> Usage {
        var usage = usage(for: id)
        if usage.launches < .max { usage.launches += 1 }
        usage.lastUsed = time
        if let data = try? encoder.encode(usage) {
            defaults.set(data, forKey: "usage.\(id)")
        }
        return usage
    }
}
