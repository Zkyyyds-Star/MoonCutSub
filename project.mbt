///|
/// This order is significant. At a shared endpoint, remove both kinds of
/// expired interval before starting either kind. For equal starts, the clip
/// sees the cue, so each nonempty intersection is emitted exactly once.
#derive(Eq, Compare)
priv enum ProjectionEvent {
  CueEnd(Int32)
  ClipEnd(Int32)
  CueStart(Int32)
  ClipStart(Int32)
}

///|
/// Dense live indexes allow an O(1) swap-remove and iteration over exactly
/// the active intervals, even after many additions and removals.
priv struct ProjectionActive {
  live : Array[Int32]
  slots : FixedArray[Int32]
}

///|
fn ProjectionActive::new(count : Int32) -> ProjectionActive {
  { live: [], slots: FixedArray::make(count, 0), }
}

///|
fn ProjectionActive::add(self : ProjectionActive, index : Int32) -> Unit {
  self.slots[index] = self.live.length()
  self.live.push(index)
}

///|
fn ProjectionActive::remove(self : ProjectionActive, index : Int32) -> Unit {
  let slot = self.slots[index]
  let last = self.live.length() - 1
  let moved = self.live[last]
  self.live[slot] = moved
  self.slots[moved] = slot
  self.live.truncate(last)
}

///|
fn projection_line(clip : Clip, index : Int32) -> Int32 {
  if clip.line > 0 {
    clip.line
  } else {
    index + 1
  }
}

///|
fn append_projection(
  output : Array[Expected],
  source_index : Int32,
  cue : Cue,
  clip_index : Int32,
  clip : Clip,
  offset : Int32,
) -> Unit raise InputError {
  if output.length() >= 50_000 {
    raise InvalidInput(
      projection_line(clip, clip_index),
      "more than 50000 projected cue occurrences",
    )
  }
  let start = cue.start_ms.max(clip.start_ms)
  let end = cue.end_ms.min(clip.end_ms)
  // Subtract before adding: a late source timestamp may be near Int.MAX.
  output.push({
    source_index,
    clip_index,
    start_ms: offset + (start - clip.start_ms),
    end_ms: offset + (end - clip.start_ms),
    clipped: start != cue.start_ms || end != cue.end_ms,
  })
}

///|
/// Project source cues through a nonempty list of retained clips. Times are
/// half-open, in integer milliseconds. The input order of the clips defines
/// playback, including repeated clips. Source cues may be unordered or overlap.
/// Each result identifies one input cue and one clip by zero-based position.
///
/// Reject invalid ranges, output longer than 2,147,483,647 ms, and more than
/// 50,000 occurrences. For N input intervals and K output occurrences, the
/// sweep and output sort take O(N log N + K log K) time and O(N + K) space.
pub fn project(
  source : Array[Cue],
  clips : Array[Clip],
) -> Array[Expected] raise InputError {
  guard clips.length() > 0 else {
    raise InvalidInput(1, "at least one retained clip is required")
  }
  let events : Array[(Int32, ProjectionEvent)] = []
  let offsets : Array[Int32] = []
  let mut duration = 0
  for i, clip in clips {
    if clip.start_ms < 0 || clip.end_ms <= clip.start_ms {
      raise InvalidInput(
        projection_line(clip, i),
        "invalid retained clip interval",
      )
    }
    let length = clip.end_ms - clip.start_ms
    if length > 2_147_483_647 - duration {
      raise InvalidInput(
        projection_line(clip, i),
        "edited duration exceeds 2147483647 ms",
      )
    }
    offsets.push(duration)
    duration += length
    events.push((clip.start_ms, ClipStart(i)))
    events.push((clip.end_ms, ClipEnd(i)))
  }
  for i, cue in source {
    if cue.start_ms < 0 || cue.end_ms <= cue.start_ms {
      raise InvalidInput(i + 1, "invalid source cue interval")
    }
    events.push((cue.start_ms, CueStart(i)))
    events.push((cue.end_ms, CueEnd(i)))
  }
  if source.is_empty() {
    return []
  }
  events.sort()
  let active_cues = ProjectionActive::new(source.length())
  let active_clips = ProjectionActive::new(clips.length())
  let output : Array[Expected] = []
  for (_, event) in events {
    match event {
      CueEnd(i) => active_cues.remove(i)
      ClipEnd(j) => active_clips.remove(j)
      CueStart(i) => {
        for j in active_clips.live {
          append_projection(output, i, source[i], j, clips[j], offsets[j])
        }
        active_cues.add(i)
      }
      ClipStart(j) => {
        for i in active_cues.live {
          append_projection(output, i, source[i], j, clips[j], offsets[j])
        }
        active_clips.add(j)
      }
    }
  }
  output.sort_by((a, b) => {
    if a.start_ms != b.start_ms {
      a.start_ms.compare(b.start_ms)
    } else if a.end_ms != b.end_ms {
      a.end_ms.compare(b.end_ms)
    } else {
      a.source_index.compare(b.source_index)
    }
  })
  output
}
