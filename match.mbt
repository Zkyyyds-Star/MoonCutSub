///|
/// Basic CJK unified ideographs and extension A. Keep literal spaces inside
/// the line, but don't introduce a word separator at a Han-to-Han wrap.
fn is_han_letter(ch : Char) -> Bool {
  (ch >= '\u3400' && ch <= '\u4DBF') || (ch >= '\u4E00' && ch <= '\u9FFF')
}

///|
/// The comparison key intentionally preserves case, punctuation and script.
/// Common line wrapping differences should not flag a changed sentence.
fn match_key(text : String) -> String {
  let buf = StringBuilder()
  let mut gap = false
  let mut wrapped = false
  let mut prev_han = false
  for ch in text {
    match ch {
      ' ' | '\t' => gap = true
      '\n' | '\r' => {
        gap = true
        wrapped = true
      }
      _ => {
        let han = is_han_letter(ch)
        if gap && !buf.is_empty() && !(wrapped && prev_han && han) {
          buf.write_char(' ')
        }
        buf.write_char(ch)
        gap = false
        wrapped = false
        prev_han = han
      }
    }
  }
  buf.to_string()
}

///|
/// Use integer keys so replaying the same long caption does not copy or
/// rehash its text. Key assignment is private to one audit.
fn intern_track(
  track : Array[Cue],
  pool : Map[String, Int32],
) -> Array[Int32] raise InputError {
  let keys = []
  for i, cue in track {
    if cue.start_ms < 0 || cue.end_ms <= cue.start_ms {
      raise InvalidInput(
        i + 1,
        "cue must have a positive duration and a nonnegative start",
      )
    }
    let key = match_key(cue.text)
    if key.is_empty() {
      raise InvalidInput(i + 1, "empty subtitle text")
    }
    keys.push(pool.get_or_init(key, () => pool.length()))
  }
  keys
}

///|
priv struct Slot {
  start : Int32
  end : Int32
  word : Int32
}

///|
/// Retain concrete evidence for review without materializing an unbounded
/// Cartesian product of possible pairs. All counts are exact.
priv struct Choices {
  count : Int32
  sample : Array[Int32]
}

///|
fn choices(items : Array[Int32]) -> Choices {
  { count: items.length(), sample: items[:items.length().min(8)].to_owned(), }
}

///|
priv struct Pairing {
  left : Array[Int32]
  right : Array[Int32]
}

///|
fn Pairing::bind(self : Pairing, i : Int32, j : Int32) -> Unit {
  self.left[i] = j
  self.right[j] = i
}

///|
/// Group singleton evidence on both sides. A duplicate cue number or
/// simultaneous duplicate caption must never be an arbitrary tie breaker.
fn[K : Hash + Eq] buckets(
  slots : Array[Slot],
  partner : Array[Int32],
  key : (Slot) -> K,
  free~ : (Int32) -> Bool,
) -> Map[K, Array[Int32]] {
  let index : Map[K, Array[Int32]] = Map([])
  for i, slot in slots {
    if partner[i] < 0 && free(i) {
      index.get_or_init(key(slot), () => []).push(i)
    }
  }
  index
}

///|
fn anchor_exact(
  expected : Array[Slot],
  actual : Array[Slot],
  pairs : Pairing,
) -> Unit {
  let key = (s : Slot) => (s.start, s.end, s.word)
  let left = buckets(expected, pairs.left, key, free=_ => true)
  let right = buckets(actual, pairs.right, key, free=_ => true)
  for k, bucket in left {
    if bucket.length() == 1 && right.get(k) is Some([j]) {
      pairs.bind(bucket[0], j)
    }
  }
}

