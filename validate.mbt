///|
fn Table::problem(self : Table, code : String, message : String) -> Diagnostic {
  {
    ..issue(self.file, code, message),
    table_id: Some(self.table_id),
    table_no: Some(self.table_no),
  }
}

///|
/// Check shape before values so an unknown format cannot be silently
/// interpreted as a replicate solely because it has multiple children.
fn validate(
  node : Node,
  data : Data,
  t : Table,
) -> Result[Array[String], Diagnostic] {
  if node.tag != "Table" || t.table_type != "XY" {
    return Err(
      t.problem(
        "UNSUPPORTED_TABLE_TYPE",
        "Expected an XY Table, found \{node.tag} '\{t.table_type}'",
      ),
    )
  }
  if t.x_format != "numbers" ||
    data.x() is None ||
    data.xs.length() > 1 ||
    data.advanced.length() > 1 ||
    (data.xs + data.advanced).any(c => !c.width_ok(1)) {
    return Err(
      t.problem(
        "UNSUPPORTED_X_FORMAT",
        "Expected one numeric X column, found '\{t.x_format}'",
      ),
    )
  }
  let width = data.width.unwrap_or(0)
  guard roles_for(t.y_format, width) is Some(roles) else {
    return Err(
      t.problem(
        "UNSUPPORTED_Y_FORMAT",
        "Unknown YFormat '\{t.y_format}'. Expected replicates, SD, SE, SDN or SEN",
      ),
    )
  }
  if data.ys.is_empty() || data.height == 0 {
    return Err(
      t.problem("NO_DATA", "Expected at least one data row and one Y column"),
    )
  }
  if width == 0 ||
    roles.length() != width ||
    data.row_names.length() > 1 ||
    data.row_names.any(c => !c.width_ok(1)) {
    return Err(
      t.problem(
        "COLUMN_MISMATCH",
        "Inconsistent columns for '\{t.y_format}', observed Y widths \{data.ys.map(c => c.subs.length().to_string()).join(",")}",
      ),
    )
  }
  if t.y_format == "replicates" &&
    node.attrs.get("Replicates") is Some(n) &&
    n != width.to_string() {
    return Err(
      t.problem("COLUMN_MISMATCH", "Replicates=\{n}, found \{width} subcolumns"),
    )
  }
  for j, y in data.ys {
    if !y.width_ok(width) {
      return Err({
        ..t.problem(
          "COLUMN_MISMATCH",
          "Expected Subcolumns=\{width}, got '\{y.declared.unwrap_or("")}'",
        ),
        series_no: Some(j + 1),
      })
    }
  }
  for x in data.xs + data.advanced {
    if invalid_flag(x, t) is Some(error) {
      return Err(error)
    }
  }
  if data.xs.get(0) is Some(x) && data.advanced.get(0) is Some(alt) {
    let a = x.first()
    let b = alt.first()
    for i in 0..<data.height {
      if value_at(a, i) != value_at(b, i) {
        return Err({
          ..t.problem(
            "X_CONFLICT",
            "XColumn and XAdvancedColumn disagree at row \{i + 1}",
          ),
          row: Some(i + 1),
        })
      }
    }
  }
  for j, y in data.ys {
    if invalid_flag(y, t) is Some(error) {
      return Err({ ..error, series_no: Some(j + 1), })
    }
  }
  Ok(roles)
}

///|
fn invalid_flag(col : Column, t : Table) -> Diagnostic? {
  for k, sub in col.subs {
    for i, d in sub {
      match d.attrs.get("Excluded") {
        None | Some("0" | "false" | "1" | "true") => ()
        Some(flag) =>
          return Some({
            ..t.problem(
              "INVALID_EXCLUDED",
              "Expected boolean Excluded, found '\{flag}'",
            ),
            sub_no: Some(k + 1),
            row: Some(i + 1),
          })
      }
    }
  }
  None
}
