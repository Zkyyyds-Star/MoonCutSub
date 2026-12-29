///|
/// The browser keeps the text locally for side-by-side inspection. Only
/// the nested report may be saved, using the same schema as the CLI.
#export_name("inspectEdit")
pub fn inspect_edit(
  source_srt : String,
  keep_csv : String,
  edited_srt : String,
  tolerance_ms : Int32,
) -> String {
  let mut part = "source"
  try {
    let source = @mooncutsub.parse_srt(source_srt)
    part = "keep"
    let clips = @mooncutsub.parse_cuts(keep_csv)
    part = "edited"
    let edited = @mooncutsub.parse_srt(edited_srt)
    part = "keep"
    let report = @mooncutsub.audit(source, clips, edited, tolerance_ms~)
    let mut duration = 0
    for clip in clips {
      duration += clip.end_ms - clip.start_ms
    }
    let original = @json.to_json(source.map(c => c.text)).stringify()
    let actual = @json.to_json(edited.map(c => c.text)).stringify()
    (
      $|{"source":\{original},"edited":\{actual},"duration":\{duration},
      $|"clips":\{clips.length()},"report":\{report.json_string()}}
    )
  } catch {
    @mooncutsub.InvalidInput(line, reason) => {
      let message = @json.to_json(reason).stringify()
      (
        $|{"error":\{message},"part":"\{part}","line":\{line}}
      )
    }
  }
}
