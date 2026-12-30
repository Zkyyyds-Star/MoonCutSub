///|
fn line_at(a : Int32, b : Int32, t : String, id~ : Int32 = 7) -> Cue {
  { id, start_ms: a, end_ms: b, text: t, }
}

///|
fn full_cut() -> Array[Clip] {
  [{ line: 2, start_ms: 0, end_ms: 20000, }]
}

///|
test "audit: same source repeated, only the later occurrence is absent" {
  let clips = parse_cuts("Start,End\n15,25\n15,25")
  let src = [line_at(16000, 18000, "水")]
  let output = audit(src, clips, [line_at(1000, 3000, "水", id=1)])
  assert_eq(output.summary.missing, 1)
  assert_eq(output.summary.matched, 1)
  assert_eq(
    output.findings[1].origin,
    Some({
      source_index: 0,
      source_id: 7,
      clip_index: 1,
      clip_line: 3,
      start_ms: 11000,
      end_ms: 13000,
      clipped: false,
    }),
  )
  assert_false(output.is_clean())
}

///|
test "audit: equal coverage hides different words in a replay" {
  let report = audit([line_at(100, 200, "水")], parse_cuts("0,1\n0,1"), [
    line_at(100, 200, "水"),
    line_at(1100, 1200, "油"),
  ])
  assert_eq(report.findings[1].reason, "text_changed")
  assert_eq(report.summary.review, 1)
  assert_eq(report.summary.matched, 1)
}

///|
test "audit: a sentence surviving both sides of a cut needs two reviews" {
  let report = audit([line_at(500, 2500, "A B")], parse_cuts("0,1\n2,3"), [
    line_at(500, 1000, "A"),
    line_at(1000, 1500, "B"),
  ])
  assert_eq(report.findings.map(x => x.reason), ["clipped", "clipped"])
  assert_eq(report.summary.review, 2)
}

///|
test "audit: human deletion of a clipped fragment is not an automatic failure" {
  let report = audit([line_at(500, 1500, "A")], parse_cuts("0,1"), [])
  assert_eq(report.findings[0].reason, "clipped_unmatched")
  assert_eq(report.summary.missing, 0)
}

///|
test "audit: timing delta for the same text surviving a five-second ripple" {
  let cuts = parse_cuts("0,10\n15,25")
  let data = [line_at(16000, 18000, "rain")]
  let report = audit(data, cuts, data)
  assert_eq(report.summary.shifted, 1)
  assert_false(audit(data, cuts, data, tolerance_ms=4999).is_clean())
  assert_true(audit(data, cuts, data, tolerance_ms=5000).is_clean())
}

///|
test "audit: a one millisecond ripple across touching cues respects tolerance" {
  let before = [line_at(0, 1000, "A"), line_at(1000, 2000, "B")]
  let after = [line_at(1001, 2001, "B"), line_at(1, 1001, "A")]
  assert_eq(audit(before, full_cut(), after).summary.shifted, 2)
  let report = audit(before, full_cut(), after, tolerance_ms=1)
  assert_eq(report.summary.matched, 2)
  assert_true(report.is_clean())
}

///|
test "audit: a whole cue of drift is not a word change at the same time" {
  let before = [line_at(0, 1000, "A"), line_at(1000, 2000, "B")]
  let after = [line_at(1000, 2000, "A"), line_at(2000, 3000, "B")]
  let report = audit(before, full_cut(), after)
  assert_eq(report.summary.shifted, 2)
  assert_eq(report.summary.review, 0)
  assert_eq(
    report.findings[0].actual,
    Some({ index: 0, id: 7, start_ms: 1000, end_ms: 2000, }),
  )
}

///|
test "audit: translated duplicates still need a reviewer" {
  let a = line_at(0, 1000, "A")
  let b = line_at(1, 1001, "A")
  let report = audit(
    [a, a, line_at(1000, 2000, "B")],
    full_cut(),
    [b, b, line_at(1001, 2001, "B")],
    tolerance_ms=1,
  )
  assert_false(report.is_clean())
  assert_eq(report.findings[0].reason, "ambiguous")
}

///|
test "audit: a full replay of delay can land on a later exact occurrence" {
  let source = [line_at(2000, 3000, "灯光"), line_at(3000, 4000, "开始")]
  let clips = parse_cuts("Start,End\n2,4\n2,4")
  let edited = [
    line_at(2000, 3000, "灯光"),
    line_at(3000, 4000, "开始"),
    line_at(4000, 5000, "灯光"),
    line_at(5000, 6000, "开始"),
  ]
  let report = audit(source, clips, edited)
  assert_eq(report.summary.shifted, 4)
  for i, row in report.findings {
    assert_eq(row.actual, Some(actual_at(edited, i)))
  }
  assert_true(audit(source, clips, edited, tolerance_ms=2000).is_clean())
}

