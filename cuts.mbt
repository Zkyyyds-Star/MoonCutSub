///|
/// Read a keep list in playback order, not in source order. The first two
/// fields are start and end **seconds**. Further fields such as a clip name
/// are checked for CSV syntax but ignored. An optional Start,End header may
/// precede the first range. Records retain their one-based physical line.
///
/// An empty start means zero. Both bounds are rounded independently to the
/// nearest millisecond, ties up. Open ends, markers, empty lists and ranges
/// that collapse after rounding are errors. Repeated or overlapping source
/// ranges are intentional replays; the output must fit 2147483647 ms.
pub fn parse_cuts(input : String) -> Array[Clip] raise InputError {
  let clips : Array[Clip] = []
  let mut duration = 0
  let mut first_record = true
  let mut line = 0
  let mut record_start = 1
  let mut state = FieldStart
  let field = StringBuilder()
  let fields : Array[String] = []
  for row in input_lines(input) {
    line += 1
    if state != Quoted {
      if row.is_blank() {
        continue
      }
      record_start = line
    }
    for ch in row {
      if ch == '\u0000' {
        raise InvalidInput(line, "NUL in CSV")
      }
      if ch == ',' && state != Quoted {
        fields.push(field.to_string())
        field.reset()
        state = FieldStart
        continue
      }
      match state {
        FieldStart =>
          match ch {
            '"' => state = Quoted
            ' ' | '\t' => ()
            _ => {
              state = Bare
              field.write_char(ch)
            }
          }
        Bare => {
          if ch == '"' {
            raise InvalidInput(line, "quote inside unquoted CSV field")
          }
          field.write_char(ch)
        }
        Quoted =>
          if ch == '"' {
            state = ClosingQuote
          } else {
            field.write_char(ch)
          }
        ClosingQuote | Padding =>
          if state == ClosingQuote && ch == '"' {
            field.write_char('"')
            state = Quoted
          } else if ch == ' ' || ch == '\t' {
            state = Padding
          } else {
            raise InvalidInput(
              line, "unexpected character after CSV closing quote",
            )
          }
      }
    }
    if state == Quoted {
      field.write_char('\n')
      continue
    }
    fields.push(field.to_string())
    field.reset()
    state = FieldStart
    if fields.length() < 2 {
      raise InvalidInput(record_start, "expected start,end in seconds")
    }
    let start = fields[0].trim()
    let end = fields[1].trim()
    fields.clear()
    let is_header = first_record &&
      start.to_lower() == "start" &&
      end.to_lower() == "end"
    first_record = false
    if is_header {
      continue
    }
    if end.is_empty() || end == "undefined" {
      raise InvalidInput(
        record_start, "markers are unsupported: missing end in seconds",
      )
    }
    let start_ms = if start.is_empty() {
      0
    } else {
      csv_millis(start, record_start)
    }
    let end_ms = csv_millis(end, record_start)
    if end_ms <= start_ms {
      raise InvalidInput(
        record_start, "range must have a positive duration after rounding",
      )
    }
    let len = end_ms - start_ms
    if duration > 2147483647 - len {
      raise InvalidInput(
        record_start, "combined keep list exceeds 2147483647 milliseconds",
      )
    }
    duration += len
    clips.push({ line: record_start, start_ms, end_ms, })
  }
  if state == Quoted {
    raise InvalidInput(record_start, "unterminated quoted CSV field")
  }
  if clips.is_empty() {
    raise InvalidInput(
      record_start, "keep list must contain at least one range",
    )
  }
  clips
}

///|
#derive(Eq)
priv enum CsvState {
  FieldStart
  Bare
  Quoted
  ClosingQuote
  Padding
}

///|
/// Read milliseconds without floating point. Even when the first four
/// fractional digits suffice for rounding, validate the remaining digits.
fn csv_millis(field : StringView, line : Int32) -> Int32 raise InputError {
  guard field.split_once(".") is Some((whole, fraction)) else {
    let seconds = read_decimal(field, 2147483, line, "seconds")
    return checked_millis(seconds, 0, line)
  }
  if fraction.is_empty() {
    raise InvalidInput(line, "missing fractional digits after decimal point")
  }
  let seconds = if whole.is_empty() {
    0
  } else {
    read_decimal(whole, 2147483, line, "seconds")
  }
  let mut place = 100
  let mut ms = 0
  let mut rounded = false
  for ch in fraction {
    if !ch.is_ascii_digit() {
      raise InvalidInput(line, "invalid fractional seconds")
    }
    let digit = ch.to_int() - '0'.to_int()
    if place > 0 {
      ms += digit * place
      place = place / 10
    } else if !rounded {
      if digit >= 5 {
        ms += 1
      }
      rounded = true
    }
  }
  checked_millis(seconds, ms, line)
}
