///|
/// Read the text of a .pzfx file. A file error returns Err. A rejected
/// table is reported in the result without losing the other tables.
/// Pass xy_only=true to retain the original numeric-XY-only scope.
pub fn parse(
  input : String,
  file~ : String = "",
  xy_only~ : Bool = false,
) -> Result[Report, Diagnostic] {
  let doc = match read_xml(input, file) {
    Err(d) => return Err(d)
    Ok(doc) => doc
  }
  let nodes = doc.children.filter(n => n.tag == "Table" || n.tag == "HugeTable")
  if nodes.is_empty() {
    return Err(issue(file, "NO_TABLES", "Expected at least one data table"))
  }
  let report : Report = { tables: [], cells: [], diagnostics: [], }
  let order = resolve_order(doc, nodes, file, report.diagnostics)
  for i, node in nodes {
    let id = node.attr("ID")
    let seq = order.get(id)
    let data = read_columns(node)
    let info : Table = {
      file,
      table_no: i + 1,
      table_id: id,
      sequence_no: seq,
      table_title: node.title(),
      table_type: node.attr("TableType"),
      x_format: node.attr("XFormat"),
      x_title: data.x_title(),
      y_format: node.attr("YFormat"),
      rows: Some(data.height),
      series: Some(data.ys.length()),
      width: data.width,
      roles: "",
      status: "ok",
      code: "",
      output_rows: 0,
      empty_y: None,
      excluded_y: None,
    }
    match validate(node, data, info, xy_only) {
      Ok(roles) => {
        apply_labels(node, data.ys, info, report.diagnostics)
        report.tables.push(emit_table(info, data, roles, report.cells))
      }
      Err(d) => {
        report.diagnostics.push(d)
        report.tables.push({
          ..info,
          status: if d.code.has_prefix("UNSUPPORTED_") {
            "unsupported"
          } else {
            "invalid"
          },
          code: d.code,
        })
      }
    }
  }
  Ok(report)
}

///|
/// The reference list only annotates document order; conflicting references
/// cannot change the identity of an already numbered table.
fn resolve_order(
  doc : Node,
  nodes : Array[Node],
  file : String,
  diagnostics : Array[Diagnostic],
) -> Map[String, Int32] {
  let counts : Map[String, Int32] = Map([])
  for t in nodes {
    let id = t.attr("ID")
    counts[id] = counts.get(id).unwrap_or(0) + 1
  }
  let order : Map[String, Int32] = Map([])
  let ambiguous : Map[String, Bool] = Map([])
  for i, t in nodes {
    let id = t.attr("ID")
    if id.is_empty() || counts.get(id) != Some(1) {
      diagnostics.push({
        ..issue(
          file,
          "SEQUENCE_WARNING",
          "Missing or duplicate table ID '\{id}' at table \{i + 1}",
        ),
        table_no: Some(i + 1),
        table_id: Some(id),
      })
      ambiguous[id] = true
    }
  }
  let mut pos = 0
  for seq in doc.all("TableSequence") {
    for r in seq.all("Ref") {
      pos += 1
      let id = r.attr("ID")
      if ambiguous.contains(id) {
        continue
      }
      if !counts.contains(id) || order.contains(id) {
        diagnostics.push({
          ..issue(
            file,
            "SEQUENCE_WARNING",
            "Reference \{pos} to '\{id}' is dangling or repeated",
          ),
          table_id: Some(id),
        })
        ambiguous[id] = true
        order.remove(id)
      } else {
        order[id] = pos
      }
    }
  }
  order
}

///|
priv struct Data {
  xs : Array[Column]
  advanced : Array[Column]
  row_names : Array[Column]
  ys : Array[Column]
  width : Int32?
  height : Int32
}

///|
/// A lone layout-only column can be present even when that data channel
/// is absent. Never discard duplicates, a declared nonzero width or text.
fn optional_column(node : Node, tag : String) -> Array[Column] {
  let cols = columns(node, tag)
  match cols {
    [col] if col.title.is_empty() && col.width_ok(0) => []
    _ => cols
  }
}

///|
fn read_columns(node : Node) -> Data {
  let xs = optional_column(node, "XColumn")
  let advanced = optional_column(node, "XAdvancedColumn")
  let row_names = optional_column(node, "RowTitlesColumn")
  let ys = columns(node, "YColumn")
  let height = longest(xs + advanced + row_names + ys)
  let width = match ys.get(0) {
    None => None
    Some(first) => {
      let n = first.subs.length()
      if ys.any(y => y.subs.length() != n) {
        None
      } else {
        Some(n)
      }
    }
  }
  { xs, advanced, row_names, ys, width, height, }
}

///|
fn Data::x(self : Data) -> Column? {
  if self.xs.is_empty() {
    self.advanced.get(0)
  } else {
    self.xs.get(0)
  }
}

///|
fn Data::x_title(self : Data) -> String {
  match self.x() {
    Some(x) => x.title
    None => ""
  }
}

///|
/// All checks have completed before the first output cell is appended.
fn emit_table(
  info : Table,
  data : Data,
  roles : Array[String],
  out : Array[Cell],
) -> Table {
  // A group has no numeric X. Keep the original row number and label
  // separate instead of fabricating X coordinates from either of them.
  let xs = match data.x() {
    Some(x) => x.first()
    None => []
  }
  let names = match data.row_names.get(0) {
    Some(col) => col.first()
    None => []
  }
  let base = out.length()
  let mut empty = 0
  let mut excluded = 0
  for i in 0..<data.height {
    let x = value_at(xs, i)
    let row_title = value_at(names, i).raw
    for j, y in data.ys {
      for k, sub in y.subs {
        let v = value_at(sub, i)
        if v.state != "value" {
          empty += 1
        }
        if v.excluded {
          excluded += 1
        }
        out.push({
          file: info.file,
          table_no: info.table_no,
          table_id: info.table_id,
          row: i + 1,
          row_title,
          x_raw: x.raw,
          x_state: x.state,
          x_excluded: x.excluded,
          series_no: j + 1,
          series_title: y.title,
          sub_no: k + 1,
          sub_title: y.labels[k],
          role: roles[k],
          raw: v.raw,
          state: v.state,
          excluded: v.excluded,
        })
      }
    }
  }
  {
    ..info,
    roles: roles.join("|"),
    output_rows: out.length() - base,
    empty_y: Some(empty),
    excluded_y: Some(excluded),
  }
}
