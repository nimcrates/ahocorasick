# ahocorasick — Aho-Corasick multi-pattern search for Nimony

![CI](https://github.com/NimCrates/ahocorasick/actions/workflows/ci.yml/badge.svg)

A **Nimony** port of the Rust [`aho-corasick`](https://crates.io/crates/aho-corasick) crate. Built for **Nimony 6.0.0**
(commit `a02d1c5c4`, 2026-12-29). See [status.md](status.md) for what is ported and how it differs.

## Installation

```sh
nimble install https://github.com/NimCrates/ahocorasick
# or, inside an Atlas workspace
atlas use https://github.com/NimCrates/ahocorasick
```

Then add the package to Nimony's search path: `nimony c -p:"$(nimble path ahocorasick)" app.nim`
(repeat `-p:` for each dependency).

## Dependencies

None.

## Development

```sh
nimble typecheck   # nimony check
nimble test        # test suite
nimble doctest     # run the examples below
nimble docs        # HTML docs in docs/
```

A port of the Rust `aho-corasick` crate: a classical Aho-Corasick
automaton (prefix trie + BFS failure links + flattened output lists).
Build one automaton from a set of patterns, then search many haystacks
for all patterns at once.

## Import

Each example imports what it needs — typically
`import std/[syncio, assertions]` for `echo`/`assert` plus
`import ahocorasick`. Every ```nim block in this file is a complete,
runnable program; `nimble doctest` compiles and runs them all.

## API

| Symbol | Kind | Description |
|---|---|---|
| `MatchKind` | enum | `mkStandard` (leftmost-shortest), `mkLeftmostFirst`, `mkLeftmostLongest` |
| `initAhoCorasick(patterns: openArray[string]; kind = mkStandard): AhoCorasick` | proc | Build the automaton (the crate's `AhoCorasick::new`) |
| `Match` | object | One match: `patternIdx`, `start`, `endPos` (half-open span), `valid` |
| `initMatch(patternIdx, start, endPos: int): Match` | func | A valid match (the crate's `Match::new`) |
| `noMatch(): Match` | func | The "no match" sentinel (`valid == false`, the crate's `None`) |
| `find(ac; haystack): Match` | func | First match under the automaton's semantics |
| `findLeftmostFirst(ac; haystack): Match` | func | First match, leftmost-first semantics |
| `findLeftmostLongest(ac; haystack): Match` | func | First match, leftmost-longest semantics |
| `findAll(ac; haystack): Match` | iterator | Non-overlapping matches (the crate's `find_iter`) |
| `findOverlapping(ac; haystack): Match` | iterator | All matches, overlaps included (standard semantics only) |
| `isMatch(ac; haystack): bool` | func | True when the haystack contains any match |
| `patterns(ac; i): string` | func | The `i`-th pattern the automaton was built with |
| `patternCount(ac): int` | func | Number of patterns |
| `isEmpty(m: Match): bool` | func | True when the match spans zero bytes |
| `findAllLeftmostFirst` / `findAllLeftmostLongest` | iterator | `findAll` under the named semantics |
| `iterMatches(ac; haystack): Match` | iterator | Alias of `findAll` |

## Example 1 — non-overlapping search

```nim
import std/[syncio, assertions]
import ahocorasick

let ac = initAhoCorasick(["foo", "bar", "baz"])

var found: seq[string] = @[]
for m in findAll(ac, "foo and bar and baz"):
  echo "  pattern " & $m.patternIdx & " (" & patterns(ac, m.patternIdx) &
    ") at " & $m.start & ".." & $m.endPos
  found.add(patterns(ac, m.patternIdx))

assert found == @["foo", "bar", "baz"]
echo "example 1 OK"
```

## Example 2 — match semantics

```nim
import std/[syncio, assertions]
import ahocorasick

let hay = "abcd"

# Standard (leftmost-shortest): report the match ending earliest.
let std = initAhoCorasick(["ab", "abcd"], mkStandard)
assert find(std, hay) == initMatch(0, 0, 2)

# Leftmost-first: among matches starting at 0, "ab" is earlier in the
# pattern list, so it wins (the "abcd" pattern is pruned at build time).
let first = initAhoCorasick(["ab", "abcd"], mkLeftmostFirst)
assert find(first, hay) == initMatch(0, 0, 2)

# Leftmost-longest: among matches starting at 0, the longest wins.
let longest = initAhoCorasick(["ab", "abcd"], mkLeftmostLongest)
assert find(longest, hay) == initMatch(1, 0, 4)

# Standard semantics also prefers the earliest-ENDING match mid-walk:
# "b" ends at 2 before "abcd" ends at 4.
let early = initAhoCorasick(["abcd", "bcd", "cd", "b"], mkStandard)
assert find(early, "abcd") == initMatch(3, 1, 2)

echo "example 2 OK"
```

## Example 3 — overlapping matches and `isMatch`

```nim
import std/[syncio, assertions]
import ahocorasick

let ac = initAhoCorasick(["foo", "foofoo"])
assert isMatch(ac, "xfoofoo")

var os: seq[string] = @[]
for m in findOverlapping(ac, "foofoo"):
  os.add($m.patternIdx & ":" & $m.start & ".." & $m.endPos)

# All matches, in report order: "foo" at 0..3, "foofoo" at 0..6 (which
# contains it), then the trailing "foo" at 3..6.
assert os == @["0:0..3", "1:0..6", "0:3..6"]
echo "example 3 OK: " & $os.len & " overlapping matches"
```

## Notes

- Empty patterns are supported and match at every position, exactly like
  the crate (including duplicate patterns sharing a final state, reported
  in pattern order).
- `findOverlapping` is meaningful only on a `mkStandard` automaton (the
  crate panics for leftmost kinds; this port never raises anything — it
  simply does not define that combination's behavior).
- Match spans are half-open `[start, endPos)` byte offsets; `end` is a
  Nim keyword so the crate's `Match::end` is `endPos`.
- See [status.md](status.md) for the full deviation list (no DFA/packed
  acceleration layers, no anchored or case-insensitive searches).

## Credits and license

Ported from [`aho-corasick`](https://crates.io/crates/aho-corasick); credit for the design belongs to its authors. The Nim port is by Ghazali.
License: `Unlicense OR MIT`. See [LICENSE](LICENSE).