///|
test "audit: a missing replay is not a translation of the first one" {
  let source = [line_at(0, 1000, "A"), line_at(1000, 2000, "B")]
  let report = audit(source, parse_cuts("0,2\n0,2"), [
    line_at(2000, 3000, "A"),
    line_at(3000, 4000, "B"),
  ])
  assert_eq(report.findings.map(x => x.kind), [
    Missing,
    Missing,
    Matched,
    Matched,
  ])
}

///|
test "audit: frame rounding across neighbours does not hide a dropped last cue" {
  let source = [
    line_at(0, 1000, "A"),
    line_at(1000, 2000, "B"),
    line_at(2000, 3000, "C"),
  ]
  let edited = [
    line_at(0, 1008, "A"),
    line_at(1008, 1997, "B"),
    line_at(1997, 3002, "C"),
  ]
  let strict = audit(source, full_cut(), edited)
  assert_eq(strict.summary.shifted, 3)
  assert_true(audit(source, full_cut(), edited, tolerance_ms=8).is_clean())
  let partial = audit(
    source,
    full_cut(),
    [line_at(40, 1040, "A"), line_at(1040, 2040, "B")],
    tolerance_ms=40,
  )
  assert_eq(partial.findings.map(x => x.kind), [Matched, Matched, Missing])
}

///|
test "audit: an unequal split or merge still needs a human" {
  let single = [line_at(0, 1000, "A")]
  let split = [line_at(0, 970, "A"), line_at(970, 1000, "B")]
  assert_eq(audit(single, full_cut(), split, tolerance_ms=40).summary.review, 3)
  assert_eq(audit(split, full_cut(), single, tolerance_ms=40).summary.review, 3)
}

///|
test "audit: line wrap after a Chinese comma preserves words and punctuation" {
  let original = [line_at(0, 1000, "先加水，再加油。")]
  for text in ["先加水，\n再加油。", "先加水，\r\n再加油。"] {
    assert_true(
      audit(original, full_cut(), [line_at(0, 1000, text)]).is_clean(),
    )
  }
  for
    text in [
      "先加水， 再加油。", "先加水。\n再加油。", "先加水\n再加油。",
    ] {
    assert_eq(
      audit(original, full_cut(), [line_at(0, 1000, text)]).summary.review,
      1,
    )
  }
}

///|
test "audit: both endpoints must be within tolerance" {
  let before = [line_at(100, 200, "OK")]
  let after = [line_at(98, 203, "OK")]
  assert_eq(audit(before, full_cut(), after, tolerance_ms=2).summary.shifted, 1)
  let report = audit(before, full_cut(), after, tolerance_ms=3)
  assert_eq(report.findings[0].reason, "within_tolerance")
  assert_true(report.is_clean())
}

///|
test "audit: wrap-only edits and display numbering do not matter" {
  let report = audit([line_at(0, 1000, "  one\ntwo\tthree")], full_cut(), [
    line_at(0, 1000, "one   two three", id=91),
  ])
  assert_true(report.is_clean())
  assert_eq(
    report.findings[0].actual,
    Some({ index: 0, id: 91, start_ms: 0, end_ms: 1000, }),
  )
}

///|
test "audit: preserve the width and count of ideographic spaces" {
  let original = [
    line_at(0, 1000, "甲  \t乙"),
    line_at(1000, 2000, "甲\u3000乙"),
    line_at(2000, 3000, "甲\u3000\u3000乙"),
  ]
  let edited = [
    line_at(0, 1000, "甲 乙"),
    line_at(1000, 2000, "甲 乙"),
    line_at(2000, 3000, "甲\u3000乙"),
  ]
  let report = audit(original, full_cut(), edited)
  assert_eq(report.summary.matched, 1)
  assert_eq(report.summary.review, 2)
  assert_eq(report.findings[1].reason, "text_changed")
  assert_eq(report.findings[2].reason, "text_changed")
}

///|
test "audit: a Chinese line wrap is not an inserted word space" {
  let original = [line_at(100, 400, "等第一滴水落下。")]
  let wrapped = [line_at(100, 400, "等第一滴\n水落下。")]
  let spaced = [line_at(100, 400, "等第一滴 水落下。")]
  assert_true(audit(original, full_cut(), wrapped).is_clean())
  assert_eq(audit(original, full_cut(), spaced).summary.review, 1)
}

///|
test "audit: case and punctuation survive normalization" {
  for text in ["A!", "a?"] {
    let report = audit([line_at(0, 10, "a!")], full_cut(), [
      line_at(0, 10, text),
    ])
    assert_eq(report.summary.review, 1)
  }
}

