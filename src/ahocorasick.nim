## ahocorasick — a port of the Rust `aho-corasick` crate to Nimony.
##
## A classical Aho-Corasick automaton: a prefix trie of the patterns plus
## BFS-computed failure links with flattened output lists (the textbook NFA
## formulation). The crate's DFA / packed (Teddy) / prefilter acceleration
## layers are NOT ported — only the classical NFA semantics, which are
## byte-for-byte identical in reported matches.
##
## Match semantics (mirroring the crate's `MatchKind`):
## - `mkStandard` — "leftmost-shortest": report the match ending earliest.
## - `mkLeftmostFirst` — trie patterns that would extend past an earlier
##   pattern's match state are pruned at build (the crate's exact rule);
##   among matches at the same start, the pattern that appeared first wins.
## - `mkLeftmostLongest` — among matches at the same start, the longest
##   wins. Both leftmost kinds use a trie-first walk (never restarting a
##   match after one is found at a start position).
##
## API mirrors the crate: `initAhoCorasick`, `Match`, `find`,
## `findOverlapping` (iterator), `findAll` (non-overlapping iterator),
## `findLeftmostFirst` / `findLeftmostLongest` (+ iterators), `isMatch`,
## `patterns`, `patternCount`. No exceptions anywhere.

type
  MatchKind* {.pure.} = enum
    ## The crate's `MatchKind`.
    mkStandard = "Standard"         ## Leftmost-shortest (the crate default).
    mkLeftmostFirst = "LeftmostFirst"   ## Leftmost, first pattern wins.
    mkLeftmostLongest = "LeftmostLongest" ## Leftmost, longest match wins.

  Match* = object
    ## A single match: pattern index plus a half-open `[start, endPos)` span
    ## into the haystack (the crate's `Match`). `valid` distinguishes a real
    ## match from the "no match" sentinel (`initMatch`); the crate uses
    ## `Option<Match>`.
    patternIdx*: int
    start*: int
    endPos*: int     ## `end` is a Nim keyword; the crate's `end()` is `endPos`.
    valid*: bool

  AcEdge = object
    b: char
    next: int

  AcNode = object
    edges: seq[AcEdge] ## Trie (goto) transitions; sparse, in insert order.
    fail: int           ## Failure link (0 for the root / leftmost builds).
    outs: seq[int]      ## Patterns ending here, in report order.

  AhoCorasick* = object
    ## The automaton: build once with `initAhoCorasick`, search many times.
    kind*: MatchKind
    pats: seq[string]
    nodes: seq[AcNode]

func initMatch*(patternIdx, start, endPos: int): Match {.inline.} =
  ## A valid match (the crate's `Match::new`).
  Match(patternIdx: patternIdx, start: start, endPos: endPos, valid: true)

func noMatch*(): Match {.inline.} =
  ## The "no match" sentinel (the crate's `None`).
  Match(patternIdx: 0, start: 0, endPos: 0, valid: false)

func `$`*(m: Match): string =
  result = "Match(patternIdx: " & $m.patternIdx & ", start: " & $m.start &
    ", endPos: " & $m.endPos & ", valid: " & $m.valid & ")"

func `==`*(a, b: Match): bool =
  result = a.valid == b.valid and a.patternIdx == b.patternIdx and
    a.start == b.start and a.endPos == b.endPos

func isEmpty*(m: Match): bool =
  ## True when the match spans zero bytes (the crate's `Match::is_empty`).
  result = m.start == m.endPos

# ---------------------------------------------------------------------------
# Construction (trie + BFS failure links; port of the crate's NFA builder)
# ---------------------------------------------------------------------------

func edgeFrom(n: AcNode; b: char): int =
  ## The trie transition of state `n` on `b`, or -1 when absent.
  result = -1
  var i = 0
  while i < n.edges.len:
    if n.edges[i].b == b:
      return n.edges[i].next
    inc i

proc followOrCreate(nodes: var seq[AcNode]; sid: int; b: char): int =
  ## Follow the trie edge from `sid` on `b`, creating the state if absent
  ## (the crate's trie builder loop).
  let t = edgeFrom(nodes[sid], b)
  if t >= 0:
    return t
  nodes.add(AcNode(edges: newSeq[AcEdge](), outs: newSeq[int](), fail: 0))
  let fresh = nodes.len - 1
  nodes[sid].edges.add(AcEdge(b: b, next: fresh))
  result = fresh

