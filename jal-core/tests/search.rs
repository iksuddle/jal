use jal_core::{SearchIndex, SearchItem};

const NOW: u64 = 1_800_000_000;

fn item(name: &str) -> SearchItem {
    SearchItem {
        id: name.into(),
        name: name.into(),
        launches: 0,
        last_used: 0,
    }
}

fn launched(name: &str, launches: u32, last_used: u64) -> SearchItem {
    SearchItem {
        launches,
        last_used,
        ..item(name)
    }
}

#[test]
fn repeated_launches_promote_a_later_word_over_a_name_prefix() {
    let fresh = SearchIndex::new(vec![item("Chess"), item("Google Chrome")]);
    assert_eq!(fresh.search("ch", 1, NOW), ["Chess"]);

    let learned = SearchIndex::new(vec![item("Chess"), launched("Google Chrome", 5, NOW)]);
    assert_eq!(learned.search("ch", 1, NOW), ["Google Chrome"]);
    assert_eq!(
        learned.search("CH", 1, NOW + 14 * 86_400),
        ["Google Chrome"]
    );
}

#[test]
fn a_popular_interior_match_does_not_displace_a_prefix() {
    let index = SearchIndex::new(vec![launched("Sketch", 10_000, NOW), item("Chess")]);
    assert_eq!(index.search("ch", 2, NOW), ["Chess", "Sketch"]);
}

#[test]
fn frequent_launches_beat_an_occasional_more_recent_choice() {
    let index = SearchIndex::new(vec![
        launched("Chess", 10, NOW),
        launched("Google Chrome", 100, NOW - 86400),
    ]);
    assert_eq!(index.search("ch", 2, NOW), ["Google Chrome", "Chess"]);
}

#[test]
fn matches_prefixes_initials_and_nonconsecutive_letters() {
    let index = SearchIndex::new(
        [
            "Visual Studio Code",
            "Google Chrome",
            "Safari Technology Preview",
            "Safari",
            "Shazam",
        ]
        .map(item)
        .into(),
    );
    for (query, expected) in [
        (" vsc ", "Visual Studio Code"),
        ("gc", "Google Chrome"),
        ("sAf", "Safari"),
        ("sfr", "Safari"),
        ("studio vis", "Visual Studio Code"),
    ] {
        assert_eq!(index.search(query, 1, NOW), [expected]);
    }
}

#[test]
fn learns_from_usage_without_overriding_exact_matches() {
    let spotify = launched("Spotify", 1000, NOW);
    let index = SearchIndex::new(vec![item("Safari"), spotify, item("Spot")]);
    assert_eq!(index.search("s", 1, NOW), ["Spotify"]);
    assert_eq!(index.search("spot", 1, NOW), ["Spot"]);
}

#[test]
fn distinguishes_frequency_and_recency() {
    let index = SearchIndex::new(vec![
        launched("Slack", 1, NOW),
        launched("Safari", 1, NOW - 7 * 86_400),
        launched("Spotify", 4, NOW),
    ]);
    assert_eq!(index.search("s", 3, NOW), ["Spotify", "Slack", "Safari"]);
}

#[test]
fn limits_results_and_breaks_ties_deterministically() {
    let index = SearchIndex::new(["Mail", "Maps", "Math", "Mast"].map(item).into());
    assert_eq!(index.search("m", 2, NOW), ["Mail", "Maps"]);
    for query in ["", "   ", "xyz", "^ma", "!ma"] {
        assert!(index.search(query, 10, NOW).is_empty());
    }
    assert!(index.search("m", 0, NOW).is_empty());
}

#[test]
fn returns_opaque_ids_and_matches_localized_names() {
    let index = SearchIndex::new(vec![
        SearchItem {
            id: "a".into(),
            ..item("Éditeur")
        },
        SearchItem {
            id: "b".into(),
            ..item("写真")
        },
    ]);
    assert_eq!(index.search("edit", 1, NOW), ["a"]);
    assert_eq!(index.search("写真", 1, NOW), ["b"]);
}

#[test]
fn updating_one_item_matches_rebuilding_and_ignores_missing_ids() {
    let index = SearchIndex::new(vec![item("Google Chrome"), item("Chess"), item("Sketch")]);
    assert_eq!(index.search("ch", 1, NOW), ["Chess"]);
    index.update_usage("Google Chrome", 5, NOW);
    index.update_usage("removed", 100, NOW);
    let rebuilt = SearchIndex::new(vec![
        item("Chess"),
        launched("Google Chrome", 5, NOW),
        item("Sketch"),
    ]);
    for query in ["ch", "gc", "e", "removed"] {
        assert_eq!(index.search(query, 3, NOW), rebuilt.search(query, 3, NOW));
    }
    index.update_usage("Google Chrome", 0, 0);
    assert_eq!(index.search("ch", 1, NOW), ["Chess"]);
}

#[test]
fn accent_folding_counts_for_prefixes_and_initials_but_preserves_exact_spelling() {
    for name in ["Éditeur", "E\u{301}diteur"] {
        let index = SearchIndex::new(vec![launched(name, 10, NOW), item("EditPad")]);
        assert_eq!(index.search("edi", 1, NOW), [name]);
    }
    let index = SearchIndex::new(vec![launched("École Studio", 100, NOW), item("Escape")]);
    assert_eq!(index.search("es", 1, NOW), ["École Studio"]);
    let index = SearchIndex::new(vec![launched("Café", 100, NOW), item("Cafe")]);
    assert_eq!(index.search("cafe", 1, NOW), ["Cafe"]);
    assert_eq!(index.search("café", 1, NOW), ["Café"]);
}
