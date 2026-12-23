///|
/// An SRT cue. The identifier is for display only. Intervals are half-open.
#derive(Debug, Eq)
pub(all) struct Cue {
  id : Int32
  start_ms : Int32
  end_ms : Int32
  text : String
}

///|
/// One occurrence of a retained range in playback order, with its CSV line.
#derive(Debug, Eq)
pub(all) struct Clip {
  line : Int32
  start_ms : Int32
  end_ms : Int32
}

///|
/// A projected occurrence. Both indexes are zero-based input positions.
#derive(Debug, Eq)
pub(all) struct Expected {
  source_index : Int32
  clip_index : Int32
  start_ms : Int32
  end_ms : Int32
  clipped : Bool
}

///|
/// Invalid input. The integer is a one-based source line or item position.
#derive(Debug)
pub(all) suberror InputError {
  InvalidInput(Int32, String)
}
