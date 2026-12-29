///|
fn sample_doc(body : String) -> String {
  "<GraphPadPrismFile xmlns=\"" +
  PrismNs +
  "\">" +
  body +
  "</GraphPadPrismFile>"
}

///|
fn sample_table(format : String, data : String) -> String {
  "<Table ID=\"Table0\" TableType=\"XY\" XFormat=\"numbers\" YFormat=\"" +
  format +
  "\"><XColumn><Subcolumn><d>1</d></Subcolumn></XColumn>" +
  "<YColumn>" +
  data +
  "</YColumn></Table>"
}

///|
fn report_for(body : String) -> Report raise {
  match parse(sample_doc(body), file="file.pzfx") {
    Ok(r) => r
    Err(d) => fail(d.message)
  }
}

///|
test "column roles are derived from YFormat, not width" {
  let two = "<Subcolumn><d>5</d></Subcolumn><Subcolumn><d>1.0</d></Subcolumn>"
  let three = two + "<Subcolumn><d>3</d></Subcolumn>"
  for
    (name, data, roles) in [
      ("replicates", three, "replicate|replicate|replicate"),
      ("SDN", three, "mean|sd|n"),
      ("SEN", three, "mean|sem|n"),
      ("SD", two, "mean|sd"),
      ("SE", two, "mean|sem"),
    ] {
    let r = report_for(sample_table(name, data))
    assert_eq(r.exit_code(), 0)
    assert_eq(r.tables[0].roles, roles)
    assert_eq(r.cells.map(c => c.role).join("|"), roles)
  }
}

///|
test "true and false flags, whitespace, trailing gaps, and literal zero" {
  let data =
    #|<Subcolumn><d Excluded="0">0</d><d Excluded="true">0,210</d><d>   </d></Subcolumn>
    #|<Subcolumn><d Excluded="false">1.00</d><d/></Subcolumn>
  let r = report_for(sample_table("replicates", data))
  assert_eq(r.cells.length(), 6)
  assert_eq(r.cells[0].raw, "0")
  assert_false(r.cells[0].excluded)
  assert_eq(r.cells[1].raw, "1.00")
  assert_eq(r.cells[2].raw, "0,210")
  assert_true(r.cells[2].excluded)
  assert_eq(r.cells[3].state, "empty")
  assert_eq(r.cells[4].state, "empty")
  assert_eq(r.cells[5].state, "missing")
  assert_eq(r.cells[5].x_state, "missing")
  assert_eq(r.tables[0].empty_y, Some(3))
  assert_eq(r.tables[0].excluded_y, Some(1))
}

///|
test "row titles, advanced-only X and individual subcolumn captions" {
  let input =
    #|<Table ID="T" TableType="XY" XFormat="numbers" YFormat="replicates">
    #|<XAdvancedColumn><Title>Time</Title><Subcolumn><d>3</d></Subcolumn></XAdvancedColumn>
    #|<RowTitlesColumn><Subcolumn><d>r<B>1</B></d></Subcolumn></RowTitlesColumn>
    #|<SubColumnTitles OwnSet="1"><Subcolumn><d>First</d><d>Second</d></Subcolumn></SubColumnTitles>
    #|<YColumn><Subcolumn><d>1</d></Subcolumn></YColumn>
    #|<YColumn><Subcolumn><d>2</d></Subcolumn></YColumn></Table>
  let r = report_for(input)
  assert_eq(r.tables[0].x_title, "Time")
  assert_eq(r.cells[0].row_title, "r1")
  assert_eq(r.cells[0].sub_title, "First")
  assert_eq(r.cells[1].sub_title, "Second")
}

///|
test "the metadata order is distinct from document order" {
  let input =
    #|<TableSequence><Ref ID="B"/><Ref ID="A"/></TableSequence>
    #|<Table ID="A" TableType="OneWay"/><HugeTable ID="B"/>
  let r = report_for(input)
  assert_eq(r.tables[0].sequence_no, Some(2))
  assert_eq(r.tables[1].sequence_no, Some(1))
  assert_eq(r.tables[0].table_no, 1)
  assert_eq(r.exit_code(), 2)
}
