## Tests for ahocorasick, porting the exact search tables from the Rust
## aho-corasick crate's `src/tests.rs` (aho-corasick 1.1.5).
##
## Collections exercised (unanchored, ASCII-case-sensitive, in-memory):
## - `findAll` (non-overlapping) on `mkStandard`:
##   BASICS + NON_OVERLAPPING + STANDARD + REGRESSION
##   (the crate's AC_STANDARD_NON_OVERLAPPING).
## - `findOverlapping` on `mkStandard`:
##   BASICS + OVERLAPPING + REGRESSION (AC_STANDARD_OVERLAPPING).
## - `findAll` on `mkLeftmostFirst`:
##   BASICS + NON_OVERLAPPING + LEFTMOST + LEFTMOST_FIRST + REGRESSION
##   (AC_LEFTMOST_FIRST).
## - `findAll` on `mkLeftmostLongest`:
##   BASICS + NON_OVERLAPPING + LEFTMOST + LEFTMOST_LONGEST + REGRESSION
##   (AC_LEFTMOST_LONGEST).
##
## Not ported (features the Nimony port does not provide): the anchored
## collections, ASCII case insensitivity, and stream searching.
import std/[syncio, assertions]
import ahocorasick

# A single search test: patterns, haystack, and the expected matches as a
# flat [patternIdx, start, endPos, ...] triple list (the crate stores
# `(usize, usize, usize)` triples).
type
  ST = object
    pats: seq[string]
    hay: string
    want: seq[int]

proc t(pats: seq[string]; hay: string; want: seq[int]): ST =
  ST(pats: pats, hay: hay, want: want)

proc triples(ms: seq[int]): string =
  ## Render a flat triple list for assertion messages.
  result = ""
  var i = 0
  while i + 2 < ms.len:
    if i > 0:
      result.add(", ")
    result.add("(" & $ms[i] & ", " & $ms[i + 1] & ", " & $ms[i + 2] & ")")
    inc i, 3

# ---------------------------------------------------------------------------
# The crate's test groups (src/tests.rs), transcribed verbatim.
# ---------------------------------------------------------------------------

let basics = @[
  t(@[], "", @[]),
  t(@[""], "a", @[0, 0, 0, 0, 1, 1]),
  t(@["a"], "", @[]),
  t(@["a"], "a", @[0, 0, 1]),
  t(@["a"], "aa", @[0, 0, 1, 0, 1, 2]),
  t(@["a"], "aaa", @[0, 0, 1, 0, 1, 2, 0, 2, 3]),
  t(@["a"], "aba", @[0, 0, 1, 0, 2, 3]),
  t(@["a"], "bba", @[0, 2, 3]),
  t(@["a"], "bbb", @[]),
  t(@["a"], "bababbbba", @[0, 1, 2, 0, 3, 4, 0, 8, 9]),
  t(@["aa"], "", @[]),
  t(@["aa"], "aa", @[0, 0, 2]),
  t(@["aa"], "aabbaa", @[0, 0, 2, 0, 4, 6]),
  t(@["aa"], "abbab", @[]),
  t(@["aa"], "abbabaa", @[0, 5, 7]),
  t(@["abc"], "abc", @[0, 0, 3]),
  t(@["abc"], "zazabzabcz", @[0, 6, 9]),
  t(@["abc"], "zazabczabcz", @[0, 3, 6, 0, 7, 10]),
  t(@["a", "b"], "", @[]),
  t(@["a", "b"], "z", @[]),
  t(@["a", "b"], "b", @[1, 0, 1]),
  t(@["a", "b"], "a", @[0, 0, 1]),
  t(@["a", "b"], "abba", @[0, 0, 1, 1, 1, 2, 1, 2, 3, 0, 3, 4]),
  t(@["b", "a"], "abba", @[1, 0, 1, 0, 1, 2, 0, 2, 3, 1, 3, 4]),
  t(@["abc", "bc"], "xbc", @[1, 1, 3]),
  t(@["foo", "bar"], "", @[]),
  t(@["foo", "bar"], "foobar", @[0, 0, 3, 1, 3, 6]),
  t(@["foo", "bar"], "barfoo", @[1, 0, 3, 0, 3, 6]),
  t(@["foo", "bar"], "foofoo", @[0, 0, 3, 0, 3, 6]),
  t(@["foo", "bar"], "barbar", @[1, 0, 3, 1, 3, 6]),
  t(@["foo", "bar"], "bafofoo", @[0, 4, 7]),
  t(@["bar", "foo"], "bafofoo", @[1, 4, 7]),
  t(@["foo", "bar"], "fobabar", @[1, 4, 7]),
  t(@["bar", "foo"], "fobabar", @[0, 4, 7]),
  t(@[""], "", @[0, 0, 0]),
  t(@[""], "a", @[0, 0, 0, 0, 1, 1]),
  t(@[""], "abc", @[0, 0, 0, 0, 1, 1, 0, 2, 2, 0, 3, 3]),
  t(@["yabcdef", "abcdezghi"], "yabcdefghi", @[0, 0, 7]),
  t(@["yabcdef", "abcdezghi"], "yabcdezghi", @[1, 1, 10]),
  t(@["yabcdef", "bcdeyabc", "abcdezghi"], "yabcdezghi", @[2, 1, 10]),
]

