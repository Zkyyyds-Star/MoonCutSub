///|
fn verdict_name(verdict : Verdict) -> String {
  match verdict {
    Matched => "matched"
    Missing => "missing"
    Extra => "extra"
    Shifted => "shifted"
    Review => "review"
  }
}

///|
fn finding_json(row : Finding) -> Json {
  let fields : Map[String, Json] = {
    "kind": @json.to_json(verdict_name(row.kind)),
    "reason": @json.to_json(row.reason),
    "candidates": @json.to_json(row.candidates),
    "candidate_count": @json.to_json(row.candidate_count),
  }
  if row.origin is Some(origin) {
    fields["source_index"] = @json.to_json(origin.source_index)
    fields["source_id"] = @json.to_json(origin.source_id)
    fields["clip_index"] = @json.to_json(origin.clip_index)
    fields["clip_line"] = @json.to_json(origin.clip_line)
    fields["expected_start_ms"] = @json.to_json(origin.start_ms)
    fields["expected_end_ms"] = @json.to_json(origin.end_ms)
    fields["clipped"] = @json.to_json(origin.clipped)
  }
  if row.actual is Some(actual) {
    fields["edited_index"] = @json.to_json(actual.index)
    fields["edited_id"] = @json.to_json(actual.id)
    fields["actual_start_ms"] = @json.to_json(actual.start_ms)
    fields["actual_end_ms"] = @json.to_json(actual.end_ms)
    if row.origin is Some(origin) {
      fields["delta_start_ms"] = @json.to_json(
        actual.start_ms - origin.start_ms,
      )
      fields["delta_end_ms"] = @json.to_json(actual.end_ms - origin.end_ms)
    }
  }
  Json::object(fields)
}

///|
/// Serialize all findings, including matches, without any subtitle text.
/// An absent side contributes no fields. Deltas are actual minus expected.
/// Indexes use zero-based positions, unlike SRT IDs and physical CSV lines.
pub fn Report::json_string(self : Report) -> String {
  // Encode a single finding at a time to avoid keeping a second, expanded
  // object tree for the entire report in memory.
  let out = StringBuilder()
  out.write_string("{\"schema\":\"mooncutsub/v1\",\"summary\":")
  out.write_string(@json.to_json(self.summary).stringify())
  out.write_string(",\"findings\":[")
  for i, row in self.findings {
    if i != 0 {
      out.write_char(',')
    }
    out.write_string(finding_json(row).stringify())
  }
  out.write_string("]}")
  out.to_string()
}

///|
fn render_two_digits(value : Int32) -> String {
  if value < 10 {
    "0\{value}"
  } else {
    value.to_string()
  }
}

///|
fn render_stamp(value : Int32) -> String {
  let h = render_two_digits(value / 3_600_000)
  let m = render_two_digits(value / 60_000 % 60)
  let s = render_two_digits(value / 1000 % 60)
  let sub = value % 1000
  let ms = if sub < 100 {
    "0" + render_two_digits(sub)
  } else {
    sub.to_string()
  }
  "\{h}:\{m}:\{s}.\{ms}"
}

///|
fn render_delta(value : Int32) -> String {
  if value > 0 {
    "+\{value}"
  } else {
    value.to_string()
  }
}

///|
/// Reason codes normally use lowercase ASCII and underscores. Reject terminal
/// controls even when a caller supplies a hand-built report.
fn render_reason(reason : String) -> String {
  let out = StringBuilder()
  for ch in reason {
    let n = ch.to_int()
    if n < 32 || (n >= 127 && n < 160) {
      out.write_char('?')
    } else if ch == '_' {
      out.write_char(' ')
    } else {
      out.write_char(ch)
    }
  }
  out.to_string()
}

///|
/// Summarize the report and show only findings that require attention.
/// Times are positions on the edited timeline. This output has no trailing
/// newline, escape sequences or subtitle text.
pub fn Report::render(self : Report) -> String {
  let out = StringBuilder()
  let s = self.summary
  out.write_string(
    "MoonCutSub | \{s.matched} matched, \{s.missing} missing, \{s.extra} extra, \{s.shifted} shifted, \{s.review} to review",
  )
  for row in self.findings {
    if row.kind == Matched {
      continue
    }
    let name = verdict_name(row.kind)
    out.write_string("\n\{name}")
    if row.reason != "" && row.reason != name {
      out.write_string(" (\{render_reason(row.reason)})")
    }
    if row.origin is Some(origin) {
      out.write_string(
        " | source #\{origin.source_id} [\{origin.source_index}], clip line \{origin.clip_line}",
      )
      out.write_string(
        " | expected \{render_stamp(origin.start_ms)} - \{render_stamp(origin.end_ms)}",
      )
      if origin.clipped && row.reason != "clipped" {
        out.write_string(" (clipped)")
      }
    }
    if row.actual is Some(actual) {
      out.write_string(
        " | edited #\{actual.id} [\{actual.index}] \{render_stamp(actual.start_ms)} - \{render_stamp(actual.end_ms)}",
      )
      if row.origin is Some(origin) {
        let start = render_delta(actual.start_ms - origin.start_ms)
        let end = render_delta(actual.end_ms - origin.end_ms)
        out.write_string(" | start \{start} ms, end \{end} ms")
      }
    }
    if row.candidate_count > 0 {
      let side = if row.origin is Some(_) { "edited" } else { "projection" }
      out.write_string(" | \{row.candidate_count} \{side} candidates")
      if !row.candidates.is_empty() {
        out.write_string(" \{@json.to_json(row.candidates).stringify()}")
      }
    }
  }
  out.to_string()
}
