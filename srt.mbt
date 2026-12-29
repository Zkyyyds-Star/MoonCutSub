///|
/// Read a single SubRip track. Cue order, identifiers (including duplicate
/// identifiers), and text are preserved. CRLF and CR are normalized to LF.
/// An empty track is valid, which lets a lost export be audited as such.
///
/// Each nonempty block needs a numeric identifier, a timing row and text.
/// Timestamps use HH:MM:SS,mmm (a decimal point is also accepted). Hours
/// may have more than two digits. A complete timing row inside the text is
/// treated as a broken cue boundary. Errors identify a one-based physical line.
pub fn parse_srt(input : String) -> Array[Cue] raise InputError {
  let lines = input_lines(input).collect()
  let cues : Array[Cue] = []
  let mut i = 0
  while i < lines.length() {
    if lines[i].is_blank() {
      i += 1
      continue
    }
    let id = read_decimal(lines[i].trim(), 2147483647, i + 1, "SRT identifier")
    i += 1
    if i == lines.length() {
      raise InvalidInput(i, "SRT identifier has no timing row")
    }
    let (start_ms, end_ms) = srt_range(lines[i], i + 1)
    i += 1
    let first = i
    while i < lines.length() && !lines[i].is_blank() {
      if lines[i].contains_char('\u0000') {
        raise InvalidInput(i + 1, "NUL in subtitle text")
      }
      // A pasted cue can lose both its separator and its identifier. Only
      // reject a complete time range so arrows in ordinary dialogue survive.
      if lines[i].contains("-->") {
        let timing = Some(srt_range(lines[i], i + 1)) catch { _ => None }
        if timing is Some(_) {
          if i > first && srt_number_line(lines[i - 1]) {
            raise InvalidInput(i, "missing blank line before SRT identifier")
          }
          raise InvalidInput(
            i + 1,
            "unexpected SRT timing row in text: expected a blank line and numeric identifier before it",
          )
        }
      }
      i += 1
    }
    if first == i {
      raise InvalidInput(first, "SRT timing row has no subtitle text")
    }
    cues.push({ id, start_ms, end_ms, text: lines[first:i].join("\n"), })
  }
  cues
}

///|
fn srt_number_line(line : StringView) -> Bool {
  for ch in line.trim() {
    if !ch.is_ascii_digit() {
      return false
    }
  }
  true
}

///|
fn srt_range(row : StringView, line : Int32) -> (Int32, Int32) raise InputError {
  guard row.split_once("-->") is Some((left, right)) else {
    raise InvalidInput(line, "expected --> between SRT timestamps")
  }
  let start_ms = srt_timestamp(left.trim(), line)
  let end_ms = srt_timestamp(right.trim(), line)
  if end_ms <= start_ms {
    raise InvalidInput(line, "SRT end must be later than start")
  }
  (start_ms, end_ms)
}

///|
fn srt_timestamp(field : StringView, line : Int32) -> Int32 raise InputError {
  // Parse from the right to admit hours above 99 without permitting a
  // shortened minutes, seconds, or milliseconds field.
  let h = field.length() - 10
  if h < 2 ||
    field[h] != ':' ||
    field[h + 3] != ':' ||
    (field[h + 6] != ',' && field[h + 6] != '.') {
    raise InvalidInput(line, "expected SRT timestamp HH:MM:SS,mmm")
  }
  let hours = read_decimal(field[:h], 596, line, "SRT hours")
  let minutes = read_decimal(field[h + 1:h + 3], 59, line, "SRT minutes")
  let seconds = read_decimal(field[h + 4:h + 6], 59, line, "SRT seconds")
  let ms = read_decimal(field[h + 7:], 999, line, "SRT milliseconds")
  checked_millis(hours * 3600 + minutes * 60 + seconds, ms, line)
}
