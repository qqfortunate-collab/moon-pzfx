///|
/// Node.js is used only for reading the checked-in fixtures during JS tests.
#cfg(target="js")
extern "js" fn fixture(path : String) -> String =
  #| path => process.getBuiltinModule("node:fs").readFileSync("fixtures/" + path, "utf8")

///|
#cfg(target="js")
test "XY-only baseline: six public files, 17 tables and 717 Y positions" {
  let mut rows = 0
  let mut total = 0
  let mut skipped = 0
  let mut blank = 0
  let mut comma = 0
  for
    (file, count) in [
      ("c1.pzfx", 99),
      ("c3.pzfx", 99),
      ("c6.pzfx", 99),
      ("c7.pzfx", 99),
      ("viability.pzfx", 216),
      ("viability-ic50.pzfx", 105),
    ] {
    guard parse(fixture("tables/" + file), file~, xy_only=true) is Ok(r) else {
      fail(file)
    }
    assert_eq(r.cells.length(), count)
    for c in r.cells {
      if c.state == "empty" {
        blank += 1
      }
      if c.raw.contains(",") {
        comma += 1
      }
    }
    if file == "viability.pzfx" {
      assert_eq(r.tables[5].table_id, "Table53")
      assert_eq(r.tables[6].table_id, "Table54")
      assert_eq(r.tables[7].output_rows, 45)
      assert_eq(r.diagnostics.length(), 2)
    } else {
      assert_eq(r.exit_code(), 0)
    }
    total += r.tables.length()
    skipped += r.diagnostics.length()
    rows += r.cells.length()
  }
  assert_eq(total, 17)
  assert_eq(skipped, 2)
  assert_eq(rows, 717)
  assert_eq(blank, 7)
  assert_eq(comma, 269)
}

///|
#cfg(target="js")
test "seven synthetic edge cases retain 11 positions" {
  guard parse(fixture("synthetic/edge.pzfx")) is Ok(r) else { fail("edge") }
  assert_eq(r.tables.length(), 7)
  assert_eq(r.cells.length(), 11)
  assert_eq(
    r.diagnostics.map(d => d.code).join("|"),
    "UNSUPPORTED_Y_FORMAT|COLUMN_MISMATCH|X_CONFLICT|INVALID_EXCLUDED",
  )
  assert_eq(r.cells[0].series_title, "A, \"B\"")
  assert_eq(r.cells[3].state, "missing")
  assert_eq(r.cells[5].state, "empty")
  assert_true(r.cells[7].excluded)
}
