// The build places the MoonBit CommonJS exports just before this handler.
self.onmessage = ({ data: { file, buffer } }) => {
  const fail = (code, message) => self.postMessage({ ok: false, code, message });
  if (!/\.pzfx$/i.test(file)) {
    return fail("UNSUPPORTED_FILE", "请选择旧版 .pzfx 文件。");
  }
  let source;
  try {
    source = new TextDecoder("utf-8", { fatal: true }).decode(buffer);
  } catch {
    return fail("INVALID_XML", "文件需要采用 UTF-8 编码。");
  }
  try {
    exports.convert(file, source, (json, tables, cells) => {
      self.postMessage({ ok: true, json, tables, cells });
    }, fail);
  } catch {
    fail("READ_FAILED", "处理未完成。请检查文件格式和可用内存。");
  }
};
