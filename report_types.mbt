///|
/// Result for one source occurrence or an unclaimed export cue.
#derive(Debug, Eq)
pub(all) enum Verdict {
  Matched
  Missing
  Extra
  Shifted
  Review
}

///|
/// A source occurrence and its expected position in the cut.
#derive(Debug, Eq)
pub(all) struct Origin {
  source_index : Int32
  source_id : Int32
  clip_index : Int32
  clip_line : Int32
  start_ms : Int32
  end_ms : Int32
  clipped : Bool
}

///|
/// The index identifies a cue even if SRT numbers repeat.
#derive(Debug, Eq)
pub(all) struct Actual {
  index : Int32
  id : Int32
  start_ms : Int32
  end_ms : Int32
}

///|
/// Zero-based candidate indexes in the opposite track for an unresolved row.
/// For unclaimed export cues these refer to the ordered projection.
#derive(Debug, Eq)
pub(all) struct Finding {
  kind : Verdict
  reason : String
  origin : Origin?
  actual : Actual?
  candidates : Array[Int32]
  candidate_count : Int32
}

///|
/// Counts of output rows, including clean matches. An ambiguous group
/// has one review row per expected occurrence and unclaimed export cue.
#derive(Debug, Eq, ToJson)
pub(all) struct Summary {
  matched : Int32
  missing : Int32
  extra : Int32
  shifted : Int32
  review : Int32
}

///|
/// Expected occurrences in projection order, then unmatched export cues.
#derive(Debug, Eq)
pub(all) struct Report {
  summary : Summary
  findings : Array[Finding]
}

///|
/// True only when every entry is an unambiguous, uncut match.
pub fn Report::is_clean(self : Report) -> Bool {
  self.summary.matched == self.findings.length()
}
