# ahocorasick — port of Rust's `aho-corasick` crate

> Compiler: Nimony 6.0.0 (commit `a02d1c5c4`, 2026-12-29). Usage and API: [README.md](README.md).

A classical Aho-Corasick automaton: a prefix trie of the patterns with
BFS-computed failure links and flattened output lists (the textbook NFA
formulation), supporting multiple simultaneous substring searches.

## What is ported
- `initAhoCorasick(patterns, kind)` — build the automaton (the crate's
  `AhoCorasick::new` / `AhoCorasickBuilder::match_kind(..).build`).
- `MatchKind` — `mkStandard` (leftmost-shortest, the default),
  `mkLeftmostFirst`, `mkLeftmostLongest`, with the crate's exact match
  semantics (including the leftmost-first build-time pruning rule and the
  non-overlapping iterator's empty-match handling).
- `Match` (`patternIdx`/`start`/`endPos`/`valid`) with `initMatch`,
  `noMatch`, `isEmpty`, `==`, `$`.
- Search: `find`, `isMatch`, `findLeftmostFirst`, `findLeftmostLongest`.
- Iterators: `findAll` (non-overlapping, dispatched on the automaton's
  kind), `findAllLeftmostFirst`, `findAllLeftmostLongest`,
  `findOverlapping` (standard semantics only), plus the `iterMatches`
  alias of `findAll`.
- Introspection: `patterns(ac, i)`, `patternCount(ac)`.

## Deviations from the Rust crate
- Only the classical NFA is ported. The crate's DFA, contiguous-NFA,
  packed (Teddy) and prefilter acceleration layers are not — reported
  matches are byte-for-byte identical, only throughput differs.
- Anchored searches (`Input::anchored` / `StartKind`), ASCII case
  insensitivity, and stream (`stream_find_iter`) searching are not
  ported; all searches are unanchored, case-sensitive, over one string.
- `find` returns a `Match` whose `valid` flag distinguishes the "no
  match" sentinel instead of `Option<Match>`; `Match::end` is
  `endPos` (`end` is a Nim keyword).
- The crate panics when calling `find_overlapping_iter` on a leftmost
  automaton; this port avoids exceptions entirely — `findOverlapping`
  is only meaningful on a `mkStandard` automaton (nothing checks it).
- Empty patterns are fully supported (match at every position, exactly
  like the crate, including the duplicate-empty-pattern report order).

## Tests
`tests/test_ahocorasick.nim` ports the crate's own search tables from
`src/tests.rs` verbatim: BASICS, NON_OVERLAPPING, STANDARD, OVERLAPPING,
LEFTMOST, LEFTMOST_FIRST, LEFTMOST_LONGEST and REGRESSION — 305
search-table assertions (64 standard non-overlapping, 61 standard
overlapping, 89 leftmost-first, 91 leftmost-longest) plus 4 API-check
groups.
The anchored, ASCII-case-insensitive and stream collections are not
ported (features absent here). Run with `nimble test`.
