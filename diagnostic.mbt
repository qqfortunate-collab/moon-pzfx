///|
/// Location for stderr; keep the machine-readable details in report.json.
pub fn Diagnostic::describe(self : Diagnostic) -> String {
  let out = StringBuilder()
  out.write_string(self.file)
  if self.table_no is Some(n) {
    out.write_string(" table #\{n}")
  }
  if self.table_id is Some(id) {
    out.write_string(" [\{id}]")
  }
  if self.series_no is Some(j) {
    out.write_string(" Y\{j}")
  }
  if self.sub_no is Some(k) {
    out.write_string(" subcolumn \{k}")
  }
  if self.row is Some(i) {
    out.write_string(" row \{i}")
  }
  out.write_string(" \{self.code}: \{self.message}")
  out.to_string()
}
