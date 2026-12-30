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