let nonOverlapping = @[
  t(@["abcd", "bcd", "cd"], "abcd", @[0, 0, 4]),
  t(@["bcd", "cd", "abcd"], "abcd", @[2, 0, 4]),
  t(@["abc", "bc"], "zazabcz", @[0, 3, 6]),
  t(@["ab", "ba"], "abababa", @[0, 0, 2, 0, 2, 4, 0, 4, 6]),
  t(@["foo", "foo"], "foobarfoo", @[0, 0, 3, 0, 6, 9]),
  t(@["", ""], "", @[0, 0, 0]),
  t(@["", ""], "a", @[0, 0, 0, 0, 1, 1]),
]

let standard = @[
  t(@["ab", "abcd"], "abcd", @[0, 0, 2]),
  t(@["abcd", "ab"], "abcd", @[1, 0, 2]),
  t(@["abcd", "ab", "abc"], "abcd", @[1, 0, 2]),
  t(@["abcd", "abc", "ab"], "abcd", @[2, 0, 2]),
  t(@["a", ""], "a", @[1, 0, 0, 1, 1, 1]),
  t(@["abcd", "bcd", "cd", "b"], "abcd", @[3, 1, 2, 2, 2, 4]),
  t(@["", "a"], "a", @[0, 0, 0, 0, 1, 1]),
  t(@["", "a"], "aa", @[0, 0, 0, 0, 1, 1, 0, 2, 2]),
  t(@["", "a", ""], "a", @[0, 0, 0, 0, 1, 1]),
  t(@["a", "", ""], "a", @[1, 0, 0, 1, 1, 1]),
  t(@["", "", "a"], "a", @[0, 0, 0, 0, 1, 1]),
]

let overlapping = @[
  t(@["abcd", "bcd", "cd", "b"], "abcd",
    @[3, 1, 2, 0, 0, 4, 1, 1, 4, 2, 2, 4]),
  t(@["bcd", "cd", "b", "abcd"], "abcd",
    @[2, 1, 2, 3, 0, 4, 0, 1, 4, 1, 2, 4]),
  t(@["abcd", "bcd", "cd"], "abcd", @[0, 0, 4, 1, 1, 4, 2, 2, 4]),
  t(@["bcd", "abcd", "cd"], "abcd", @[1, 0, 4, 0, 1, 4, 2, 2, 4]),
  t(@["bcd", "cd", "abcd"], "abcd", @[2, 0, 4, 0, 1, 4, 1, 2, 4]),
  t(@["abc", "bc"], "zazabcz", @[0, 3, 6, 1, 4, 6]),
  t(@["ab", "ba"], "abababa",
    @[0, 0, 2, 1, 1, 3, 0, 2, 4, 1, 3, 5, 0, 4, 6, 1, 5, 7]),
  t(@["foo", "foo"], "foobarfoo", @[0, 0, 3, 1, 0, 3, 0, 6, 9, 1, 6, 9]),
  t(@["", ""], "", @[0, 0, 0, 1, 0, 0]),
  t(@["", ""], "a", @[0, 0, 0, 1, 0, 0, 0, 1, 1, 1, 1, 1]),
  t(@["", "a"], "a", @[0, 0, 0, 1, 0, 1, 0, 1, 1]),
  t(@["", "a", ""], "a",
    @[0, 0, 0, 2, 0, 0, 1, 0, 1, 0, 1, 1, 2, 1, 1]),
  t(@["a", "", ""], "a",
    @[1, 0, 0, 2, 0, 0, 0, 0, 1, 1, 1, 1, 2, 1, 1]),
  t(@["", "", "a"], "a",
    @[0, 0, 0, 1, 0, 0, 2, 0, 1, 0, 1, 1, 1, 1, 1]),
  t(@["foo", "foofoo"], "foofoo", @[0, 0, 3, 1, 0, 6, 0, 3, 6]),
]

