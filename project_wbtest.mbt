///|
fn projection_cue(start : Int32, end : Int32) -> Cue {
  { id: 7, start_ms: start, end_ms: end, text: "caption", }
}

///|
fn projection_clip(line : Int32, start : Int32, end : Int32) -> Clip {
  { line, start_ms: start, end_ms: end, }
}

///|
fn projection_expected(
  source_index : Int32,
  clip_index : Int32,
  start_ms : Int32,
  end_ms : Int32,
  clipped : Bool,
) -> Expected {
  { source_index, clip_index, start_ms, end_ms, clipped, }
}

///|
test "project: cuts remove whole cues and flag partial text for review" {
  // Source order and display IDs deliberately do not give presentation order.
  let cues = [
    projection_cue(16000, 18000),
    projection_cue(11000, 12000),
    projection_cue(9000, 11000),
    projection_cue(13000, 16000),
  ]
  let clips = [projection_clip(2, 0, 10000), projection_clip(4, 15000, 25000)]
  assert_eq(project(cues, clips), [
    projection_expected(2, 0, 9000, 10000, true),
    projection_expected(3, 1, 10000, 11000, true),
    projection_expected(0, 1, 11000, 13000, false),
  ])
}

///|
test "project: replay order, duplicated clips, gaps and both cut edges" {
  let cues = [projection_cue(2, 12), projection_cue(10, 14)]
  let clips = [
    projection_clip(1, 10, 15),
    projection_clip(2, 0, 4),
    projection_clip(3, 10, 15),
  ]
  assert_eq(project(cues, clips), [
    projection_expected(0, 0, 0, 2, true),
    projection_expected(1, 0, 0, 4, false),
    projection_expected(0, 1, 7, 9, true),
    projection_expected(0, 2, 9, 11, true),
    projection_expected(1, 2, 9, 13, false),
  ])
}

///|
test "project: a touching endpoint does not create a caption" {
  let cues = [
    projection_cue(0, 5),
    projection_cue(6, 10),
    projection_cue(5, 6),
    projection_cue(4, 7),
  ]
  assert_eq(project(cues, [projection_clip(4, 5, 6)]), [
    projection_expected(2, 0, 0, 1, false),
    projection_expected(3, 0, 0, 1, true),
  ])
}

///|
test "project: adjacent clips split a cue, including across an unbroken source" {
  let clips = [projection_clip(1, 0, 3), projection_clip(2, 3, 5)]
  assert_eq(project([projection_cue(2, 4)], clips), [
    projection_expected(0, 0, 2, 3, true),
    projection_expected(0, 1, 3, 4, true),
  ])
}

///|
test "project: ties use end then input index and preserve inputs" {
  let cues = [
    projection_cue(7, 9),
    projection_cue(0, 5),
    projection_cue(3, 5),
    projection_cue(2, 8),
    projection_cue(1, 4),
  ]
  let clips = [projection_clip(1, 3, 10)]
  let before = cues.copy()
  let before_clips = clips.copy()
  assert_eq(project(cues, clips), [
    projection_expected(4, 0, 0, 1, true),
    projection_expected(1, 0, 0, 2, true),
    projection_expected(2, 0, 0, 2, false),
    projection_expected(3, 0, 0, 5, true),
    projection_expected(0, 0, 4, 6, false),
  ])
  assert_eq(cues, before)
  assert_eq(clips, before_clips)
}

///|
test "project: empty track or fully removed track yields no occurrences" {
  let clips = [projection_clip(3, 10, 15)]
  assert_eq(project([], clips), [])
  assert_eq(project([projection_cue(9, 10), projection_cue(15, 20)], clips), [])
}

///|
fn projection_error_line(cues : Array[Cue], clips : Array[Clip]) -> Int32 {
  try {
    ignore(project(cues, clips))
    0
  } catch {
    InvalidInput(line, _) => line
  }
}

