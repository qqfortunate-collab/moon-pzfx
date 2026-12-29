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
