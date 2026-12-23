///|
/// Normalize only wrapping whitespace. Do not try to infer whether
/// a wording change was intentional, or which words survived a cut.
fn classify(
  origin : Origin,
  actual : Actual,
  same_text : Bool,
  tolerance : Int32,
) -> (Verdict, String) {
  if origin.clipped {
    (Review, "clipped")
  } else if !same_text {
    (Review, "text_changed")
  } else if (actual.start_ms - origin.start_ms).abs() > tolerance ||
    (actual.end_ms - origin.end_ms).abs() > tolerance {
    (Shifted, "timing")
  } else if origin.start_ms != actual.start_ms || origin.end_ms != actual.end_ms {
    (Matched, "within_tolerance")
  } else {
    (Matched, "exact")
  }
}

///|
fn summarize(rows : Array[Finding]) -> Summary {
  let mut matched = 0
  let mut missing = 0
  let mut extra = 0
  let mut shifted = 0
  let mut review = 0
  for row in rows {
    match row.kind {
      Matched => matched += 1
      Missing => missing += 1
      Extra => extra += 1
      Shifted => shifted += 1
      Review => review += 1
    }
  }
  { matched, missing, extra, shifted, review, }
}

///|
fn actual_at(edited : Array[Cue], index : Int32) -> Actual {
  let cue = edited[index]
  { index, id: cue.id, start_ms: cue.start_ms, end_ms: cue.end_ms, }
}

///|
/// Compare the actual export to the **ordered** occurrences in the keep list.
/// Display IDs are evidence, never join keys. Each edited cue is used once.
/// The tolerance applies to each endpoint of an established same-text pair,
/// never to the decision to force a pair. No input arrays are changed.
///
/// Output contains all projected occurrences in playback order followed by
/// unpaired edited cues in file order. For ambiguous rows the candidate list
/// contains at most eight zero-based positions from the opposite side.
pub fn audit(
  source : Array[Cue],
  clips : Array[Clip],
  edited : Array[Cue],
  tolerance_ms~ : Int32 = 0,
) -> Report raise InputError {
  if tolerance_ms < 0 {
    raise InvalidInput(1, "tolerance must be nonnegative")
  }
  let pool = Map([])
  let source_keys = intern_track(source, pool)
  let actual_keys = intern_track(edited, pool)
  let expected = project(source, clips)
  let left : Array[Slot] = expected.map(e => {
    start: e.start_ms,
    end: e.end_ms,
    word: source_keys[e.source_index],
  })
  let right : Array[Slot] = Array::makei(edited.length(), i => {
    start: edited[i].start_ms,
    end: edited[i].end_ms,
    word: actual_keys[i],
  })
  let (pairs, forward, back) = align(left, right)
  let rows : Array[Finding] = []
  for i, e in expected {
    let origin : Origin = {
      source_index: e.source_index,
      source_id: source[e.source_index].id,
      clip_index: e.clip_index,
      clip_line: clips[e.clip_index].line,
      start_ms: e.start_ms,
      end_ms: e.end_ms,
      clipped: e.clipped,
    }
    let j = pairs.left[i]
    if j >= 0 {
      let actual = actual_at(edited, j)
      let (kind, reason) = classify(
        origin,
        actual,
        left[i].word == right[j].word,
        tolerance_ms,
      )
      rows.push({
        kind,
        reason,
        origin: Some(origin),
        actual: Some(actual),
        candidates: [],
        candidate_count: 0,
      })
    } else {
      let possible = forward[i]
      let (kind, reason) = if possible.count > 0 {
        (Review, "ambiguous")
      } else if e.clipped {
        (Review, "clipped_unmatched")
      } else {
        (Missing, "no_export")
      }
      rows.push({
        kind,
        reason,
        origin: Some(origin),
        actual: None,
        candidates: possible.sample,
        candidate_count: possible.count,
      })
    }
  }
  for j, i in pairs.right {
    if i < 0 {
      let possible = back[j]
      let (kind, reason) = if possible.count == 0 {
        (Extra, "no_source")
      } else {
        (Review, "ambiguous")
      }
      rows.push({
        kind,
        reason,
        origin: None,
        actual: Some(actual_at(edited, j)),
        candidates: possible.sample,
        candidate_count: possible.count,
      })
    }
  }
  { findings: rows, summary: summarize(rows), }
}
