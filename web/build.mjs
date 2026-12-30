// Produce a portable local viewer. Only named source files are embedded.
import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join, resolve } from 'node:path';
import { homedir } from 'node:os';

const root = fileURLToPath(new URL('../', import.meta.url));
const read = path => readFileSync(join(root, path), 'utf8');
const b64 = data => Buffer.from(data).toString('base64');
const engine = read('_build/js/release/build/web/web.js');
if (!engine.includes('exports.convert')) throw Error('Build the JS package web first.');
const worker = 'const exports = {};\n' + engine + '\n' + read('web/worker.js');
const files = {
  cooling: b64(read('web/cooling.pzfx')),
  grouped: b64(read('web/grouped.pzfx')),
  edge: b64(read('fixtures/synthetic/edge.pzfx')),
};
const core = resolve(process.env.MOON_TOOLCHAIN_ROOT || process.env.MOON_HOME ||
  join(homedir(), '.moon'), 'lib/core');
const notices = ['moon-pzfx', read('LICENSE'), 'Milky2018/xml 0.6.1',
  read('.mooncakes/Milky2018/xml/LICENSE'), 'moonbitlang/core',
  ...['LICENSE', 'NOTICE'].map(name => readFileSync(join(core, name), 'utf8'))];
const xmlNotice = '.mooncakes/Milky2018/xml/NOTICE';
if (existsSync(join(root, xmlNotice))) notices.push(read(xmlNotice));
const escaped = notices.join('\n\n').replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const parts = {
  CSS: read('web/style.css'), APP: read('web/app.js'), ENGINE: b64(worker),
  DEMOS: JSON.stringify(files), LICENSES: escaped,
};
const html = read('web/template.html').replace(/@@([A-Z]+)@@/g, (_, key) => {
  if (!Object.hasOwn(parts, key)) throw Error('Unknown template slot: ' + key);
  return parts[key];
});
mkdirSync(join(root, 'out'), { recursive: true });
writeFileSync(join(root, 'out/moon-pzfx.html'), html, 'utf8');
console.log('Built out/moon-pzfx.html (' + Buffer.byteLength(html) + ' bytes).');
