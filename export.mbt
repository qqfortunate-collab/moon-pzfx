///|
fn csv_row(buffer : StringBuilder, fields : Array[String]) -> Unit {
  for i, s in fields {
    if i > 0 {
      buffer.write_char(',')
    }
    if s.contains_any(chars=",\"\r\n") {
      buffer.write_char('"')
      buffer.write_string(s.replace_all(old="\"", new="\"\""))
      buffer.write_char('"')
    } else {
      buffer.write_string(s)
    }
  }
  buffer.write_string("\r\n")
}

///|
fn count_text(n : Int32?) -> String {
  match n {
    None => ""
    Some(i) => i.to_string()
  }
}

///|
/// UTF-8 CSV text with CRLF records, including a row for each skipped table.
pub fn Report::tables_csv(self : Report) -> String {
  let out = StringBuilder()
  csv_row(out, [
    "file", "table_no", "table_id", "sequence_no", "table_title", "table_type", "x_format",
    "x_title", "y_format", "rows", "series", "width", "roles", "status", "code",
    "output_rows", "empty_y", "excluded_y",
  ])
  for t in self.tables {
    csv_row(out, [
      t.file,
      t.table_no.to_string(),
      t.table_id,
      count_text(t.sequence_no),
      t.table_title,
      t.table_type,
      t.x_format,
      t.x_title,
      t.y_format,
      count_text(t.rows),
      count_text(t.series),
      count_text(t.width),
      t.roles,
      t.status,
      t.code,
      t.output_rows.to_string(),
      count_text(t.empty_y),
      count_text(t.excluded_y),
    ])
  }
  out.to_string()
}

///|
/// A long-form, rectangular CSV preserving empty and excluded positions.
pub fn Report::cells_csv(self : Report) -> String {
  let out = StringBuilder()
  csv_row(out, [
    "file", "table_no", "table_id", "row", "row_title", "x_raw", "x_state", "x_excluded",
    "series_no", "series_title", "sub_no", "sub_title", "role", "raw", "state", "excluded",
  ])
  for c in self.cells {
    csv_row(out, [
      c.file,
      c.table_no.to_string(),
      c.table_id,
      c.row.to_string(),
      c.row_title,
      c.x_raw,
      c.x_state,
      c.x_excluded.to_string(),
      c.series_no.to_string(),
      c.series_title,
      c.sub_no.to_string(),
      c.sub_title,
      c.role,
      c.raw,
      c.state,
      c.excluded.to_string(),
    ])
  }
  out.to_string()
}

///|
/// Decimal strings are deliberately left in the notation of the source.
pub fn Report::json_text(self : Report) -> String {
  @json.ToJson::to_json(self).stringify() + "\n"
}
