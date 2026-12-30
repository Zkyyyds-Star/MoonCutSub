///|
fn check_srt_error(input : String, at_line : Int32) -> Unit raise {
  let problem = try {
    ignore(parse_srt(input))
    None
  } catch {
    InvalidInput(line, why) => Some((line, why))
  }
  guard problem is Some((line, why)) else {
    fail("expected an SRT error on line \{at_line}")
  }
  assert_eq(line, at_line)
  assert_false(why.is_empty())
}

///|
fn check_csv_error(input : String, at_line : Int32) -> Unit raise {
  let problem = try {
    ignore(parse_cuts(input))
    None
  } catch {
    InvalidInput(line, why) => Some((line, why))
  }
  guard problem is Some((line, why)) else {
    fail("expected a CSV error on line \{at_line}")
  }
  assert_eq(line, at_line)
  assert_false(why.is_empty())
}

///|
test "SRT: a blank export contains zero cues" {
  assert_true(parse_srt("").is_empty())
  assert_true(parse_srt("\uFEFF \t\r\n\r\n").is_empty())
}

///|
test "SRT: BOM, CRLF, tabs, line breaks, and text whitespace" {
  let raw = "\uFEFF07\r\n00:00:00,012\t-->\t01:02:03,004\r\n  渔舟 🎣  \r\nA --> B\r\n"
  let cues = parse_srt(raw)
  assert_eq(cues.length(), 1)
  assert_eq(cues[0].id, 7)
  assert_eq(cues[0].start_ms, 12)
  assert_eq(cues[0].end_ms, 3723004)
  assert_eq(cues[0].text, "  渔舟 🎣  \nA --> B")
}

///|
test "SRT: duplicate IDs and unsorted cues remain in original order" {
  let raw = "\r9\r00:00:06.000-->00:00:09.750\rA\r \r\r9\r00:00:00,000 --> 00:00:01,000\rB"
  let cues = parse_srt(raw)
  assert_eq(cues.length(), 2)
  assert_eq(cues[0].id, cues[1].id)
  assert_eq(cues[0].end_ms, 9750)
  assert_eq(cues[1].text, "B")
}

///|
test "SRT: accept last representable millisecond and reject the next" {
  let input = "2147483647\n596:31:23,646 --> 596:31:23,647\n满"
  let cue = parse_srt(input)[0]
  assert_eq(cue.id, 2147483647)
  assert_eq(cue.end_ms, 2147483647)
  check_srt_error("1\n00:00:00,000 --> 596:31:23,648\nx", 2)
}

///|
test "SRT: errors index physical rows across blank lines" {
  check_srt_error(
    "\uFEFF\r\n3\r\n00:00:00,007 --> 00:00:00,008\r\nA\r\nB\r\n\r\n  \r\n9\r\nbad\r\nC",
    9,
  )
}

///|
test "SRT: identifiers must be representable ASCII integers" {
  for id in ["-1", "+8", "９", "x", "2147483648", "999999999999999999999999"] {
    check_srt_error("\{id}\n00:00:00,000 --> 00:00:01,000\nx", 1)
  }
}

///|
test "SRT: reject incomplete blocks and NUL in text" {
  check_srt_error("1", 1)
  check_srt_error("1\n00:00:00,000 --> 00:00:01,000", 2)
  check_srt_error("1\n00:00:00,000 --> 00:00:01,000\n  \n", 2)
  check_srt_error("1\n00:00:00,000 --> 00:00:01,000\nA\u0000B", 3)
}

///|
test "SRT: do not swallow a missing block delimiter as body text" {
  check_srt_error(
    "1\n00:00:00,000 --> 00:00:01,000\none\n2\n00:00:01,000 --> 00:00:02,000\ntwo",
    4,
  )
  let cues = parse_srt("1\n00:00:00,000 --> 00:00:01,000\n2\nleft --> right")
  assert_eq(cues[0].text, "2\nleft --> right")
}

///|
test "SRT: detect a second timing row even when the pasted cue lost its ID" {
  let first = "1\n00:00:00,000 --> 00:00:01,000\n"
  let orphan = "00:00:02,000 --> 00:00:03,000\nBye"
  check_srt_error(first + "Hello\n" + orphan, 4)
  check_srt_error(first + orphan, 3)
  check_srt_error(first + "Hello\n2A\n" + orphan, 5)
  check_srt_error(
    "\uFEFF\r\n7\r\n00:00:00.000 --> 00:00:01.000\r\n第一句\r\n  00:00:02.000-->00:00:03.000  \r\n第二句",
    5,
  )
}

///|
test "SRT: ordinary arrows in dialogue are still text" {
  let text = "A --> B\n00:00:02,000 --> next step\n2\nleft --> right"
  let cues = parse_srt("1\n00:00:00,000 --> 00:00:01,000\n" + text)
  assert_eq(cues.length(), 1)
  assert_eq(cues[0].text, text)
}

