///|
/// The encoded spelling is significant: SE and SEN are Prism's tokens for
/// standard error, even though users normally see "SEM" in the application.
fn roles_for(format : String, width : Int32) -> Array[String]? {
  match format {
    "SD" => Some(["mean", "sd"])
    "SE" => Some(["mean", "sem"])
    "SDN" => Some(["mean", "sd", "n"])
    "SEN" => Some(["mean", "sem", "n"])
    "replicates" => Some(Array::make(width, "replicate"))
    _ => None
  }
}

///|
#derive(Eq)
priv struct Reading {
  raw : String
  excluded : Bool
  state : String
}

///|
/// Apply XML Schema whitespace rules to typed attributes only. A boolean
/// with any other spelling is invalid, even on an otherwise empty cell.
fn Node::excluded(self : Node) -> Bool? {
  guard self.attrs.get("Excluded") is Some(raw) else { return Some(false) }
  match raw.trim(chars=" \t\r\n").to_owned() {
    "1" | "true" => Some(true)
    "0" | "false" => Some(false)
    _ => None
  }
}

///|
fn value_at(data : Array[Node], i : Int32) -> Reading {
  match data.get(i) {
    None => { raw: "", state: "missing", excluded: false, }
    Some(d) =>
      {
        raw: d.text,
        state: if d.text.trim().is_empty() {
          "empty"
        } else {
          "value"
        },
        excluded: d.excluded().unwrap_or(false),
      }
  }
}

///|
priv struct Column {
  title : String
  subs : Array[Array[Node]]
  labels : Array[String]
  declared : String?
}

///|
fn column(node : Node) -> Column {
  let subs = node.all("Subcolumn")
  {
    title: node.title(),
    subs: subs.map(n => n.all("d")),
    labels: subs.map(n => n.title()),
    declared: node.attrs.get("Subcolumns"),
  }
}

///|
fn columns(node : Node, tag : String) -> Array[Column] {
  node.all(tag).map(column)
}

///|
/// Compare a nonnegative count without narrowing a source integer to Int32.
fn count_matches(raw : String, count : Int32) -> Bool {
  let text = raw.trim(chars=" \t\r\n")
  let digits = text.strip_prefix("+").unwrap_or(text)
  if digits.is_empty() {
    return false
  }
  let significant = digits.trim_start(chars="0")
  if significant.is_empty() {
    count == 0
  } else {
    significant.to_owned() == count.to_string()
  }
}

///|
fn Column::width_ok(self : Column, width : Int32) -> Bool {
  if self.subs.length() != width {
    return false
  }
  match self.declared {
    None => true
    Some(text) => count_matches(text, width)
  }
}

///|
fn Column::first(self : Column) -> Array[Node] {
  self.subs.get(0).unwrap_or([])
}

///|
/// Read the table-level title matrix once. Direct titles on a subcolumn
/// override its shared or per-series fallback.
fn apply_labels(
  node : Node,
  ys : Array[Column],
  table : Table,
  diagnostics : Array[Diagnostic],
) -> Unit {
  if table.y_format != "replicates" {
    return
  }
  guard node.child("SubColumnTitles") is Some(titles) else { return }
  let owner = titles.attr("OwnSet").trim().to_owned()
  let per_series = owner == "true" || count_matches(owner, 1)
  let shared = owner == "false" || count_matches(owner, 0)
  for k, sub in titles.all("Subcolumn") {
    let labels = sub.all("d")
    if !per_series && !shared && labels.length() > 1 {
      if ys.any(y => k < y.labels.length() && y.labels[k].is_empty()) {
        diagnostics.push({
          ..table.problem(
            "SUBTITLE_WARNING",
            "Cannot assign \{labels.length()} captions without OwnSet=0 or 1; retained explicit titles only",
          ),
          sub_no: Some(k + 1),
        })
      }
      continue
    }
    for j, y in ys {
      if k < y.labels.length() && y.labels[k].is_empty() {
        if labels.get(if per_series { j } else { 0 }) is Some(d) {
          y.labels[k] = d.text
        }
      }
    }
  }
}

///|
fn longest(cols : Array[Column]) -> Int32 {
  let mut size = 0
  for col in cols {
    for data in col.subs {
      if data.length() > size {
        size = data.length()
      }
    }
  }
  size
}
