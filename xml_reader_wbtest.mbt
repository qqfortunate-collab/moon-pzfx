///|
test "namespace-aware reader skips metadata and joins styled text" {
  let input =
    #|<p:GraphPadPrismFile xmlns:p="http://graphpad.com/prism/Prism.htm">
    #|  <p:Info><p:Table/></p:Info>
    #|  <p:Table ID="T"><p:Title> A<p:B>B &amp; C</p:B><![CDATA[!]]></p:Title></p:Table>
    #|</p:GraphPadPrismFile>
  guard read_xml(input, "input") is Ok(doc) else {
    fail("unexpected parse error")
  }
  assert_eq(doc.children.length(), 1)
  assert_eq(doc.children[0].title(), " AB & C!")
  assert_eq(doc.children[0].attr("ID"), "T")
}

///|
test "BOM, XSL wrapper and sibling templates" {
  let input =
    #|<s:stylesheet xmlns:s="http://www.w3.org/1999/XSL/Transform">
    #|<s:template><GraphPadPrismFile xmlns="http://graphpad.com/prism/Prism.htm"/></s:template>
    #|<GraphPadPrismFile xmlns="http://graphpad.com/prism/Prism.htm"><Table/></GraphPadPrismFile>
    #|</s:stylesheet>
  guard read_xml("\u{FEFF}" + input, "a") is Ok(doc) else { fail("wrapper") }
  assert_eq(doc.all("Table").length(), 1)
}

///|
test "wrong namespace, DTD and incomplete XML are rejected" {
  for input in ["<GraphPadPrismFile/>", "<!DOCTYPE a><a/>", "<a>"] {
    assert_true(read_xml(input, "bad") is Err(_))
  }
}

///|
test "Prism line breaks survive inline styles, CSV and JSON" {
  let input =
    #|<Table ID="T" TableType="XY" XFormat="numbers" YFormat="replicates">
    #|  <Title><Font>Batch<BR/>One</Font></Title>
    #|  <RowTitlesColumn><Subcolumn><d><Font>North<br></br>East</Font></d></Subcolumn></RowTitlesColumn>
    #|  <XColumn><Title><Font>Time<br/>h</Font></Title><Subcolumn><d>1</d></Subcolumn></XColumn>
    #|  <YColumn><Title><Font>A<BR/>B</Font></Title>
    #|    <Subcolumn><Title><Font>Top<br/><br/>Bottom</Font></Title><d>0.2</d></Subcolumn>
    #|  </YColumn>
    #|</Table>
  let r = report_for(input)
  assert_eq(r.tables[0].table_title, "Batch\nOne")
  assert_eq(r.tables[0].x_title, "Time\nh")
  assert_eq(r.cells[0].row_title, "North\nEast")
  assert_eq(r.cells[0].series_title, "A\nB")
  assert_eq(r.cells[0].sub_title, "Top\n\nBottom")
  assert_true(r.cells_csv().contains("\"A\nB\""))
  assert_true(r.json_text().contains("Batch\\nOne"))
}

///|
test "a foreign br tag is not a Prism line break" {
  let doc = sample_doc(
    "<Table><Title>A<br xmlns=\"urn:elsewhere\"/>B&lt;BR/&gt;</Title></Table>",
  )
  guard read_xml(doc, "ns") is Ok(root) else { fail("namespace") }
  assert_eq(root.children[0].title(), "AB<BR/>")
}

///|
test "standalone Prism XML 5 without xmlns preserves positions and ignores foreign tables" {
  let xml =
    #|<GraphPadPrismFile PrismXMLVersion="5.00">
    #|  <Table xmlns="urn:foreign" ID="other" />
    #|  <Table ID="T" TableType="XY" XFormat="numbers" YFormat="replicates" Replicates="2">
    #|    <Title>Trial<BR/>1</Title>
    #|    <XColumn><Subcolumn><d>2</d><d>8</d></Subcolumn></XColumn>
    #|    <YColumn><Subcolumn><d>4.00</d><d/></Subcolumn>
    #|      <Subcolumn><d Excluded="1">5</d><d>9</d></Subcolumn></YColumn>
    #|  </Table>
    #|</GraphPadPrismFile>
  guard parse(xml) is Ok(r) else { fail("expected a readable legacy table") }
  assert_eq(r.tables.length(), 1)
  assert_eq(r.tables[0].table_title, "Trial\n1")
  assert_eq(r.cells.map(c => c.raw).join("|"), "4.00|5||9")
  assert_true(r.cells[1].excluded)
  assert_eq(r.cells[2].state, "empty")
  assert_eq(r.cells[3].x_raw, "8")
}

///|
test "version fallback must not accept arbitrary XML or nested impostors" {
  for
    text in [
      "<GraphPadPrismFile><Table/></GraphPadPrismFile>", "<GraphPadPrismFile PrismXMLVersion=\"9.99\"><Table/></GraphPadPrismFile>",
      "<GraphPadPrismFile xmlns=\"urn:unknown\" PrismXMLVersion=\"5.00\"><Table/></GraphPadPrismFile>",
      "<GraphPadPrismFile xmlns:x=\"urn:x\" x:PrismXMLVersion=\"5.00\"><Table/></GraphPadPrismFile>",
      "<other><GraphPadPrismFile PrismXMLVersion=\"5.00\"><Table/></GraphPadPrismFile></other>",
    ] {
    guard parse(text) is Err(d) else { fail("accepted an unverified document") }
    assert_eq(d.code, "UNSUPPORTED_FILE")
  }
}
