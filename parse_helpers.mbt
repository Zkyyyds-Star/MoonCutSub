///|
/// Only an initial U+FEFF is a BOM. Keep all physical lines (including blank
/// ones) so that errors and clip origins refer to the editor's source file.
fn input_lines(input : String) -> Iter[StringView] {
  let normalized = input
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
  let body = match normalized.strip_prefix("\uFEFF") {
    Some(rest) => rest
    None => normalized[:]
  }
  body.split("\n")
}

///|
/// Accumulate ASCII decimal digits only. Check *before* multiplying so neither
/// long identifiers nor malformed timestamps can silently wrap an Int.
fn read_decimal(
  field : StringView,
  limit : Int32,
  line : Int32,
  label : String,
) -> Int32 raise InputError {
  if field.is_empty() {
    raise InvalidInput(line, "missing \{label}")
  }
  let mut value = 0
  for ch in field {
    if !ch.is_ascii_digit() {
      raise InvalidInput(line, "invalid \{label}: expected decimal digits")
    }
    let digit = ch.to_int() - '0'.to_int()
    if value > limit / 10 || (value == limit / 10 && digit > limit % 10) {
      raise InvalidInput(line, "\{label} is out of range")
    }
    value = value * 10 + digit
  }
  value
}

///|
/// The boundary value is 596:31:23,647. A rounded fraction of 1000 is valid
/// when it can be carried into the next second.
fn checked_millis(
  seconds : Int32,
  fraction : Int32,
  line : Int32,
) -> Int32 raise InputError {
  if seconds > (2147483647 - fraction) / 1000 {
    raise InvalidInput(line, "timestamp exceeds 2147483647 milliseconds")
  }
  seconds * 1000 + fraction
}
