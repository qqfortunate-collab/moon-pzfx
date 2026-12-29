///|
/// An absent optional field must be present as null in exported JSON.
/// Deriving ToJson on an Option field would omit its key entirely.
fn number_or_null(value : Int32?) -> Json {
  match value {
    None => Json::null()
    Some(i) => Json::number(i.to_double())
  }
}

///|
pub impl @json.ToJson for Table with fn to_json(t) {
  {
    "file": Json::string(t.file),
    "table_no": Json::number(t.table_no.to_double()),
    "table_id": Json::string(t.table_id),
    "sequence_no": number_or_null(t.sequence_no),
    "table_title": Json::string(t.table_title),
    "table_type": Json::string(t.table_type),
    "x_format": Json::string(t.x_format),
    "x_title": Json::string(t.x_title),
    "y_format": Json::string(t.y_format),
    "rows": number_or_null(t.rows),
    "series": number_or_null(t.series),
    "width": number_or_null(t.width),
    "roles": Json::string(t.roles),
    "status": Json::string(t.status),
    "code": Json::string(t.code),
    "output_rows": Json::number(t.output_rows.to_double()),
    "empty_y": number_or_null(t.empty_y),
    "excluded_y": number_or_null(t.excluded_y),
  }
}

///|
pub impl @json.ToJson for Diagnostic with fn to_json(d) {
  {
    "file": Json::string(d.file),
    "code": Json::string(d.code),
    "message": Json::string(d.message),
    "table_no": number_or_null(d.table_no),
    "table_id": match d.table_id {
      Some(v) => Json::string(v)
      None => Json::null()
    },
    "series_no": number_or_null(d.series_no),
    "sub_no": number_or_null(d.sub_no),
    "row": number_or_null(d.row),
  }
}