let leftmost = @[
  t(@["ab", "ab"], "abcd", @[0, 0, 2]),
  t(@["a", ""], "a", @[0, 0, 1]),
  t(@["a", ""], "ab", @[0, 0, 1, 1, 2, 2]),
  t(@["", ""], "a", @[0, 0, 0, 0, 1, 1]),
  t(@["a", "ab"], "aa", @[0, 0, 1, 0, 1, 2]),
  t(@["ab", "a"], "aa", @[1, 0, 1, 1, 1, 2]),
  t(@["ab", "a"], "xayabbbz", @[1, 1, 2, 0, 3, 5]),
  t(@["abcd", "bce", "b"], "abce", @[1, 1, 4]),
  t(@["abcd", "ce", "bc"], "abce", @[2, 1, 3]),
  t(@["abcd", "bce", "ce", "b"], "abce", @[1, 1, 4]),
  t(@["abcd", "bce", "cz", "bc"], "abcz", @[3, 1, 3]),
  t(@["bce", "cz", "bc"], "bcz", @[2, 0, 2]),
  t(@["abc", "bd", "ab"], "abd", @[2, 0, 2]),
  t(@["abcdefghi", "hz", "abcdefgh"], "abcdefghz", @[2, 0, 8]),
  t(@["abcdefghi", "cde", "hz", "abcdefgh"], "abcdefghz", @[3, 0, 8]),
  t(@["abcdefghi", "hz", "abcdefgh", "a"], "abcdefghz", @[2, 0, 8]),
  t(@["b", "abcdefghi", "hz", "abcdefgh"], "abcdefghz", @[3, 0, 8]),
  t(@["h", "abcdefghi", "hz", "abcdefgh"], "abcdefghz", @[3, 0, 8]),
  t(@["z", "abcdefghi", "hz", "abcdefgh"], "abcdefghz", @[3, 0, 8, 0, 8, 9]),
]

let leftmostFirst = @[
  t(@["ab", "abcd"], "abcd", @[0, 0, 2]),
  t(@["", "a"], "a", @[0, 0, 0, 0, 1, 1]),
  t(@["", "a", ""], "a", @[0, 0, 0, 0, 1, 1]),
  t(@["a", "", ""], "a", @[0, 0, 1]),
  t(@["", "", "a"], "a", @[0, 0, 0, 0, 1, 1]),
  t(@["a", ""], "a", @[0, 0, 1]),
  t(@["a", ""], "ab", @[0, 0, 1, 1, 2, 2]),
  t(@["abcd", "ab"], "abcd", @[0, 0, 4]),
  t(@["ab", "ab"], "abcd", @[0, 0, 2]),
  t(@["a", "ab"], "xayabbbz", @[0, 1, 2, 0, 3, 4]),
  t(@["abcdefg", "bcde", "bcdef"], "abcdef", @[1, 1, 5]),
  t(@["abcdefg", "bcdef", "bcde"], "abcdef", @[1, 1, 6]),
  t(@["abcd", "b", "bce"], "abce", @[1, 1, 2]),
  t(@["abcd", "b", "bce", "ce"], "abce", @[1, 1, 2, 3, 2, 4]),
  t(@["a", "abcdefghi", "hz", "abcdefgh"], "abcdefghz", @[0, 0, 1, 2, 7, 9]),
  t(@["a", "abab"], "abab", @[0, 0, 1, 0, 2, 3]),
  t(@["amwix", "samwise", "sam"], "Zsamwix", @[2, 1, 4]),
]