///|
/// A ripple edit can move a whole run across neighbouring cue boundaries.
/// Accept a common translation only when it explains the entire remaining
/// track in order, with at least two distinct texts as evidence. Reject
/// indistinguishable duplicates rather than relying on their file order.
fn anchor_translation(
  left : Array[Slot],
  right : Array[Slot],
  pairs : Pairing,
) -> Unit {
  if left.length() != right.length() {
    return
  }
  fn order(slots : Array[Slot], partners : Array[Int32]) -> Array[Int32] {
    let keys = []
    for i, s in slots {
      if partners[i] < 0 {
        keys.push((s.start, s.end, s.word, i))
      }
    }
    keys.sort()
    keys.map(k => k.3)
  }
  let a = order(left, pairs.left)
  if a.length() < 2 {
    return
  }
  let b = order(right, pairs.right)
  let first = left[a[0]]
  let delta = right[b[0]].start - first.start
  let mut distinct = false
  for k, i in a {
    let x = left[i]
    let y = right[b[k]]
    if x.word != y.word || y.start - x.start != delta || y.end - x.end != delta {
      return
    }
    if k > 0 {
      let prev = left[a[k - 1]]
      if prev.start == x.start && prev.end == x.end && prev.word == x.word {
        return
      }
    }
    if x.word != first.word {
      distinct = true
    }
  }
  if distinct {
    for k, i in a {
      pairs.bind(i, b[k])
    }
  }
}

///|
/// Binary search over (timestamp, input index) pairs.
fn start_bound(starts : Array[(Int32, Int32)], t : Int32) -> Int32 {
  let mut lo = 0
  let mut hi = starts.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    if starts[mid].0 < t {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  lo
}

///|
/// For [a,b) the neighbours comprise intervals alive at a and those
/// starting strictly after a but before b. The latter form a sorted slice.
/// Only eight sample indexes are copied, even for fully overlapping tracks.
fn overlaps(
  left : Array[Slot],
  right : Array[Slot],
  paired_left : Array[Int32],
  paired_right : Array[Int32],
) -> Array[Choices] {
  let queries = []
  let starts = []
  let ends = []
  for i, s in left {
    if paired_left[i] < 0 {
      queries.push((s.start, i))
    }
  }
  for j, s in right {
    if paired_right[j] < 0 {
      starts.push((s.start, j))
      ends.push((s.end, j))
    }
  }
  starts.sort()
  ends.sort()
  queries.sort()
  let result : Array[Choices] = Array::makei(left.length(), _ => choices([]))
  let active = ProjectionActive::new(right.length())
  let mut entering = 0
  let mut leaving = 0
  for (time, i) in queries {
    while entering < starts.length() && starts[entering].0 <= time {
      active.add(starts[entering].1)
      entering += 1
    }
    while leaving < ends.length() && ends[leaving].0 <= time {
      active.remove(ends[leaving].1)
      leaving += 1
    }
    let stop = start_bound(starts, left[i].end)
    let sample = active.live[:active.live.length().min(8)].to_owned()
    for k in entering..<stop {
      if sample.length() == 8 {
        break
      }
      sample.push(starts[k].1)
    }
    sample.sort()
    result[i] = { count: active.live.length() + (stop - entering), sample, }
  }
  result
}

///|
/// Seek a displaced cue only when both sides are free of competing timing
/// evidence. A split or merge is for a reviewer, not a text-only guess.
fn pair_displaced(
  left : Array[Slot],
  right : Array[Slot],
  pairs : Pairing,
  forward : Array[Choices],
  back : Array[Choices],
) -> Unit {
  let key = (s : Slot) => s.word
  let a = buckets(left, pairs.left, key, free=i => forward[i].count == 0)
  let b = buckets(right, pairs.right, key, free=j => back[j].count == 0)
  for word, origins in a {
    guard b.get(word) is Some(exports) else { continue }
    if origins.length() == 1 && exports.length() == 1 {
      pairs.bind(origins[0], exports[0])
    } else {
      for i in origins {
        forward[i] = choices(exports)
      }
      for j in exports {
        back[j] = choices(origins)
      }
    }
  }
}

///|
fn align(
  left : Array[Slot],
  right : Array[Slot],
) -> (Pairing, Array[Choices], Array[Choices]) {
  let pairs = {
    left: Array::make(left.length(), -1),
    right: Array::make(right.length(), -1),
  }
  anchor_exact(left, right, pairs)
  anchor_translation(left, right, pairs)
  let forward = overlaps(left, right, pairs.left, pairs.right)
  let back = overlaps(right, left, pairs.right, pairs.left)
  for i, options in forward {
    if options.count == 1 {
      let j = options.sample[0]
      if back[j].count == 1 {
        pairs.bind(i, j)
      }
    }
  }
  pair_displaced(left, right, pairs, forward, back)
  (pairs, forward, back)
}