///|
test "SRT: times must be complete and within minute and second bounds" {
  for
    invalid in [
      "0:00:00,001", "00:00:00,01", "00:60:00,000", "00:00:60,000", "00:XX:00,123",
      "00:00:00:000", "00:00:00,77a", "00:00:00,100X", "597:00:00,000", "0", "",
    ] {
    check_srt_error("1\n00:00:00,000 --> \{invalid}\nx", 2)
  }
}

///|
test "SRT: no zero or negative duration or missing arrow" {
  for
    row in [
      "00:00:00,001 --> 00:00:00,001", "00:00:01,000 --> 00:00:00,999", "00:00:01,000 -> 00:00:02,000",
    ] {
    check_srt_error("1\n\{row}\nx", 2)
  }
}

///|
test "CSV: keep source order and keep every replay" {
  let cuts = parse_cuts("15,25\n0,2\n15,25")
  assert_eq(cuts.length(), 3)
  assert_eq(cuts[0].start_ms, 15000)
  assert_eq(cuts[1].start_ms, 0)
  assert_eq(cuts[2].start_ms, 15000)
  assert_eq(cuts[2].end_ms, 25000)
  assert_eq(cuts[2].line, 3)
}

///|
test "CSV: optional header, extra columns, empty start and quoted tags" {
  let list = "\uFEFF\r\n\"Start\",END,Name,tag\r\n,56.9568,\"他说\"\"开始, 现在\"\"\",x\r\n  \r\n\"70\", \"842.33\" ,other,\"1,2\""
  let cuts = parse_cuts(list)
  assert_eq(cuts.length(), 2)
  assert_eq(cuts[0].start_ms, 0)
  assert_eq(cuts[0].end_ms, 56957)
  assert_eq(cuts[0].line, 3)
  assert_eq(cuts[1].start_ms, 70000)
  assert_eq(cuts[1].end_ms, 842330)
  assert_eq(cuts[1].line, 5)
}

///|
test "CSV: embedded newline in quoted label does not create another clip" {
  let list = "Start,End,Name\n0,1,\"first\n\nlast\"\n1,2,B\n"
  let cuts = parse_cuts(list)
  assert_eq(cuts.length(), 2)
  assert_eq(cuts[0].line, 2)
  assert_eq(cuts[1].line, 5)
  check_csv_error(list + "1,foo,B", 6)
}

///|
test "CSV: exact decimal rounding including second carry" {
  let cuts = parse_cuts(".00049999999,.0005\n0.9995,1.2344999999\n1.2345,2.3")
  assert_eq(cuts[0].start_ms, 0)
  assert_eq(cuts[0].end_ms, 1)
  assert_eq(cuts[1].start_ms, 1000)
  assert_eq(cuts[1].end_ms, 1234)
  assert_eq(cuts[2].start_ms, 1235)
  assert_eq(cuts[2].end_ms, 2300)
}

///|
test "CSV: a submillisecond range may collapse after rounding" {
  check_csv_error("1.0001,1.0004", 1)
  check_csv_error("1.9995,2", 1)
  check_csv_error("0,1\n3,2", 2)
}

///|
test "CSV: only the start column defaults missing seconds to zero" {
  assert_eq(parse_cuts(",1")[0].start_ms, 0)
  let empty = ""
  let problem = try {
    ignore(csv_millis(empty[:], 7))
    None
  } catch {
    InvalidInput(line, why) => Some((line, why))
  }
  assert_eq(problem, Some((7, "missing seconds")))
}

///|
test "CSV: a marker cannot imply an unknown duration" {
  for row in ["2,,chapter", "2,undefined,chapter", "2,", ",", "1"] {
    check_csv_error("Start,End\n\{row}", 2)
  }
}

///|
test "CSV: empty, headers only, and repeated headers" {
  check_csv_error("", 1)
  check_csv_error(" \nStart,End,Name\n", 2)
  check_csv_error("Start,End\n0,1\nstart,end", 3)
}

///|
test "CSV: reject malformed decimal and non-second timestamp syntax" {
  for
    number in [
      "-1", "+1", "NaN", "1e4", "1..2", ".", "2.", "1.12345a", "2:30", "1 2", "四",
    ] {
    check_csv_error("0,\{number}", 1)
  }
}

///|
test "CSV: timestamp and accumulated duration overflow are separate errors" {
  let cuts = parse_cuts("0,2147483\n0,.6474999")
  assert_eq(cuts[0].end_ms + cuts[1].end_ms, 2147483647)
  check_csv_error("0,2147483.6475", 1)
  check_csv_error("0,2147484", 1)
  check_csv_error("0,2147483.647\n0,.001", 2)
}

///|
test "CSV: malformed quote placement fails even in labels" {
  check_csv_error("0,1,he\"llo", 1)
  check_csv_error("0,1,\"hello\"world", 1)
  check_csv_error("0,1,\"hello\" \"abc\"", 1)
  check_csv_error("0,1,a\n1,2,\"hello\nworld", 2)
  check_csv_error("0,1,\"hello\nworld\"oops", 2)
  check_csv_error("0,1,hel\u0000lo", 1)
}