let leftmostLongest = @[
  t(@["ab", "abcd"], "abcd", @[1, 0, 4]),
  t(@["abcd", "bcd", "cd", "b"], "abcd", @[0, 0, 4]),
  t(@["", "a"], "a", @[1, 0, 1]),
  t(@["", "a", ""], "a", @[1, 0, 1]),
  t(@["a", "", ""], "a", @[0, 0, 1]),
  t(@["", "", "a"], "a", @[2, 0, 1]),
  t(@["", "a"], "ab", @[1, 0, 1, 0, 2, 2]),
  t(@["", "a"], "aa", @[1, 0, 1, 1, 1, 2]),
  t(@["a", "ab"], "a", @[0, 0, 1]),
  t(@["a", "ab"], "ab", @[1, 0, 2]),
  t(@["ab", "a"], "a", @[1, 0, 1]),
  t(@["ab", "a"], "ab", @[0, 0, 2]),
  t(@["abcdefg", "bcde", "bcdef"], "abcdef", @[2, 1, 6]),
  t(@["abcdefg", "bcdef", "bcde"], "abcdef", @[1, 1, 6]),
  t(@["abcd", "b", "bce"], "abce", @[2, 1, 4]),
  t(@["a", "abcdefghi", "hz", "abcdefgh"], "abcdefghz", @[3, 0, 8]),
  t(@["a", "abab"], "abab", @[1, 0, 4]),
  t(@["abcd", "b", "ce"], "abce", @[1, 1, 2, 2, 2, 4]),
  t(@["a", "ab"], "xayabbbz", @[0, 1, 2, 1, 3, 5]),
]

let regression = @[
  t(@["inf", "ind"], "infind", @[0, 0, 3, 1, 3, 6]),
  t(@["ind", "inf"], "infind", @[1, 0, 3, 0, 3, 6]),
  t(@["libcore/", "libstd/"], "libcore/char/methods.rs", @[0, 0, 8]),
  t(@["libstd/", "libcore/"], "libcore/char/methods.rs", @[1, 0, 8]),
  t(@["\x00\x00\x01", "\x00\x00\x00"], "\x00\x00\x00", @[1, 0, 3]),
  t(@["\x00\x00\x00", "\x00\x00\x01"], "\x00\x00\x00", @[0, 0, 3]),
]

# ---------------------------------------------------------------------------
# Runners
# ---------------------------------------------------------------------------

proc checkFindAll(ts: seq[ST]; kind: MatchKind; label: string): int =
  ## Run every test through `findAll` on an automaton of `kind`; returns the
  ## number of tests checked.
  var n = 0
  for i in 0 ..< ts.len:
    let ac = initAhoCorasick(ts[i].pats, kind)
    var got: seq[int] = @[]
    for m in findAll(ac, ts[i].hay):
      got.add(m.patternIdx)
      got.add(m.start)
      got.add(m.endPos)
    inc n
    assert got == ts[i].want,
      label & " test #" & $i & " patterns " & $ts[i].pats &
      " haystack " & $ts[i].hay & ": got " & triples(got) &
      " want " & triples(ts[i].want)
  result = n

proc checkOverlapping(ts: seq[ST]): int =
  ## Run every test through `findOverlapping` on a `mkStandard` automaton.
  var n = 0
  for i in 0 ..< ts.len:
    let ac = initAhoCorasick(ts[i].pats, mkStandard)
    var got: seq[int] = @[]
    for m in findOverlapping(ac, ts[i].hay):
      got.add(m.patternIdx)
      got.add(m.start)
      got.add(m.endPos)
    inc n
    assert got == ts[i].want,
      "overlapping test #" & $i & " patterns " & $ts[i].pats &
      " haystack " & $ts[i].hay & ": got " & triples(got) &
      " want " & triples(ts[i].want)
  result = n

