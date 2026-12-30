///|
test "OneWay keeps group headings, ragged rows, explicit blanks, and exclusions" {
  let source =
    #|<Table ID="groups" TableType="OneWay" XFormat="none">
    #|<RowTitlesColumn><Subcolumn><d>First</d><d>Second</d></Subcolumn></RowTitlesColumn>
    #|<YColumn Subcolumns="1"><Title>A</Title><Subcolumn><d>0,5</d><d/></Subcolumn></YColumn>
    #|<YColumn Subcolumns="1"><Title><B>B</B></Title><Subcolumn><d Excluded="1">0</d></Subcolumn></YColumn>
    #|</Table>
  let r = report_for(source)
  assert_eq(r.exit_code(), 0)
  assert_eq(r.tables[0].y_format, "")
  assert_eq(r.tables[0].width, Some(1))
  assert_eq(r.tables[0].empty_y, Some(2))
  assert_eq(r.tables[0].excluded_y, Some(1))
  assert_eq(r.cells.map(c => c.series_title).join("|"), "A|B|A|B")
  assert_eq(
    r.cells.map(c => c.row_title).join("|"),
    "First|First|Second|Second",
  )
  assert_eq(r.cells.map(c => c.raw).join("|"), "0,5|0||")
  assert_eq(r.cells.map(c => c.state).join("|"), "value|value|empty|missing")
  for c in r.cells {
    assert_eq(c.role, "value")
    assert_eq(c.x_raw, "")
    assert_eq(c.x_state, "missing")
    assert_false(c.x_excluded)
  }
}

///|
test "OneWay without a proven single-column layout cannot masquerade as raw observations" {
  let y = "<YColumn><Subcolumn><d>2</d></Subcolumn></YColumn>"
  let start = "<Table ID=\"C\" TableType=\"OneWay\" XFormat=\"none\""
  let x = "<XColumn><Subcolumn><d>3</d></Subcolumn></XColumn>"
  let extra = "<YColumn><Subcolumn><d>1</d></Subcolumn><Subcolumn><d>2</d></Subcolumn></YColumn>"
  for
    (content, code) in [
      (" YFormat=\"SD\">" + y, "UNSUPPORTED_Y_FORMAT"),
      (">" + extra, "COLUMN_MISMATCH"),
      (">" + x + y, "UNSUPPORTED_X_FORMAT"),
      (
        ">" +
        "<YColumn><Subcolumn><d Excluded=\"?\">5</d></Subcolumn></YColumn>",
        "INVALID_EXCLUDED",
      ),
    ] {
    let r = report_for(start + content + "</Table>")
    assert_eq(r.exit_code(), 2)
    assert_eq(r.diagnostics[0].code, code)
    assert_eq(r.cells.length(), 0)
  }
}

///|
#cfg(target="js")
test "default mode reads all eight public tables, including both OneWay tables" {
  let file = "viability.pzfx"
  guard parse(fixture("tables/" + file), file~) is Ok(r) else { fail(file) }
  assert_eq(r.exit_code(), 0)
  assert_eq(r.tables.length(), 8)
  assert_eq(r.cells.length(), 246)
  for idx in [5, 6] {
    assert_eq(r.tables[idx].table_type, "OneWay")
    assert_eq(r.tables[idx].output_rows, 15)
    assert_eq(r.tables[idx].roles, "value")
  }
  let group = r.cells.filter(c => c.table_id == "Table54")
  assert_eq(group[0].series_title, "Control")
  assert_eq(group[0].raw, "217,332735")
  assert_eq(group[14].series_no, 5)
  assert_eq(group[14].row, 3)
  assert_eq(r.cells[r.cells.length() - 1].table_id, "Table59")
}