proc initAhoCorasick*(patterns: openArray[string];
                      kind: MatchKind = mkStandard): AhoCorasick =
  ## Build an automaton over `patterns` (the crate's `AhoCorasick::new` /
  ## `AhoCorasickBuilder::match_kind(..).build`). Empty patterns are allowed
  ## and match at every position; duplicate patterns share a final state and
  ## are reported in pattern order.
  result = AhoCorasick()
  result.kind = kind
  for i in 0 ..< patterns.len:
    result.pats.add(patterns[i])
  result.nodes = newSeq[AcNode](1) # node 0 is the start (root) state
  result.nodes[0].edges = newSeq[AcEdge]()
  result.nodes[0].outs = newSeq[int]()

  # Trie build. Under leftmost-first, a pattern whose walk passes through an
  # existing match state (root included) is skipped entirely — the crate's
  # pruning rule, which encodes the "first pattern wins" preference.
  for pid in 0 ..< patterns.len:
    let pat = result.pats[pid]
    var prev = 0
    var skip = false
    for i in 0 ..< pat.len:
      if kind == mkLeftmostFirst and result.nodes[prev].outs.len > 0:
        skip = true
        break
      prev = followOrCreate(result.nodes, prev, pat[i])
    if not skip:
      result.nodes[prev].outs.add(pid)

  if kind == mkStandard:
    # BFS failure links + flattened outputs (the crate's
    # `fill_failure_transitions`). Depth-1 states fail to the root and
    # inherit the root's outputs (the empty patterns) directly; every
    # deeper state inherits its failure target's already-flattened list,
    # which transitively includes the root's. Output order is the state's
    # own matches first, then the failure target's — exactly the crate's
    # `copy_matches` order.
    var queue: seq[int] = @[]
    var qh = 0
    var i = 0
    while i < result.nodes[0].edges.len:
      let v = result.nodes[0].edges[i].next
      result.nodes[v].fail = 0
      var k = 0
      while k < result.nodes[0].outs.len:
        result.nodes[v].outs.add(result.nodes[0].outs[k])
        inc k
      queue.add(v)
      inc i
    while qh < queue.len:
      let u = queue[qh]
      inc qh
      var li = 0
      while li < result.nodes[u].edges.len:
        let e = result.nodes[u].edges[li]
        inc li
        let v = e.next
        var f = result.nodes[u].fail
        while f != 0 and edgeFrom(result.nodes[f], e.b) < 0:
          f = result.nodes[f].fail
        let t = edgeFrom(result.nodes[f], e.b)
        if t >= 0:
          result.nodes[v].fail = t
        else:
          result.nodes[v].fail = 0
        # Flatten outputs: the state's own matches come first (added during
        # trie build), then the failure target's already-flattened list.
        let fv = result.nodes[v].fail
        var k = 0
        while k < result.nodes[fv].outs.len:
          result.nodes[v].outs.add(result.nodes[fv].outs[k])
          inc k
        queue.add(v)

func patterns*(ac: AhoCorasick; i: int): string =
  ## The `i`-th pattern the automaton was built with (the crate's
  ## `pattern`), including any pattern leftmost-first build pruned.
  result = ac.pats[i]

func patternCount*(ac: AhoCorasick): int =
  ## Number of patterns (the crate's `patterns_len`).
  result = ac.pats.len

# ---------------------------------------------------------------------------
# Search
# ---------------------------------------------------------------------------

func acNext(ac: AhoCorasick; sid: int; b: char): int =
  ## Classical NFA step: trie edge, else follow failure links; the root
  ## loops on unknown bytes (the crate's `next_state`, unanchored).
  var s = sid
  while true:
    let t = edgeFrom(ac.nodes[s], b)
    if t >= 0:
      return t
    if s == 0:
      return 0
    s = ac.nodes[s].fail

func standardFind(ac: AhoCorasick; haystack: string; at: int): Match =
  ## Standard ("leftmost-shortest") search from offset `at`: the match
  ## ending earliest, first out entry on ties (the crate's earliest walk).
  if at > haystack.len:
    return noMatch()
  if ac.nodes[0].outs.len > 0:
    return initMatch(ac.nodes[0].outs[0], at, at)
  var sid = 0
  var i = at
  while i < haystack.len:
    sid = acNext(ac, sid, haystack[i])
    if ac.nodes[sid].outs.len > 0:
      let pid = ac.nodes[sid].outs[0]
      return initMatch(pid, i + 1 - ac.pats[pid].len, i + 1)
    inc i
  result = noMatch()

func leftmostFind(ac: AhoCorasick; haystack: string; at: int): Match =
  ## Leftmost-first / leftmost-longest search from offset `at`: a trie-first
  ## walk at each successive start position; the last match state entered on
  ## the walk wins (identical results to the crate's failure-link walk — the
  ## trie was pruned at build for leftmost-first so nothing extends past an
  ## earlier pattern's match).
  if at > haystack.len:
    return noMatch()
  var start = at
  while start <= haystack.len:
    var mat = noMatch()
    if ac.nodes[0].outs.len > 0:
      mat = initMatch(ac.nodes[0].outs[0], start, start)
    var sid = 0
    var j = start
    while j < haystack.len:
      let t = edgeFrom(ac.nodes[sid], haystack[j])
      if t < 0:
        break
      sid = t
      inc j
      if ac.nodes[sid].outs.len > 0:
        mat = initMatch(ac.nodes[sid].outs[0], start, j)
    if mat.valid:
      return mat
    inc start
  result = noMatch()

