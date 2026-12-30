// Test only the locally built, trusted worker. Node's vm is not a security sandbox.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { TextDecoder } from 'node:util';
import vm from 'node:vm';

const root = resolve(process.argv[2] ?? fileURLToPath(new URL('../', import.meta.url)));
const read = name => readFileSync(resolve(root, name));
const html = read('out/moon-pzfx.html').toString('utf8');
assert.ok(html.includes("connect-src 'none'"));
assert.ok(!/<(?:script|link|img)\b[^>]*\b(?:href|src)=["']https?:/i.test(html));
assert.ok(!html.includes('@@ENGINE@@'));
new vm.Script(html.match(/<script>([\s\S]*?)<\/script>/)[1]);
const embedded = html.match(/<script\b[^>]*\bid=["']worker-source["'][^>]*>([\s\S]*?)<\/script>/i);
assert.ok(embedded, 'missing worker-source in out/moon-pzfx.html');
const worker = Buffer.from(embedded[1].trim(), 'base64').toString('utf8');
const messages = [];
const context = vm.createContext({
  TextDecoder, postMessage: message => messages.push(message),
}, { microtaskMode: 'afterEvaluate' });
const run = code => vm.runInContext(code, context, { timeout: 10000, filename: 'offline-worker.js' });
run('globalThis.self = globalThis');
run(worker);
assert.equal(typeof context.onmessage, 'function');

function invoke(file, bytes) {
  messages.length = 0;
  context.inputFile = file;
  context.inputBytes = bytes;
  run('self.onmessage({data: {file: inputFile, buffer: Uint8Array.from(inputBytes).buffer}})');
  assert.equal(messages.length, 1, file + ': expected exactly one response');
  return messages[0];
}

const gold = {}, combined = {};
for (const key of ['tables', 'cells']) {
  gold[key] = read('fixtures/expected/' + key + '.csv').toString('utf8');
  combined[key] = gold[key].split('\r\n', 1)[0] + '\r\n';
}
const numbers = new Set('table_no sequence_no rows series width output_rows empty_y excluded_y row series_no sub_no'.split(' '));
const flags = new Set(['excluded', 'x_excluded']);
function csvField(name, value) {
  if (numbers.has(name)) assert.ok(Number.isInteger(value) || value === null, name);
  else assert.equal(typeof value, flags.has(name) ? 'boolean' : 'string', name);
  const text = String(value ?? '');
  return /[",\r\n]/.test(text) ? '"' + text.replaceAll('"', '""') + '"' : text;
}

function convert(file, folder = 'tables') {
  const msg = invoke(file, read('fixtures/' + folder + '/' + file));
  assert.equal(msg.ok, true, file + ': ' + msg.message);
  const report = JSON.parse(msg.json);
  for (const key of ['tables', 'cells']) {
    const header = gold[key].split('\r\n', 1)[0];
    const fields = header.split(',');
    let body = '';
    let xyRows = '';
    for (const row of report[key]) {
      assert.equal(row.file, file);
      assert.equal(Object.keys(row).length, fields.length);
      const record = fields.map(k => csvField(k, row[k])).join(',') + '\r\n';
      body += record;
      if (report.tables[row.table_no - 1].table_type === 'XY') xyRows += record;
    }
    assert.ok(msg[key] === header + '\r\n' + body, file + ': JSON/CSV mismatch in ' + key);
    if (folder === 'tables') combined[key] += xyRows;
  }
  return report;
}

const files = JSON.parse(read('fixtures/sources.json').toString('utf8'));
assert.equal(files.length, 6);
let tables = 0, cells = 0;
for (const { file } of files) {
  const r = convert(file);
  tables += r.tables.length;
  cells += r.cells.length;
  assert.deepEqual(r.diagnostics, []);
  if (file === 'viability.pzfx') {
    assert.deepEqual(r.tables.map(t => t.output_rows), [21,30,30,45,45,15,15,45]);
    const group = r.cells.filter(c => ['Table53','Table54'].includes(c.table_id));
    assert.equal(group.length, 30);
    assert.ok(group.every(c => c.role === 'value' && c.x_state === 'missing' && c.x_raw === ''));
    assert.equal(group[15].raw, '217,332735');
  }
}
assert.deepEqual([tables, cells], [17, 747]);
const xySummary = gold.tables.split('\r\n').filter(row => !row.includes(',OneWay,')).join('\r\n');
assert.ok(combined.tables === xySummary, 'XY table inventory differs from reference');
assert.ok(combined.cells === gold.cells, 'XY values differ from reference');

const edge = convert('edge.pzfx', 'synthetic');
assert.deepEqual(edge.tables.map(t => t.sequence_no), [2, 1, 3, 4, 5, 6, 7]);
assert.deepEqual(edge.tables.map(t => t.output_rows), [4, 4, 3, 0, 0, 0, 0]);
assert.deepEqual(edge.tables.map(t => t.status), ['ok', 'ok', 'ok', 'unsupported', 'invalid', 'invalid', 'invalid']);
const errors = ['UNSUPPORTED_Y_FORMAT', 'COLUMN_MISMATCH', 'X_CONFLICT', 'INVALID_EXCLUDED'];
assert.deepEqual(edge.diagnostics.map(d => [d.table_no, d.code]), errors.map((c, i) => [i + 4, c]));
assert.deepEqual(edge.tables.slice(3).map(t => t.code), errors);
assert.deepEqual(edge.cells.map(c => c.raw), ['5.00', '0.1', '7', '', '0', '', '8', '0,2', '8', '0.4', '6']);
assert.equal(edge.cells.map(c => c.role).join(' '), 'mean sd mean sd mean sem mean sem mean sem n');
assert.equal(edge.cells[0].series_title, 'A, "B"');
assert.deepEqual(edge.cells.flatMap((c, i) => c.state === 'value' ? [] : [[i, c.state]]), [[3, 'missing'], [5, 'empty']]);
const indexes = key => edge.cells.flatMap((c, i) => c[key] ? [i] : []);
assert.deepEqual(indexes('excluded'), [2, 7]);
assert.deepEqual(indexes('x_excluded'), [4, 5]);

const valid = read('fixtures/tables/c1.pzfx');
const invalidUtf8 = Buffer.from(valid);
const offset = invalidUtf8.indexOf('<Title>') + '<Title>'.length;
assert.ok(offset >= 7);
invalidUtf8[offset] = 0xff; // Still well-formed XML if decoding silently replaces this byte.
for (const [file, bytes, code] of [
  ['wrong.prism', valid, 'UNSUPPORTED_FILE'],
  ['broken.pzfx', Buffer.from('<broken>'), 'INVALID_XML'],
  ['encoding.pzfx', invalidUtf8, 'INVALID_XML'],
]) {
  const msg = invoke(file, bytes);
  assert.equal(msg.ok, false, file);
  assert.equal(msg.code, code, file);
  assert.ok(typeof msg.message === 'string' && msg.message.trim(), file);
}
const demos = JSON.parse(html.match(/<script id="demos" type="application\/json">([^<]+)<\/script>/)[1]);
const demo = JSON.parse(invoke('水温记录.pzfx', Buffer.from(demos.cooling, 'base64')).json);
assert.deepEqual(demo.tables.map(t => [t.rows, t.series, t.width, t.empty_y, t.excluded_y]),
  [[8, 2, 3, 1, 1], [4, 1, 3, 0, 0]]);
assert.equal(demo.tables[1].roles, 'mean|sem|n');
assert.equal(demo.cells.length, 60);
const grouped = JSON.parse(invoke('分组数据.pzfx', Buffer.from(demos.grouped, 'base64')).json);
assert.deepEqual(grouped.tables.map(t => [t.table_type, t.output_rows, t.empty_y, t.excluded_y]),
  [['OneWay', 8, 1, 0], ['TwoWay', 18, 2, 1]]);
assert.ok(grouped.cells.every(c => c.x_state === 'missing' && c.x_raw === ''));
assert.equal(grouped.cells[8].row_title, '左侧');
assert.equal(grouped.cells[13].excluded, true);
assert.equal(grouped.cells[16].state, 'empty');
assert.equal(grouped.cells[25].state, 'missing');
assert.equal(Buffer.compare(Buffer.from(demos.edge, 'base64'), read('fixtures/synthetic/edge.pzfx')), 0);
console.log('Offline worker passed: 6 files, 17 tables, 747 Y positions, 7 edge cases, 3 input errors, 3 demos.');