///|
test "project: invalid and missing clip ranges supply useful line numbers" {
  assert_eq(projection_error_line([], []), 1)
  for pair in [(-1, 3), (0, 0), (5, 4)] {
    assert_eq(
      projection_error_line([], [
        projection_clip(2, 3, 4),
        projection_clip(9, pair.0, pair.1),
      ]),
      9,
    )
  }
  assert_eq(projection_error_line([], [projection_clip(0, 2, 1)]), 1)
}

///|
test "project: invalid cue outside the edit still raises its input position" {
  for pair in [(-1, 0), (3, 3), (2, 1)] {
    let cues = [projection_cue(4, 5), projection_cue(pair.0, pair.1)]
    assert_eq(projection_error_line(cues, [projection_clip(8, 8, 10)]), 2)
  }
}

///|
test "project: exact Int limit succeeds, an extra millisecond fails" {
  let limit = 2_147_483_647
  let cues = [projection_cue(limit - 1, limit)]
  let clips = [
    projection_clip(2, 0, limit - 3),
    projection_clip(3, limit - 3, limit),
  ]
  assert_eq(project(cues, clips), [
    projection_expected(0, 1, limit - 1, limit, false),
  ])
  clips.push(projection_clip(19, 1, 2))
  assert_eq(projection_error_line([], clips), 19)
}

///|
test "project: 50000 output occurrences are allowed, more are rejected" {
  let cues = Array::make(250, projection_cue(0, 1))
  let clips = Array::makei(200, i => projection_clip(i + 2, 0, 1))
  let result = project(cues, clips)
  assert_eq(result.length(), 50000)
  assert_eq(result[49999], projection_expected(249, 199, 199, 200, false))
  clips.push(projection_clip(202, 0, 1))
  assert_eq(projection_error_line(cues, clips), 202)
}

///|
test "project: sparse intervals in reverse order" {
  let n = 4096
  let clips = Array::makei(n, i => projection_clip(i + 1, 2 * i, 2 * i + 1))
  let cues = Array::makei(n, i => {
    let t = 2 * (n - 1 - i)
    projection_cue(t, t + 1)
  })
  let result = project(cues, clips)
  assert_eq(result.length(), n)
  for i, item in result {
    assert_eq(item, projection_expected(n - 1 - i, i, i, i + 1, false))
  }
}

///|
/// Expand each retained millisecond in order. This deliberately avoids the
/// production intersection formula, active sets and event ordering.
fn projection_tick_reference(
  cues : Array[Cue],
  clips : Array[Clip],
) -> Array[Expected] {
  let items : Array[Expected] = []
  let mut offset = 0
  for j, clip in clips {
    for i, cue in cues {
      let mut first = -1
      let mut count = 0
      for t in clip.start_ms..<clip.end_ms {
        if t >= cue.start_ms && t < cue.end_ms {
          if count == 0 {
            first = offset + t - clip.start_ms
          }
          count += 1
        }
      }
      if count > 0 {
        items.push(
          projection_expected(
            i,
            j,
            first,
            first + count,
            count != cue.end_ms - cue.start_ms,
          ),
        )
      }
    }
    offset += clip.end_ms - clip.start_ms
  }
  items.sort_by((a, b) => {
    (a.start_ms, a.end_ms, a.source_index).compare(
      (b.start_ms, b.end_ms, b.source_index),
    )
  })
  items
}

///|
test "project: every pair of cuts on a five-tick clock matches tick expansion" {
  let choices : Array[Clip] = []
  let cues : Array[Cue] = []
  for a in 0..<5 {
    for b in (a + 1)..<6 {
      choices.push(projection_clip(choices.length() + 1, a, b))
      cues.push(projection_cue(a, b))
    }
  }
  for a in choices {
    for b in choices {
      let clips = [a, b]
      assert_eq(project(cues, clips), projection_tick_reference(cues, clips))
    }
  }
}
