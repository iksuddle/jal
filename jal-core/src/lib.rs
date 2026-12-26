//! Search and ranking. The caller owns discovery, persistence and opening results.
//! IDs are opaque so another source (e.g. files) can have its own independent index.

use std::cmp::Reverse;
use std::sync::Mutex;

use nucleo_matcher::pattern::{AtomKind, CaseMatching, Normalization, Pattern};
use nucleo_matcher::{Config, Matcher, Utf32String, chars};

uniffi::setup_scaffolding!();

const PREFIX_BONUS: u32 = 48;
const INITIALS_BONUS: u32 = 40;
const WORD_PREFIX_BONUS: u32 = 32;
const MAX_FUZZY_USAGE_BONUS: u32 = 24;
const POINTS_PER_DOUBLING: f64 = 8.0;
const RECENCY_DAYS: u64 = 7;
const SECONDS_PER_DAY: u64 = 86_400;

#[derive(uniffi::Record)]
pub struct SearchItem {
    pub id: String,
    pub name: String,
    pub launches: u32,
    /// Unix seconds, or zero for an item that has never been opened.
    pub last_used: u64,
}

struct Entry {
    id: String,
    text: Utf32String,
    lowercase: String,
    normalized: Option<String>,
    initials: String,
    frequency: u32,
    last_used: u64,
}

fn words(name: &str) -> impl Iterator<Item = &str> {
    name.split(|c: char| !c.is_alphanumeric())
}

// Use the same graphemes and accent folding as the matcher for ranking bonuses.
// Keep the original spelling for exact matches and deterministic tie-breaking.
fn normalized(text: &str) -> String {
    chars::graphemes(text)
        .map(chars::normalize)
        .map(chars::to_lower_case)
        .collect()
}

fn frequency_bonus(launches: u32) -> u32 {
    (POINTS_PER_DOUBLING * (1.0 + f64::from(launches)).log2()).round() as u32
}

impl From<SearchItem> for Entry {
    fn from(item: SearchItem) -> Self {
        let lowercase = item.name.to_lowercase();
        let normalized = (!item.name.is_ascii()).then(|| normalized(&item.name));
        let initials = words(normalized.as_deref().unwrap_or(&lowercase))
            .filter_map(|word| word.chars().next())
            .collect();

        Self {
            id: item.id,
            text: Utf32String::from(item.name),
            lowercase,
            initials,
            normalized,
            frequency: frequency_bonus(item.launches),
            last_used: item.last_used,
        }
    }
}

impl Entry {
    fn bonus(&self, query: &str, now: u64) -> u32 {
        let usage = self.frequency + self.recency_bonus(now);
        let name = self.normalized.as_deref().unwrap_or(&self.lowercase);
        if name.starts_with(query) {
            PREFIX_BONUS + usage
        } else if self.initials == query {
            INITIALS_BONUS + usage
        } else if words(name).any(|word| word.starts_with(query)) {
            WORD_PREFIX_BONUS + usage
        } else {
            // A few scattered letters in a favorite shouldn't bury a prefix match.
            usage.min(MAX_FUZZY_USAGE_BONUS)
        }
    }

    fn recency_bonus(&self, now: u64) -> u32 {
        if self.last_used == 0 {
            return 0;
        }
        let days = now.saturating_sub(self.last_used) / SECONDS_PER_DAY;
        RECENCY_DAYS.saturating_sub(days) as u32
    }
}

// Field order defines the ranking. Prefer short names on a tie, then
// use the name and stable ID so discovery order never changes the list.
#[derive(Eq, Ord, PartialEq, PartialOrd)]
struct Hit<'a> {
    exact: Reverse<bool>,
    score: Reverse<u32>,
    length: usize,
    name: &'a str,
    id: &'a str,
}

#[derive(uniffi::Object)]
pub struct SearchIndex {
    inner: Mutex<Index>,
}

struct Index {
    entries: Vec<Entry>,
    matcher: Matcher,
}

#[uniffi::export]
impl SearchIndex {
    #[uniffi::constructor]
    pub fn new(items: Vec<SearchItem>) -> Self {
        let mut entries: Vec<_> = items.into_iter().map(Entry::from).collect();
        // A sorted catalog lets us update one ID without a second copy of every ID.
        entries.sort_unstable_by(|a, b| a.id.cmp(&b.id));
        Self {
            inner: Mutex::new(Index {
                entries,
                matcher: Matcher::new(Config::DEFAULT),
            }),
        }
    }

    pub fn update_usage(&self, id: &str, launches: u32, last_used: u64) {
        let mut index = self.inner.lock().expect("index lock poisoned");
        // An app can disappear between opening it and recording its launch.
        if let Ok(i) = index
            .entries
            .binary_search_by(|entry| entry.id.as_str().cmp(id))
        {
            let entry = &mut index.entries[i];
            entry.frequency = frequency_bonus(launches);
            entry.last_used = last_used;
        }
    }

    pub fn search(&self, query: &str, limit: u32, now: u64) -> Vec<String> {
        let query = query.trim();
        if query.is_empty() || limit == 0 {
            return Vec::new();
        }

        let pattern = Pattern::new(
            query,
            CaseMatching::Ignore,
            Normalization::Smart,
            AtomKind::Fuzzy,
        );
        let lowercase = query.to_lowercase();
        let folded = (!query.is_ascii()).then(|| normalized(query));
        let query = folded.as_deref().unwrap_or(&lowercase);
        let mut index = self.inner.lock().expect("index lock poisoned");
        let Index { entries, matcher } = &mut *index;
        let mut hits = Vec::new();
        for entry in entries.iter() {
            let Some(score) = pattern.score(entry.text.slice(..), matcher) else {
                continue;
            };
            let score = score + entry.bonus(query, now);
            hits.push(Hit {
                exact: Reverse(entry.lowercase == lowercase),
                score: Reverse(score),
                length: entry.text.len(),
                name: &entry.lowercase,
                id: &entry.id,
            });
        }

        // Only sort the portion that will cross the Swift boundary.
        let limit = limit as usize;
        if hits.len() > limit {
            hits.select_nth_unstable(limit);
            hits.truncate(limit);
        }
        hits.sort_unstable();
        hits.into_iter().map(|hit| hit.id.to_owned()).collect()
    }
}