func searchFrom(ac: AhoCorasick; haystack: string; at: int): Match =
  ## One search from `at`, dispatched on the automaton's match kind.
  result = noMatch()
  if ac.kind == mkStandard:
    result = standardFind(ac, haystack, at)
  else:
    result = leftmostFind(ac, haystack, at)

func find*(ac: AhoCorasick; haystack: string): Match =
  ## The first match in `haystack` (the crate's `find`), using the
  ## automaton's match semantics. `valid == false` when there is no match.
  result = searchFrom(ac, haystack, 0)

func findLeftmostFirst*(ac: AhoCorasick; haystack: string): Match =
  ## First match under leftmost-first semantics, regardless of how the
  ## automaton was built (walks the trie of whatever was built — build with
  ## `mkLeftmostFirst` for crate-identical results).
  result = leftmostFind(ac, haystack, 0)

func findLeftmostLongest*(ac: AhoCorasick; haystack: string): Match =
  ## First match under leftmost-longest semantics (the crate's
  ## `MatchKind::LeftmostLongest` walk).
  result = leftmostFind(ac, haystack, 0)

func isMatch*(ac: AhoCorasick; haystack: string): bool =
  ## True when `haystack` contains any match (the crate's `is_match`).
  result = find(ac, haystack).valid

# ---------------------------------------------------------------------------
# Iterators (port of the crate's FindIter / FindOverlappingIter)
# ---------------------------------------------------------------------------

iterator findAll*(ac: AhoCorasick; haystack: string): Match =
  ## Non-overlapping matches, the crate's `find_iter`: search from the end
  ## of the last match. Empty matches never overlap a prior match's end
  ## and always advance the scan, exactly like the crate's
  ## `handle_overlapping_empty_match`.
  var at = 0
  var lastEnd = -1
  while true:
    var m = searchFrom(ac, haystack, at)
    if not m.valid:
      break
    if m.start == m.endPos and m.endPos == lastEnd:
      at = at + 1
      m = searchFrom(ac, haystack, at)
      if not m.valid:
        break
    yield m
    at = m.endPos
    lastEnd = m.endPos

iterator findAllLeftmostFirst*(ac: AhoCorasick; haystack: string): Match =
  ## `findAll` under leftmost-first semantics (build with `mkLeftmostFirst`).
  var at = 0
  var lastEnd = -1
  while true:
    var m = leftmostFind(ac, haystack, at)
    if not m.valid:
      break
    if m.start == m.endPos and m.endPos == lastEnd:
      at = at + 1
      m = leftmostFind(ac, haystack, at)
      if not m.valid:
        break
    yield m
    at = m.endPos
    lastEnd = m.endPos

iterator findAllLeftmostLongest*(ac: AhoCorasick; haystack: string): Match =
  ## `findAll` under leftmost-longest semantics (build with
  ## `mkLeftmostLongest`).
  var at = 0
  var lastEnd = -1
  while true:
    var m = leftmostFind(ac, haystack, at)
    if not m.valid:
      break
    if m.start == m.endPos and m.endPos == lastEnd:
      at = at + 1
      m = leftmostFind(ac, haystack, at)
      if not m.valid:
        break
    yield m
    at = m.endPos
    lastEnd = m.endPos

iterator findOverlapping*(ac: AhoCorasick; haystack: string): Match =
  ## All matches, overlapping included, in report order (the crate's
  ## `find_overlapping_iter`): the start state's matches (empty patterns)
  ## first, then every match ending at each position, in state output
  ## order. Standard semantics only — the crate errors for leftmost kinds;
  ## build with `mkStandard`.
  var sid = 0
  var k = 0
  while k < ac.nodes[0].outs.len:
    let pid = ac.nodes[0].outs[k]
    yield initMatch(pid, 0, 0)
    inc k
  var i = 0
  while i < haystack.len:
    sid = acNext(ac, sid, haystack[i])
    var k2 = 0
    while k2 < ac.nodes[sid].outs.len:
      let pid = ac.nodes[sid].outs[k2]
      yield initMatch(pid, i + 1 - ac.pats[pid].len, i + 1)
      inc k2
    inc i

iterator iterMatches*(ac: AhoCorasick; haystack: string): Match =
  ## Alias of `findAll` kept for crate-name discoverability: yields the
  ## same non-overlapping matches.
  for m in findAll(ac, haystack):
    yield m
