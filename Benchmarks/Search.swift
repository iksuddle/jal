// Run with make bench. Exercise Swift argument conversion, the Rust search,
// and mapping returned IDs back to Swift values, without rendering a window.
import Foundation
import JalCore

let names = [
    "Safari", "Visual Studio Code", "System Settings", "Spotify", "Terminal",
    "Google Chrome", "Éditeur", "TextEdit", "Keychain Access", "Preview",
]
let items = (0..<1_000).map { i in
    SearchItem(
        id: "app.\(i)", name: "\(names[i % names.count]) \(i)",
        launches: UInt32(i % 8), lastUsed: 1_800_000_000
    )
}
let catalog = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
let index = SearchIndex(items: items)
let queries = ["s", "sa", "saf", "vsc", "gc", "edit", "notfound", "e"]

func measure(_ label: String, operation: (Int) -> Void) {
    var samples: [UInt64] = []
    samples.reserveCapacity(10_000)
    for i in 0..<10_000 {
        let start = DispatchTime.now().uptimeNanoseconds
        operation(i)
        samples.append(DispatchTime.now().uptimeNanoseconds - start)
    }
    samples.sort()
    let median = Double(samples[5_000]) / 1_000
    let p95 = Double(samples[9_500]) / 1_000
    print("\(label) – median \(median) µs, p95 \(p95) µs")
}

measure("Search and resolve IDs") { i in
    let query = queries[i % queries.count]
    let ids = index.search(query: query, limit: 100, now: 1_800_000_100)
    let resolved = ids.compactMap { catalog[$0] }
    precondition(resolved.count == ids.count)
}
measure("Update usage") { i in
    index.updateUsage(id: items[i % items.count].id, launches: UInt32(i), lastUsed: 1_800_000_100)
}
