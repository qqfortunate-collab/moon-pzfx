///|
let usage : String =
  #|moon-pzfx <input.pzfx> --out <directory> [--format both|csv|json]
  #|
  #|Read legacy numeric XY tables. The default writes tables.csv, cells.csv
  #|and report.json. Existing output files are never overwritten.
  #|Exit 0: complete. Exit 1: input, usage or output error. Exit 2: tables skipped.

///|
priv struct Args {
  input : String
  out : String
  format : String
}

///|
fn arguments(args : Array[String]) -> Args? {
  if args.is_empty() || args[0].is_empty() {
    return None
  }
  let mut out = ""
  let mut format = ""
  let mut i = 1
  while i < args.length() {
    guard args.get(i + 1) is Some(value) else { return None }
    if value.is_empty() || value.has_prefix("--") {
      return None
    }
    match args[i] {
      "--out" if out.is_empty() => out = value
      "--format" if format.is_empty() => {
        if !(value is ("both" | "csv" | "json")) {
          return None
        }
        format = value
      }
      _ => return None
    }
    i += 2
  }
  if out.is_empty() {
    return None
  }
  Some({
    input: args[0],
    out,
    format: if format.is_empty() {
      "both"
    } else {
      format
    },
  })
}

///|
fn run(args : Array[String]) -> Int32 {
  if args is ["--help"] || args is ["-h"] {
    println(usage)
    return 0
  }
  guard arguments(args) is Some(opts) else {
    stderr("USAGE: " + usage)
    return 1
  }
  let file = file_name(opts.input)
  if !file.to_lower().has_suffix(".pzfx") {
    stderr("\{file} UNSUPPORTED_FILE: expected a legacy .pzfx file")
    return 1
  }
  let mut failed = false
  let input = read_utf8(opts.input, (code, message) => {
    failed = true
    stderr("\{file} \{code}: \{message}")
  })
  if failed {
    return 1
  }
  let report = match @pzfx.parse(input, file~) {
    Err(d) => {
      stderr(d.describe())
      return 1
    }
    Ok(r) => r
  }
  for d in report.diagnostics {
    stderr(d.describe())
  }
  let csv = opts.format != "json"
  let result = write_outputs(
    opts.out,
    if csv {
      report.tables_csv()
    } else {
      ""
    },
    if csv {
      report.cells_csv()
    } else {
      ""
    },
    if opts.format != "csv" {
      report.json_text()
    } else {
      ""
    },
  )
  if !result.is_empty() {
    stderr("\{file} OUTPUT_IO: \{result}")
    return 1
  }
  let skipped = report.tables.filter(t => t.status != "ok").length()
  println(
    "\{file}: \{report.tables.length()} tables, \{skipped} skipped, \{report.cells.length()} Y positions",
  )
  report.exit_code()
}

///|
fn main {
  set_status(run(Array::makei(argc(), arg)))
}
