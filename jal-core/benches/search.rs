//! Repeatable timing for the in-memory search path, excluding discovery and UI.
use jal_core::{SearchIndex, SearchItem};
use std::hint::black_box;
use std::time::Instant;

fn main() {
    let names = [
        "Safari",
        "Visual Studio Code",
        "System Settings",
        "Spotify",
        "Terminal",
        "Google Chrome",
        "Éditeur",
        "TextEdit",
        "Keychain Access",
        "Preview",
    ];
    let items = (0..1000)
        .map(|i| SearchItem {
            id: format!("app.{i}"),
            name: format!("{} {i}", names[i % names.len()]),
            launches: (i % 8) as u32,
            last_used: 1_800_000_000,
        })
        .collect();
    let index = SearchIndex::new(items);
    let queries = ["s", "sa", "saf", "vsc", "gc", "edit", "notfound", "e"];
    let mut times = Vec::new();
    for query in queries.into_iter().cycle().take(10_000) {
        let start = Instant::now();
        black_box(index.search(query, 100, 1_800_000_100));
        times.push(start.elapsed());
    }
    times.sort_unstable();
    println!(
        "1,000 items, 10,000 queries: median {:?}, p95 {:?}",
        times[5000], times[9500]
    );
}
