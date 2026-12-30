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

///|
test "typed XML attributes accept padded integers and boolean whitespace" {
  let input =
    #|<Table ID="X" TableType="XY" XFormat="numbers" YFormat="replicates" Replicates=" +02 ">
    #|<XColumn Subcolumns="01"><Subcolumn><d Excluded=" 1 "> 1.0 </d></Subcolumn></XColumn>
    #|<YColumn Subcolumns="002">
    #|<Subcolumn><d Excluded="&#x9;true&#xA;"> 0,10 </d><d Excluded=" 0 ">3</d></Subcolumn>
    #|<Subcolumn><d Excluded=" false ">7</d></Subcolumn>
    #|</YColumn></Table>
  let r = report_for(input)
  assert_eq(r.exit_code(), 0)
  assert_eq(r.cells.length(), 4)
  assert_true(r.cells[0].excluded)
  assert_true(r.cells[0].x_excluded)
  assert_eq(r.cells[0].x_raw, " 1.0 ")
  assert_eq(r.cells[0].raw, " 0,10 ")
  assert_eq(r.tables[0].excluded_y, Some(1))
}

///|
test "invalid typed attribute values cannot become valid by removing internal whitespace" {
  let data = "<Subcolumn><d Excluded=\"tr ue\">8</d></Subcolumn>"
  let malformed = report_for(sample_table("replicates", data))
  assert_eq(malformed.tables[0].code, "INVALID_EXCLUDED")
  for value in ["+ 1", "0 1", "-1", "0", "1.0", "+", "1e0", "4294967297"] {
    let decl = "<YColumn Subcolumns=\"" + value + "\">"
    let wrong = sample_table("replicates", data).replace(
      old="<YColumn>",
      new=decl,
    )
    let r = report_for(wrong)
    assert_eq(r.tables[0].code, "COLUMN_MISMATCH")
  }
}

///|
test "empty optional columns do not hide a usable numeric X series" {
  let a = "<XColumn><Title>x</Title><Subcolumn><d>3</d></Subcolumn></XColumn>"
  let b = "<XAdvancedColumn><Title>x</Title><Subcolumn><d>3</d></Subcolumn></XAdvancedColumn>"
  let start = "<Table ID=\"T\" TableType=\"XY\" XFormat=\"numbers\" YFormat=\"replicates\">"
  let end = "<YColumn><Subcolumn><d>5</d></Subcolumn></YColumn></Table>"
  for
    columns in [
      "<RowTitlesColumn Width=\"62\"/>" + a,
      a + "<XAdvancedColumn Version=\"1\"/>",
      "<XColumn/>" + b,
    ] {
    let r = report_for(start + columns + end)
    assert_eq(r.exit_code(), 0)
    assert_eq(r.tables[0].x_title, "x")
    assert_eq(r.cells[0].x_raw, "3")
    assert_eq(r.cells[0].row_title, "")
    assert_eq(r.cells[0].raw, "5")
  }
}

///|
test "missing X, duplicate X and explicitly inconsistent widths still fail" {
  let start = "<Table ID=\"T\" TableType=\"XY\" XFormat=\"numbers\" YFormat=\"replicates\">"
  let end = "<YColumn><Subcolumn><d>5</d></Subcolumn></YColumn></Table>"
  let x = "<XAdvancedColumn><Subcolumn><d>2</d></Subcolumn></XAdvancedColumn>"
  for
    columns in [
      "<XColumn/>",
      "<XColumn/><XColumn/>" + x,
      "<XColumn Subcolumns=\"2\"/>" + x,
    ] {
    let r = report_for(start + columns + end)
    assert_eq(r.tables[0].code, "UNSUPPORTED_X_FORMAT")
    assert_eq(r.cells.length(), 0)
  }
}

///|
test "replicate captions must not overwrite the meaning of a summary subcolumn" {
  let x =
    #|<Table ID="S" TableType="XY" XFormat="numbers" YFormat="SDN">
    #|<SubColumnTitles OwnSet="0">
    #|<Subcolumn><d>Subject 1</d></Subcolumn>
    #|<Subcolumn><d>Subject 2</d></Subcolumn>
    #|<Subcolumn><d>Subject 3</d></Subcolumn>
    #|</SubColumnTitles>
    #|<XColumn><Subcolumn><d>1</d></Subcolumn></XColumn>
    #|<YColumn><Subcolumn><d>2</d></Subcolumn>
    #|<Subcolumn><Title>Spread</Title><d>0.2</d></Subcolumn>
    #|<Subcolumn><d>3</d></Subcolumn></YColumn></Table>
  let summary = report_for(x)
  assert_eq(summary.cells.map(c => c.sub_title).join("|"), "|Spread|")
  assert_eq(summary.tables[0].roles, "mean|sd|n")
  let repeated = report_for(x.replace(old="SDN", new="replicates"))
  assert_eq(
    repeated.cells.map(c => c.sub_title).join("|"),
    "Subject 1|Spread|Subject 3",
  )
}

///|
test "ambiguous caption ownership cannot assign one person's label to every series" {
  let data =
    #|<Table ID="T" TableType="XY" XFormat="numbers" YFormat="replicates">
    #|<SubColumnTitles><Subcolumn><d>First</d><d>Second</d></Subcolumn></SubColumnTitles>
    #|<XColumn><Subcolumn><d>1</d></Subcolumn></XColumn>
    #|<YColumn><Subcolumn><d>2</d></Subcolumn></YColumn>
    #|<YColumn><Subcolumn><d>3</d></Subcolumn></YColumn></Table>
  let r = report_for(data)
  assert_eq(r.cells.map(c => c.sub_title).join("|"), "|")
  assert_eq(r.cells.map(c => c.raw).join("|"), "2|3")
  assert_eq(r.diagnostics.length(), 1)
  assert_eq(r.diagnostics[0].code, "SUBTITLE_WARNING")
  assert_eq(r.diagnostics[0].sub_no, Some(1))
  assert_eq(r.exit_code(), 0)
}
