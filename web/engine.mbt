///|
/// Browser host adapter. Keep all role mapping and both serializers in
/// the same MoonBit library that the command-line application uses.
#export_name("convert")
pub fn convert(
  file : String,
  source : String,
  success : (String, String, String) -> Unit,
  failure : (String, String) -> Unit,
) -> Unit {
  match @pzfx.parse(source, file~) {
    Ok(r) => success(r.json_text(), r.tables_csv(), r.cells_csv())
    Err(d) => failure(d.code, d.message)
  }
}
