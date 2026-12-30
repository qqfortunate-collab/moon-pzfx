///|
test "CSV doubles quotes, quotes commas and newlines, and preserves spaces" {
  let out = StringBuilder()
  csv_row(out, ["", "  x", "µM", "a\"b", "0,5", "\n", "\r", ""])
  assert_eq(out.to_string(), ",  x,µM,\"a\"\"b\",\"0,5\",\"\n\",\"\r\",\r\n")
}

///|
test "JSON preserves types and emits missing sequence numbers as null" {
  let t = sample_table(
    "replicates", "<Subcolumn><d Excluded=\"1\">0,5</d></Subcolumn>",
  )
  let r = report_for(t)
  let text = r.json_text()
  assert_true(text.contains("\"sequence_no\":null"))
  assert_true(text.contains("\"table_no\":1"))
  assert_true(text.contains("\"raw\":\"0,5\""))
  assert_true(text.contains("\"excluded\":true"))
  assert_true(text.contains("\"diagnostics\":[]"))
}

///|
test "an unsupported table is inventoried without fabricated Y data" {
  let r = report_for("<Table ID=\"T\" TableType=\"Contingency\"/>")
  assert_true(
    r.tables_csv().contains("unsupported,UNSUPPORTED_TABLE_TYPE,0,,\r\n"),
  )
  assert_true(r.cells_csv().has_suffix(",state,excluded\r\n"))
  assert_true(r.json_text().contains("\"empty_y\":null"))
}

///|
#cfg(target="js")
test "XY-only export matches both frozen CSV fixtures byte for byte" {
  let combined : Report = { tables: [], cells: [], diagnostics: [], }
  for
    file in [
      "c1.pzfx", "c3.pzfx", "c6.pzfx", "c7.pzfx", "viability.pzfx", "viability-ic50.pzfx",
    ] {
    guard parse(fixture("tables/" + file), file~, xy_only=true) is Ok(r) else {
      fail(file)
    }
    combined.tables.append(r.tables[:])
    combined.cells.append(r.cells[:])
  }
  assert_true(combined.tables_csv() == fixture("expected/tables.csv"))
  assert_true(combined.cells_csv() == fixture("expected/cells.csv"))
}
