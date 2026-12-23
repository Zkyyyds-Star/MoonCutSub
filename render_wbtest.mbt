///|
fn render_origin() -> Origin {
  {
    source_index: 0,
    source_id: 7,
    clip_index: 1,
    clip_line: 3,
    start_ms: 11000,
    end_ms: 13000,
    clipped: false,
  }
}

///|
fn render_actual() -> Actual {
  { index: 1, id: 2, start_ms: 11000, end_ms: 13000, }
}

///|
fn render_entry(
  kind : Verdict,
  reason : String,
  origin : Origin?,
  actual : Actual?,
) -> Finding {
  { kind, reason, origin, actual, candidates: [], candidate_count: 0, }
}

///|
test "render: empty report still has the version and all five counts" {
  let report : Report = {
    summary: { matched: 0, missing: 0, extra: 0, shifted: 0, review: 0, },
    findings: [],
  }
  let expected : Json = {
    "schema": "mooncutsub/v1",
    "summary": {
      "matched": 0,
      "missing": 0,
      "extra": 0,
      "shifted": 0,
      "review": 0,
    },
    "findings": [],
  }
  assert_eq(
    @json.parse(report.json_string(), reject_duplicate_keys=true),
    expected,
  )
  assert_eq(
    report.render(),
    "MoonCutSub | 0 matched, 0 missing, 0 extra, 0 shifted, 0 to review",
  )
}

///|
test "render: flat JSON coordinates and actual-minus-expected signed deltas" {
  let actual = { ..render_actual(), start_ms: 10990, end_ms: 13500, }
  let report : Report = {
    summary: { matched: 0, missing: 0, extra: 0, shifted: 1, review: 0, },
    findings: [
      render_entry(
        Shifted,
        "timing_changed",
        Some(render_origin()),
        Some(actual),
      ),
    ],
  }
  let expected : Json = {
    "schema": "mooncutsub/v1",
    "summary": {
      "matched": 0,
      "missing": 0,
      "extra": 0,
      "shifted": 1,
      "review": 0,
    },
    "findings": [
      {
        "kind": "shifted",
        "reason": "timing_changed",
        "source_id": 7,
        "source_index": 0,
        "clip_line": 3,
        "clip_index": 1,
        "clipped": false,
        "expected_start_ms": 11000,
        "expected_end_ms": 13000,
        "edited_index": 1,
        "edited_id": 2,
        "actual_start_ms": 10990,
        "actual_end_ms": 13500,
        "delta_start_ms": -10,
        "delta_end_ms": 500,
        "candidates": [],
        "candidate_count": 0,
      },
    ],
  }
  assert_eq(
    @json.parse(report.json_string(), reject_duplicate_keys=true),
    expected,
  )
  let output = report.render()
  assert_true(output.contains("source #7"))
  assert_true(output.contains("clip line 3"))
  assert_true(output.contains("edited #2"))
  assert_true(output.contains("00:00:10.990 - 00:00:13.500"))
  assert_true(output.contains("start -10 ms, end +500 ms"))
}

///|
test "render: one-sided rows omit unavailable fields without null or zero placeholders" {
  let report : Report = {
    summary: { matched: 0, missing: 1, extra: 1, shifted: 0, review: 0, },
    findings: [
      render_entry(Missing, "missing", Some(render_origin()), None),
      render_entry(Extra, "extra", None, Some(render_actual())),
    ],
  }
  let expected : Json = {
    "schema": "mooncutsub/v1",
    "summary": {
      "matched": 0,
      "missing": 1,
      "extra": 1,
      "shifted": 0,
      "review": 0,
    },
    "findings": [
      {
        "kind": "missing",
        "reason": "missing",
        "source_id": 7,
        "source_index": 0,
        "clip_line": 3,
        "clip_index": 1,
        "clipped": false,
        "expected_start_ms": 11000,
        "expected_end_ms": 13000,
        "candidates": [],
        "candidate_count": 0,
      },
      {
        "kind": "extra",
        "reason": "extra",
        "edited_index": 1,
        "edited_id": 2,
        "actual_start_ms": 11000,
        "actual_end_ms": 13000,
        "candidates": [],
        "candidate_count": 0,
      },
    ],
  }
  assert_eq(
    @json.parse(report.json_string(), reject_duplicate_keys=true),
    expected,
  )
  let output = report.render()
  assert_true(output.contains("\nmissing | source #7"))
  assert_true(output.contains("\nextra | edited #2"))
  assert_false(output.contains("start 0 ms"))
}

///|
test "render: clean matches stay in JSON only, including zero deltas" {
  let report : Report = {
    summary: { matched: 1, missing: 0, extra: 0, shifted: 0, review: 0, },
    findings: [
      render_entry(
        Matched,
        "exact",
        Some(render_origin()),
        Some(render_actual()),
      ),
    ],
  }
  let encoded = report.json_string()
  assert_true(encoded.contains("\"kind\":\"matched\""))
  assert_true(encoded.contains("\"delta_start_ms\":0"))
  assert_true(encoded.contains("\"delta_end_ms\":0"))
  assert_eq(
    report.render(),
    "MoonCutSub | 1 matched, 0 missing, 0 extra, 0 shifted, 0 to review",
  )
}

///|
test "render: review keeps candidate direction and full count with a bounded sample" {
  let report : Report = {
    summary: { matched: 0, missing: 0, extra: 0, shifted: 0, review: 2, },
    findings: [
      {
        ..render_entry(Review, "ambiguous", Some(render_origin()), None),
        candidates: [2, 4],
        candidate_count: 9,
      },
      {
        ..render_entry(Review, "ambiguous", None, Some(render_actual())),
        candidates: [1, 8],
        candidate_count: 2,
      },
    ],
  }
  let output = report.render()
  assert_true(output.contains("9 edited candidates [2,4]"))
  assert_true(output.contains("2 projection candidates [1,8]"))
  let encoded = report.json_string()
  assert_true(encoded.contains("\"candidates\":[2,4]"))
  assert_true(encoded.contains("\"candidate_count\":9"))
  assert_true(@json.valid(encoded))
}

///|
test "render: clipped flag, reason escaping and no terminal controls" {
  let origin = { ..render_origin(), clipped: true, }
  let report : Report = {
    summary: { matched: 0, missing: 0, extra: 0, shifted: 0, review: 1, },
    findings: [
      render_entry(
        Review,
        "text_changed\"\n\u001B[31m",
        Some(origin),
        Some(render_actual()),
      ),
    ],
  }
  assert_true(@json.valid(report.json_string()))
  assert_true(report.json_string().contains("\"clipped\":true"))
  let output = report.render()
  assert_true(output.contains("text changed"))
  assert_true(output.contains("(clipped)"))
  assert_false(output.contains("\u001B"))
  assert_false(output.contains("\n?"))
}

///|
test "render: timestamp padding, hour rollover and maximum duration" {
  assert_eq(render_stamp(0), "00:00:00.000")
  assert_eq(render_stamp(9), "00:00:00.009")
  assert_eq(render_stamp(60017), "00:01:00.017")
  assert_eq(render_stamp(3600000), "01:00:00.000")
  assert_eq(render_stamp(2147483647), "596:31:23.647")
}
