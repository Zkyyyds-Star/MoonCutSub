///|
/// Keep host-specific file access here. Never split the arguments on spaces
/// or send paths through a shell. Limit the read itself, not just the stat.
extern "js" fn read_utf8(path : String, limit : Int32) -> FixedArray[String] =
  #| (path, limit) => {
  #|   try {
  #|     if (!process.getBuiltinModule) return ['Node.js 22.3+ required', ''];
  #|     const fs = process.getBuiltinModule('fs');
  #|     const fd = fs.openSync(path, fs.constants.O_RDONLY | fs.constants.O_NONBLOCK);
  #|     try {
  #|       const info = fs.fstatSync(fd);
  #|       if (!info.isFile()) return ['expected a regular file', ''];
  #|       if (info.size > limit) return ['file exceeds 16 MiB', ''];
  #|       const data = Buffer.alloc(info.size + 1);
  #|       let n = 0;
  #|       while (n < data.length) {
  #|         const count = fs.readSync(fd, data, n, data.length - n, null);
  #|         if (count === 0) break;
  #|         n += count;
  #|       }
  #|       if (n !== info.size) return ['file changed during read', ''];
  #|       const decoder = new TextDecoder('utf-8', {fatal:true, ignoreBOM:true});
  #|       try {
  #|         return ['', decoder.decode(data.subarray(0, n))];
  #|       } catch {
  #|         // Rerun the strict decoder by physical line only for invalid files.
  #|         let start = 0, line = 1;
  #|         for (let i = 0; i <= n; i++) {
  #|           if (i < n && data[i] !== 10 && data[i] !== 13) continue;
  #|           try { decoder.decode(data.subarray(start, i)); }
  #|           catch { return ['line ' + line + ': invalid UTF-8 input', '']; }
  #|           if (data[i] === 13 && data[i+1] === 10) i++;
  #|           start = i + 1;
  #|           line++;
  #|         }
  #|         return ['invalid UTF-8 input', ''];
  #|       }
  #|     } finally {
  #|       fs.closeSync(fd);
  #|     }
  #|   } catch (error) {
  #|     return [error.code || error.message, ''];
  #|   }
  #| }

///|
extern "js" fn stderr(message : String) -> Unit =
  #| (msg) => console.error(msg)

///|
/// Let piped output drain before Node terminates, even for long JSON reports.
extern "js" fn set_status(code : Int32) -> Unit =
  #| (code) => { process.exitCode = code; }

///|
priv suberror CliError {
  Usage(String)
  Input(String)
}

///|
priv struct Options {
  source : String
  cuts : String
  edited : String
  tolerance : Int32
  json : Bool
}

///|
fn usage() -> String {
  (
    #|MoonCutSub | Check an exported subtitle track against the actual cut.
    #|
    #|Usage: node main.js SOURCE.srt KEEP.csv EDITED.srt --seconds [--json] [--tolerance-ms N]
    #|
    #|  --seconds          Required. The first two CSV fields are start and end
    #|                     seconds, one retained range per row in playback order.
    #|  --json             Write the machine-readable report instead of plain text.
    #|  --tolerance-ms N   Accept a timing difference of up to N ms (default 0).
    #|  -h, --help         Show this help.
    #|  --                 Treat all following arguments as file paths.
    #|
    #|Node.js 22.3+; UTF-8 only, up to 16 MiB per file. No input files are modified.
    #|Exit codes: 0 clean, 1 differences or review needed, 2 usage or input error.
  )
}

///|
fn parse_tolerance(raw : String) -> Int32 raise CliError {
  if raw.is_empty() {
    raise Usage("--tolerance-ms requires a non-negative integer")
  }
  let mut n = 0
  for ch in raw {
    if !ch.is_ascii_digit() {
      raise Usage("--tolerance-ms requires a non-negative integer")
    }
    let d = ch.to_int() - '0'.to_int()
    if n > (2147483647 - d) / 10 {
      raise Usage("--tolerance-ms value is too large")
    }
    n = n * 10 + d
  }
  n
}

///|
fn options(args : ArrayView[String]) -> Options? raise CliError {
  let paths : Array[String] = []
  let mut seconds = false
  let mut json = false
  let mut tolerance : Int32? = None
  let mut positional = false
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    i += 1
    if positional {
      paths.push(arg)
      continue
    }
    match arg {
      "-h" | "--help" => return None
      "--" => positional = true
      "--seconds" => {
        if seconds {
          raise Usage("duplicate --seconds")
        }
        seconds = true
      }
      "--json" => {
        if json {
          raise Usage("duplicate --json")
        }
        json = true
      }
      "--tolerance-ms" => {
        if tolerance is Some(_) {
          raise Usage("duplicate --tolerance-ms")
        }
        if i == args.length() {
          raise Usage("--tolerance-ms requires a non-negative integer")
        }
        tolerance = Some(parse_tolerance(args[i]))
        i += 1
      }
      _ => {
        if arg.has_prefix("-") {
          raise Usage("unknown option: \{arg}")
        }
        paths.push(arg)
      }
    }
  }
  if paths.length() != 3 {
    raise Usage("expected three input paths: SOURCE.srt KEEP.csv EDITED.srt")
  }
  if !seconds {
    raise Usage("confirm that KEEP.csv uses seconds with --seconds")
  }
  Some({
    source: paths[0],
    cuts: paths[1],
    edited: paths[2],
    tolerance: tolerance.unwrap_or(0),
    json,
  })
}

///|
fn[T] load_input(
  path : String,
  parse : (String) -> T raise @mooncutsub.InputError,
) -> T raise CliError {
  let result = read_utf8(path, 16 * 1024 * 1024)
  if !result[0].is_empty() {
    raise Input("\{path}: \{result[0]}")
  }
  parse(result[1]) catch {
    @mooncutsub.InvalidInput(line, reason) =>
      raise Input("\{path}:\{line}: \{reason}")
  }
}

///|
fn run(args : ArrayView[String]) -> Int32 raise CliError {
  guard options(args) is Some(opts) else {
    println(usage())
    return 0
  }
  let source = load_input(opts.source, @mooncutsub.parse_srt)
  let clips = load_input(opts.cuts, @mooncutsub.parse_cuts)
  let edited = load_input(opts.edited, @mooncutsub.parse_srt)
  // The parsers already enforce valid cues and the CLI ensures nonnegative
  // tolerance. Projection limits point to the offending row in the keep list.
  let report = @mooncutsub.audit(
    source,
    clips,
    edited,
    tolerance_ms=opts.tolerance,
  ) catch {
    @mooncutsub.InvalidInput(line, reason) =>
      raise Input("\{opts.cuts}:\{line}: \{reason}")
  }
  println(if opts.json { report.json_string() } else { report.render() })
  if report.is_clean() {
    0
  } else {
    1
  }
}

///|
fn main {
  let status = run(@env.args()[2:]) catch {
    Usage(message) => {
      stderr("MoonCutSub: \{message}\n\{usage()}")
      2
    }
    Input(message) => {
      stderr("MoonCutSub: \{message}")
      2
    }
  }
  set_status(status)
}
