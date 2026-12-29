///|
test "diagnostics never leave a partial table or drop a later good table" {
  let bad =
    #|<Table ID="bad" TableType="XY" XFormat="numbers" YFormat="replicates">
    #|<XColumn><Subcolumn><d>1</d></Subcolumn></XColumn>
    #|<YColumn><Subcolumn><d>13</d></Subcolumn></YColumn>
    #|<YColumn><Subcolumn><d>21</d><d Excluded="no">35</d></Subcolumn></YColumn>
    #|</Table>
  let r = report_for(
    bad + sample_table("replicates", "<Subcolumn><d>4</d></Subcolumn>"),
  )
  assert_eq(r.tables[0].status, "invalid")
  assert_eq(r.cells.length(), 1)
  assert_eq(r.cells[0].raw, "4")
  assert_eq(r.cells[0].table_no, 2)
  assert_eq(r.diagnostics[0].code, "INVALID_EXCLUDED")
  assert_true(
    r.diagnostics[0].describe().contains("table #1 [bad] Y2 subcolumn 1 row 2"),
  )
}

///|
test "an invalid shape, an unsupported X format, and no rows are different" {
  let doc =
    #|<Table ID="bad" TableType="XY" XFormat="numbers" YFormat="replicates" Replicates="2">
    #|<XColumn><Subcolumn><d>1</d></Subcolumn></XColumn>
    #|<YColumn><Subcolumn><d>1</d></Subcolumn></YColumn></Table>
    #|<Table ID="date" TableType="XY" XFormat="date" YFormat="SDN"/>
    #|<Table ID="none" TableType="XY" XFormat="numbers" YFormat="SDN">
    #|<XColumn><Subcolumn/></XColumn></Table>
  let r = report_for(doc)
  assert_eq(r.exit_code(), 2)
  assert_eq(
    r.diagnostics.map(d => d.code).join(","),
    "COLUMN_MISMATCH,UNSUPPORTED_X_FORMAT,NO_DATA",
  )
  assert_eq(r.cells.length(), 0)
}

///|
test "sequence warnings retain distinct tables and do not prevent output" {
  let one = sample_table("replicates", "<Subcolumn><d>2</d></Subcolumn>")
  let refs = "<TableSequence><Ref ID=\"Table0\"/><Ref ID=\"Table0\"/><Ref ID=\"ghost\"/></TableSequence>"
  let r = report_for(refs + one)
  assert_eq(r.tables[0].sequence_no, None)
  assert_eq(r.diagnostics.length(), 2)
  assert_eq(r.diagnostics[0].code, "SEQUENCE_WARNING")
  assert_eq(r.exit_code(), 0)
  let pair = report_for(one + one)
  assert_eq(pair.tables.length(), 2)
  assert_eq(pair.cells[1].table_no, 2)
  assert_eq(pair.exit_code(), 0)
  assert_eq(pair.diagnostics.length(), 2)
}

///|
test "malformed, unsupported, empty and ambiguous documents fail explicitly" {
  let body = sample_doc("")
  for
    (input, code) in [
      ("<invalid>", "INVALID_XML"),
      ("<!DOCTYPE GraphPadPrismFile>" + body, "INVALID_XML"),
      ("<GraphPadPrismFile xmlns=\"urn:unknown\"/>", "UNSUPPORTED_FILE"),
      (body, "NO_TABLES"),
      (
        "<s:stylesheet xmlns:s=\"" +
        XslNs +
        "\">" +
        body +
        body +
        "</s:stylesheet>",
        "UNSUPPORTED_FILE",
      ),
    ] {
    guard parse(input, file="input.pzfx") is Err(d) else { fail(code) }
    assert_eq(d.code, code)
    assert_eq(d.file, "input.pzfx")
  }
}

///|
test "inconsistent X exclusion and malformed subcolumn count" {
  let input =
    #|<Table ID="T" TableType="XY" XFormat="numbers" YFormat="replicates">
    #|<XColumn><Subcolumn><d>1</d></Subcolumn></XColumn>
    #|<XAdvancedColumn><Subcolumn><d Excluded="true">1</d></Subcolumn></XAdvancedColumn>
    #|<YColumn><Subcolumn><d>3</d></Subcolumn></YColumn></Table>
  let r = report_for(input)
  assert_eq(r.diagnostics[0].code, "X_CONFLICT")
  assert_eq(r.diagnostics[0].row, Some(1))
  let wrong = input.replace(old="<YColumn>", new="<YColumn Subcolumns=\"2\">")
  let r = report_for(wrong)
  assert_eq(r.diagnostics[0].code, "COLUMN_MISMATCH")
  assert_eq(r.diagnostics[0].series_no, Some(1))
}
