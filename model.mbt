///|
/// A document position is one-based and does not depend on the source ID.
pub struct Table {
  file : String
  table_no : Int32
  table_id : String
  sequence_no : Int32?
  table_title : String
  table_type : String
  x_format : String
  x_title : String
  y_format : String
  rows : Int32?
  series : Int32?
  width : Int32?
  roles : String
  status : String
  code : String
  output_rows : Int32
  empty_y : Int32?
  excluded_y : Int32?
}

///|
/// One Y position. Raw text and exclusion flags are independent of missingness.
#derive(ToJson)
pub struct Cell {
  file : String
  table_no : Int32
  table_id : String
  row : Int32
  row_title : String
  x_raw : String
  x_state : String
  x_excluded : Bool
  series_no : Int32
  series_title : String
  sub_no : Int32
  sub_title : String
  role : String
  raw : String
  state : String
  excluded : Bool
}

///|
pub struct Diagnostic {
  file : String
  code : String
  message : String
  table_no : Int32?
  table_id : String?
  series_no : Int32?
  sub_no : Int32?
  row : Int32?
}

///|
/// The table list includes rejected tables. Cells only contain accepted tables.
#derive(ToJson)
pub struct Report {
  tables : Array[Table]
  cells : Array[Cell]
  diagnostics : Array[Diagnostic]
}

///|
pub fn Report::exit_code(self : Report) -> Int32 {
  if self.tables.any(t => t.status != "ok") {
    2
  } else {
    0
  }
}