///|
test "audit: one edited cue cannot satisfy two expected lines" {
  let report = audit([line_at(0, 10, "A"), line_at(10, 20, "B")], full_cut(), [
    line_at(0, 20, "AB"),
  ])
  assert_eq(report.summary.review, 3)
  assert_eq(report.findings[2].candidates, [0, 1])
  assert_eq(report.findings[0].actual, None)
  assert_eq(report.findings[1].actual, None)
}

///|
test "audit: an edited split is a candidate group with exact counts" {
  let report = audit([line_at(0, 100, "split")], full_cut(), [
    line_at(0, 50, "sp"),
    line_at(50, 100, "lit"),
  ])
  assert_eq(report.summary.review, 3)
  assert_eq(report.findings[0].candidates, [0, 1])
  assert_eq(report.findings[2].candidates, [0])
}

///|
test "audit: exact anchors protect other simultaneous speakers" {
  let report = audit([line_at(0, 10, "A"), line_at(0, 10, "B")], full_cut(), [
    line_at(0, 10, "B"),
    line_at(0, 10, "C"),
  ])
  assert_eq(report.summary.matched, 1)
  assert_eq(report.findings[0].reason, "text_changed")
  assert_eq(report.findings[1].reason, "exact")
}

///|
test "audit: repeated lines far from every slot are not forced into a shift" {
  let report = audit(
    [line_at(0, 10, "yes"), line_at(10, 20, "yes")],
    full_cut(),
    [line_at(200, 220, "yes")],
  )
  assert_eq(report.findings[2].candidate_count, 2)
  assert_eq(report.summary.shifted, 0)
  assert_eq(report.summary.review, 3)
}

///|
test "audit: exact duplicates on both sides do not silently choose partners" {
  let duplicate = [line_at(10, 20, "x"), line_at(10, 20, "x")]
  let report = audit(duplicate, full_cut(), duplicate)
  assert_eq(report.summary.review, 4)
  for row in report.findings {
    assert_eq(row.candidate_count, 2)
  }
}

///|
test "audit: many simultaneous captions bound evidence, not counts" {
  let n = 500
  let track = Array::make(n, line_at(5, 100, "same"))
  let report = audit(track, full_cut(), track)
  assert_eq(report.summary.review, 2 * n)
  for row in report.findings {
    assert_eq(row.candidate_count, n)
    assert_eq(row.candidates.length(), 8)
  }
}

///|
test "audit: a completely cut cue has no source occurrence" {
  let report = audit([line_at(10, 20, "a")], parse_cuts("0.02,1"), [])
  assert_true(report.is_clean())
  assert_eq(report.findings.length(), 0)
}

///|
test "audit: abutting unrelated text is a missing and an extra" {
  let report = audit([line_at(0, 10, "a")], full_cut(), [line_at(10, 20, "b")])
  assert_eq(report.findings.map(x => x.kind), [Missing, Extra])
}

///|
test "audit: empty tracks need no guessed alignments" {
  assert_true(audit([], full_cut(), []).is_clean())
  assert_eq(audit([], full_cut(), [line_at(0, 100, "new")]).summary.extra, 1)
  assert_eq(audit([line_at(0, 100, "old")], full_cut(), []).summary.missing, 1)
}

///|
test "audit: caller-supplied invalid ranges, text and tolerance" {
  for c in [line_at(-1, 1, "x"), line_at(2, 2, "x"), line_at(0, 1, " \t")] {
    let invalid = try {
      ignore(audit([], full_cut(), [c]))
      false
    } catch {
      InvalidInput(_, _) => true
    }
    assert_true(invalid)
  }
  let invalid = try {
    ignore(audit([], full_cut(), [], tolerance_ms=-1))
    false
  } catch {
    InvalidInput(_, _) => true
  }
  assert_true(invalid)
}

///|
test "audit: sweep candidate evidence agrees with exhaustive overlap" {
  let slots : Array[Slot] = []
  for x in 0..<6 {
    for y in (x + 1)..<8 {
      slots.push({ start: x, end: y, word: 0, })
    }
  }
  for step in 1..<8 {
    let used = Array::makei(slots.length(), i => {
      if i % step == 0 {
        0
      } else {
        -1
      }
    })
    let got = overlaps(slots, slots, Array::make(slots.length(), -1), used)
    for i, a in slots {
      let ids = []
      for j, b in slots {
        if used[j] == -1 && a.start < b.end && b.start < a.end {
          ids.push(j)
        }
      }
      assert_eq(got[i].count, ids.length())
      assert_eq(got[i].sample.length(), ids.length().min(8))
      for k, j in got[i].sample {
        assert_true(ids.contains(j))
        if k > 0 {
          assert_true(j > got[i].sample[k - 1])
        }
      }
    }
  }
}