proc main =
  var total = 0

  # AC_STANDARD_NON_OVERLAPPING via findAll / mkStandard.
  total += checkFindAll(basics, mkStandard, "standard/basics")
  total += checkFindAll(nonOverlapping, mkStandard, "standard/nonoverlapping")
  total += checkFindAll(standard, mkStandard, "standard/standard")
  total += checkFindAll(regression, mkStandard, "standard/regression")

  # AC_STANDARD_OVERLAPPING via findOverlapping / mkStandard.
  total += checkOverlapping(basics)
  total += checkOverlapping(overlapping)
  total += checkOverlapping(regression)

  # AC_LEFTMOST_FIRST via findAll / mkLeftmostFirst.
  total += checkFindAll(basics, mkLeftmostFirst, "leftmost-first/basics")
  total += checkFindAll(nonOverlapping, mkLeftmostFirst,
                        "leftmost-first/nonoverlapping")
  total += checkFindAll(leftmost, mkLeftmostFirst, "leftmost-first/leftmost")
  total += checkFindAll(leftmostFirst, mkLeftmostFirst,
                        "leftmost-first/leftmost-first")
  total += checkFindAll(regression, mkLeftmostFirst,
                        "leftmost-first/regression")

  # AC_LEFTMOST_LONGEST via findAll / mkLeftmostLongest.
  total += checkFindAll(basics, mkLeftmostLongest, "leftmost-longest/basics")
  total += checkFindAll(nonOverlapping, mkLeftmostLongest,
                        "leftmost-longest/nonoverlapping")
  total += checkFindAll(leftmost, mkLeftmostLongest,
                        "leftmost-longest/leftmost")
  total += checkFindAll(leftmostLongest, mkLeftmostLongest,
                        "leftmost-longest/leftmost-longest")
  total += checkFindAll(regression, mkLeftmostLongest,
                        "leftmost-longest/regression")

  # -- single-shot API ---------------------------------------------------
  let ac = initAhoCorasick(["foo", "bar"])
  inc total
  assert find(ac, "foobar") == initMatch(0, 0, 3)
  assert find(ac, "zzz") == noMatch()
  assert not find(ac, "zzz").valid
  assert isEmpty(noMatch())
  assert not isEmpty(find(ac, "foobar"))
  assert isMatch(ac, "zzzfoozzz")
  assert not isMatch(ac, "BARFOO") # matching is case-sensitive
  assert not isMatch(ac, "zzz")
  assert patternCount(ac) == 2
  assert patterns(ac, 0) == "foo"
  assert patterns(ac, 1) == "bar"
  assert $find(ac, "foobar") ==
    "Match(patternIdx: 0, start: 0, endPos: 3, valid: true)"
  assert initMatch(0, 0, 3) == initMatch(0, 0, 3)
  assert initMatch(0, 0, 3) != noMatch()

  # leftmost kinds via the explicit find procs and iterators
  let acf = initAhoCorasick(["abcd", "bce", "b"], mkLeftmostFirst)
  inc total
  assert findLeftmostFirst(acf, "abce") == initMatch(1, 1, 4)
  var ms: seq[Match] = @[]
  for m in findAllLeftmostFirst(acf, "abce"):
    ms.add(m)
  assert ms.len == 1 and ms[0] == initMatch(1, 1, 4)

  let acl = initAhoCorasick(["ab", "abcd"], mkLeftmostLongest)
  inc total
  assert findLeftmostLongest(acl, "abcd") == initMatch(1, 0, 4)
  ms = @[]
  for m in findAllLeftmostLongest(acl, "abcd"):
    ms.add(m)
  assert ms.len == 1 and ms[0] == initMatch(1, 0, 4)

  # the forwarding alias yields the same non-overlapping matches
  let ac2 = initAhoCorasick(["ab", "ba"])
  inc total
  var viaAlias: seq[int] = @[]
  for m in iterMatches(ac2, "abababa"):
    viaAlias.add(m.patternIdx)
  assert viaAlias == @[0, 0, 0]

  echo "ahocorasick: all tests passed (" & $total & " search-table and " &
    "API assertions)"
  echo "counts: standard-nonoverlap=64 standard-overlapping=61 " &
    "leftmost-first=89 leftmost-longest=91"

main()
