///|
/// Only host operations live here. File handling uses the Node standard
/// library, without shell command construction or third-party npm packages.
extern "js" fn argc() -> Int32 =
  #| () => process.argv.length - 2

///|
extern "js" fn arg(i : Int32) -> String =
  #| i => process.argv[i + 2]

///|
extern "js" fn file_name(path : String) -> String =
  #| path => process.getBuiltinModule("node:path").basename(path)

///|
extern "js" fn stderr(message : String) -> Unit =
  #| message => { process.stderr.write(message + "\n"); }

///|
extern "js" fn set_status(code : Int32) -> Unit =
  #| code => { process.exitCode = code; }

///|
extern "js" fn read_utf8(
  path : String,
  on_error : (String, String) -> Unit,
) -> String =
  #| (path, onError) => {
  #|   let bytes;
  #|   try {
  #|     bytes = process.getBuiltinModule("node:fs").readFileSync(path);
  #|   } catch (e) {
  #|     onError("INPUT_IO", e.message);
  #|     return "";
  #|   }
  #|   try {
  #|     return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  #|   } catch (e) {
  #|     onError("INVALID_XML", "Input must be UTF-8: " + e.message);
  #|     return "";
  #|   }
  #| }

///|
/// Reserve all requested names with exclusive creation before writing.
/// A failed reservation only rolls back files created during this call.
extern "js" fn write_outputs(
  dir : String,
  tables : String,
  cells : String,
  json : String,
) -> String =
  #| (dir, tables, cells, json) => {
  #|   const fs = process.getBuiltinModule("node:fs");
  #|   const path = process.getBuiltinModule("node:path");
  #|   const files = [["tables.csv", tables], ["cells.csv", cells], ["report.json", json]];
  #|   const created = [];
  #|   try {
  #|     fs.mkdirSync(dir, { recursive: true });
  #|     for (const [name, text] of files) {
  #|       if (!text) continue;
  #|       const full = path.join(dir, name);
  #|       const fd = fs.openSync(full, "wx");
  #|       created.push({full, fd, text});
  #|     }
  #|     for (const f of created) {
  #|       fs.writeFileSync(f.fd, f.text, "utf8");
  #|       fs.closeSync(f.fd);
  #|       f.fd = null;
  #|     }
  #|     return "";
  #|   } catch (e) {
  #|     let message = e.message;
  #|     for (const f of created) {
  #|       if (f.fd !== null) { try { fs.closeSync(f.fd); } catch {} }
  #|       try { fs.unlinkSync(f.full); } catch (cleanup) { message += "; " + cleanup.message; }
  #|     }
  #|     return message;
  #|   }
  #| }
