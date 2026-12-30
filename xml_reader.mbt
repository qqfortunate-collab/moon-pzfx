///|
const PrismNs = "http://graphpad.com/prism/Prism.htm"

///|
const XslNs = "http://www.w3.org/1999/XSL/Transform"

///|
/// Keep only the data subtree. Styled titles and values collect the text of
/// their descendants in event order, without flattening metadata into cells.
priv struct Node {
  tag : String
  attrs : Map[String, String]
  children : Array[Node]
  mut text : String
}

///|
fn Node::attr(self : Node, key : String) -> String {
  self.attrs.get(key).unwrap_or("")
}

///|
fn Node::all(self : Node, tag : String) -> Array[Node] {
  self.children.filter(n => n.tag == tag)
}

///|
fn Node::child(self : Node, tag : String) -> Node? {
  for n in self.children {
    if n.tag == tag {
      return Some(n)
    }
  }
  None
}

///|
fn Node::title(self : Node) -> String {
  match self.child("Title") {
    Some(t) => t.text
    None => ""
  }
}

///|
fn issue(file : String, code : String, message : String) -> Diagnostic {
  {
    file,
    code,
    message,
    table_no: None,
    table_id: None,
    series_no: None,
    sub_no: None,
    row: None,
  }
}

///|
/// Some legacy exports (including CRAN pzfx's example) omit xmlns.
/// Opt in only at a versioned, unqualified document root.
fn is_unqualified_prism5(e : @xml.NamespaceElement) -> Bool {
  e.name.namespace_uri is None &&
  e.name.local_name == "GraphPadPrismFile" &&
  e.attributes.any(a => {
    a.name.namespace_uri is None &&
    a.name.local_name == "PrismXMLVersion" &&
    a.value == "5.00"
  })
}

///|
fn xml_tag(e : @xml.NamespaceElement, unqualified : Bool) -> String {
  match e.name.namespace_uri {
    None if unqualified => e.name.local_name
    Some(PrismNs) if !unqualified => e.name.local_name
    Some(XslNs) if e.name.local_name == "stylesheet" => "xsl:stylesheet"
    _ => ""
  }
}

///|
fn retain_child(parent : String, tag : String) -> Bool {
  match parent {
    "#file" => tag == "GraphPadPrismFile" || tag == "xsl:stylesheet"
    "xsl:stylesheet" => tag == "GraphPadPrismFile"
    "GraphPadPrismFile" =>
      tag == "Table" || tag == "HugeTable" || tag == "TableSequence"
    "TableSequence" => tag == "Ref"
    "Table" | "HugeTable" =>
      match tag {
        "Title"
        | "XColumn"
        | "XAdvancedColumn"
        | "YColumn"
        | "RowTitlesColumn"
        | "SubColumnTitles" => true
        _ => false
      }
    "Subcolumn" => tag == "Title" || tag == "d"
    _ => tag == "Title" || tag == "Subcolumn"
  }
}

///|
fn read_xml(input : String, file : String) -> Result[Node, Diagnostic] {
  let xml = if input.has_prefix("\u{FEFF}") {
    input[1:].to_owned()
  } else {
    input
  }
  let reader = @xml.NamespaceReader::from_string(xml)
  let root : Node = { tag: "#file", attrs: {}, children: [], text: "", }
  let stack = [root]
  let mut unqualified = false
  let mut skip = 0
  let mut capture : StringBuilder? = None
  let mut rich_depth = 0
  while true {
    let ev = reader.read_event() catch {
      _ =>
        return Err(
          issue(
            file,
            "INVALID_XML",
            "Malformed XML at \{reader.line()}:\{reader.column()}",
          ),
        )
    }
    match ev.kind {
      DocType(_) =>
        return Err(
          issue(file, "INVALID_XML", "DTD declarations are not supported"),
        )
      Eof => break
      Text(s) | CData(s) => if capture is Some(buf) { buf.write_string(s) }
      Start(e) | Empty(e) => {
        let open = ev.kind is Start(_)
        if stack.length() == 1 && skip == 0 {
          unqualified = is_unqualified_prism5(e)
        }
        if capture is Some(buf) {
          // Prism also encodes a visible line break as a child of Font.
          // Count its opening event once, including the empty-element form.
          if xml_tag(e, unqualified) is ("BR" | "br") {
            buf.write_char('\n')
          }
          if open {
            rich_depth += 1
          }
          continue
        }
        let parent = stack[stack.length() - 1]
        let tag = xml_tag(e, unqualified)
        if skip > 0 || !retain_child(parent.tag, tag) {
          if open {
            skip += 1
          }
          continue
        }
        let attrs : Map[String, String] = Map([])
        for a in e.attributes {
          if a.name.namespace_uri is None {
            attrs[a.name.local_name] = a.value
          }
        }
        let node : Node = { tag, attrs, children: [], text: "", }
        parent.children.push(node)
        if open {
          stack.push(node)
          if tag == "Title" || tag == "d" {
            capture = Some(StringBuilder())
          }
        }
      }
      End(_) => {
        if skip > 0 {
          skip -= 1
          continue
        }
        if rich_depth > 0 {
          rich_depth -= 1
          continue
        }
        if stack.length() < 2 {
          return Err(issue(file, "INVALID_XML", "Unexpected closing tag"))
        }
        if capture is Some(buf) {
          stack[stack.length() - 1].text = buf.to_string()
          capture = None
        }
        ignore(stack.pop())
      }
      _ => ()
    }
  }
  let bodies = match root.children {
    [n] if n.tag == "xsl:stylesheet" => n.children
    nodes => nodes
  }
  match bodies {
    [body] if body.tag == "GraphPadPrismFile" => Ok(body)
    _ =>
      Err(
        issue(
          file, "UNSUPPORTED_FILE", "Expected a Prism namespace or standalone unqualified GraphPadPrismFile with PrismXMLVersion=5.00",
        ),
      )
  }
}
