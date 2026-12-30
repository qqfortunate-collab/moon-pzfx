'use strict';

const $ = id => document.getElementById(id);
const demos = JSON.parse($('demos').textContent);
const bytes = base64 => Uint8Array.from(atob(base64), char => char.charCodeAt(0));
const engine = bytes($('worker-source').textContent.trim());
const perPage = 12;
const roleNames = { mean: '均值', sd: 'SD', sem: 'SEM', n: 'N', value: '原始值' };
const reasons = {
  UNSUPPORTED_FILE: '请选择旧版 .pzfx 文件，并确认格式及版本标记正确。',
  INVALID_XML: 'XML 不完整或编码错误，请检查原文件。',
  NO_TABLES: '没有找到数据表。',
  UNSUPPORTED_TABLE_TYPE: '暂不支持此表型，已跳过此表。',
  UNSUPPORTED_X_FORMAT: '请核对源表的 X 列是否符合该表型。',
  UNSUPPORTED_Y_FORMAT: '无法识别 Y 列的统计类型。',
  COLUMN_MISMATCH: '子列数量与表格声明不一致。',
  X_CONFLICT: '普通 X 列和高级 X 列的内容不同。',
  INVALID_EXCLUDED: '无法识别划除标记。',
  NO_DATA: '此表没有可读的数据行。',
  SUBTITLE_WARNING: '子列标题归属不明确，已保留已有标题。',
  SEQUENCE_WARNING: '表格引用顺序不可靠，请以文件中的原始顺序为准。',
};
let revision = 0;
let current = null;
let worker = null;
let workerUrl = null;

function add(parent, tag, label, css) {
  const el = document.createElement(tag);
  if (label != null) el.textContent = label;
  if (css) el.className = css;
  parent.append(el);
  return el;
}

function stopWorker() {
  if (worker) worker.terminate();
  if (workerUrl) URL.revokeObjectURL(workerUrl);
  worker = workerUrl = null;
}

function reset(message = '') {
  revision += 1;
  stopWorker();
  current = null;
  $('file').value = '';
  for (const key of ['list', 'matrix', 'issues', 'title', 'filename', 'summary', 'shape']) {
    $(key).replaceChildren();
  }
  $('workspace').hidden = $('hint').hidden = $('notice').hidden = true;
  $('notice').textContent = '';
  $('status').hidden = !message;
  $('status').textContent = message;
}

function failed(code, message) {
  reset();
  $('notice').hidden = false;
  $('notice').textContent = (reasons[code] || '无法完成读取。') + ' ' + (message || '') + ' [' + code + ']';
}

async function openDocument(name, getBuffer, demo = false) {
  reset('正在读取 ' + name + '…');
  const ticket = revision;
  try {
    const buffer = await getBuffer();
    if (ticket !== revision) return;
    workerUrl = URL.createObjectURL(new Blob([engine], {type: 'text/javascript'}));
    worker = new Worker(workerUrl);
    worker.onerror = () => {
      if (ticket === revision) failed('ENGINE_ERROR', '请在较新的 Chrome 或 Edge 中打开本地文件。');
    };
    worker.onmessage = ({data}) => {
      if (ticket !== revision) return;
      stopWorker();
      if (!data.ok) return failed(data.code, data.message);
      try { showDocument(name, demo, data); }
      catch { failed('PREVIEW_ERROR', '未能显示当前文件，请改用命令行核对。'); }
    };
    worker.postMessage({file: name, buffer}, [buffer]);
  } catch {
    if (ticket === revision) failed('INPUT_IO', '读取中断，请重新选择本机文件。');
  }
}

function showDocument(name, demo, data) {
  const report = JSON.parse(data.json);
  const {tables, cells, diagnostics} = report;
  const bad = tables.filter(t => t.status !== 'ok').length;
  const starts = [];
  let offset = 0;
  for (const t of tables) { starts.push(offset); offset += t.output_rows; }
  if (offset !== cells.length) throw Error('position mismatch');
  current = {name, data, report, starts, index: 0, page: 0, rows: []};
  $('status').hidden = true;
  $('workspace').hidden = $('hint').hidden = false;
  $('filename').textContent = name;
  $('badge').textContent = demo ? '模拟数据' : '本机文件';
  $('total').textContent = tables.length;
  $('summary').textContent = '可读 ' + (tables.length - bad) + ' / ' + tables.length +
    ' 张表　·　' + cells.length.toLocaleString('zh-CN') + ' 个 Y 位置' +
    (bad ? '　·　已跳过 ' + bad + ' 张表' : '');
  $('cells').disabled = cells.length === 0;
  const alerts = diagnostics.filter(d => d.table_no == null);
  if (bad || alerts.length) {
    $('notice').hidden = false;
    $('notice').textContent = [
      bad ? bad + ' 张表未导出数据。点击侧栏中标有“已跳过”的表查看原因。' : '',
      ...alerts.map(d => d.message),
    ].filter(Boolean).join(' ');
  }
  tables.forEach((t, i) => {
    const button = add($('list'), 'button');
    add(button, 'span', (i + 1) + '. ' + (t.table_title || t.table_id || '无标题表'));
    add(button, 'small', t.status === 'ok' ? t.rows + ' 行 · ' + t.series + ' 个系列' :
      '已跳过 · ' + (t.table_type || '未知表型'), t.status === 'ok' ? '' : 'bad');
    button.onclick = () => selectTable(i);
  });
  selectTable(Math.max(0, tables.findIndex(t => t.status === 'ok')));
}

function selectTable(index) {
  current.index = index;
  current.page = 0;
  const {report, starts} = current;
  const table = report.tables[index];
  const start = starts[index];
  const width = table.series * table.width;
  $('list').querySelectorAll('button').forEach((b, i) => b.setAttribute('aria-pressed', String(i === index)));
  $('title').textContent = table.table_title || table.table_id || '无标题表';
  $('shape').textContent = table.status === 'ok' ?
    [table.table_type, table.table_type === 'OneWay' ? '纵向观测' :
      table.y_format === 'replicates' ? '重复测量' : '汇总数据', table.output_rows + ' 个 Y 位置',
     table.empty_y + ' 个 Y 空位', table.excluded_y + ' 个 Y 划除值'].join('　·　') :
    '本表的处理结果已写入表清单。';
  $('issues').replaceChildren();
  for (const d of report.diagnostics.filter(v => v.table_no === table.table_no)) {
    const block = add($('issues'), 'div', reasons[d.code] || '请核对源表。', 'issue');
    const coordinates = [d.table_id, d.series_no && 'Y' + d.series_no,
      d.sub_no && '子列 ' + d.sub_no, d.row && '行 ' + d.row].filter(Boolean);
    add(block, 'small', [...coordinates, d.code, d.message].join(' · '));
  }
  $('filter').checked = false;
  $('scroller').hidden = $('pager').hidden = $('filter-wrap').hidden = table.status !== 'ok';
  document.querySelector('.foot').hidden = table.status !== 'ok';
  $('matrix').replaceChildren();
  if (table.status !== 'ok') return;
  current.rows = [];
  current.hasLabel = false;
  for (let row = 0; row < table.rows; row++) {
    const base = start + row * width;
    const first = report.cells[base];
    if (first.row_title) current.hasLabel = true;
    let marked = table.table_type === 'XY' && (first.x_excluded || first.x_state !== 'value');
    for (let k = 0; !marked && k < width; k++) {
      const c = report.cells[base + k];
      marked = c.excluded || c.state !== 'value';
    }
    current.rows.push({base, marked});
  }
  $('filter-wrap').hidden = !current.rows.some(r => r.marked);
  $('scroller').scrollLeft = 0;
  showRows();
}

function valueCell(row, text, state, excluded, group) {
  const value = state === 'value' ? text : state === 'empty' ? '—' : '···';
  const td = add(row, 'td', value, (group ? 'group ' : '') + (excluded ? 'excluded' : state));
  td.title = (excluded ? '已划除 · ' : '') + (state === 'empty' ? '空值' : state === 'missing' ? '尾部缺项' : text);
}

function showRows() {
  const {index, report, starts, page, hasLabel, rows} = current;
  const table = report.tables[index];
  const start = starts[index];
  const width = table.series * table.width;
  const visible = $('filter').checked ? rows.filter(r => r.marked) : rows;
  const matrix = $('matrix');
  matrix.replaceChildren();
  const header = add(matrix, 'thead');
  const groups = add(header, 'tr');
  const subs = add(header, 'tr');
  const xHeaders = table.table_type === 'XY' ? [table.x_title || 'X'] : [];
  for (const caption of ['#', ...(hasLabel ? ['行标题'] : []), ...xHeaders]) {
    add(groups, 'th', caption).rowSpan = 2;
  }
  for (let k = 0; k < width; k++) {
    const c = report.cells[start + k];
    if (c.sub_no === 1) {
      const label = c.series_title || 'Y' + c.series_no;
      const group = add(groups, 'th', label, 'group');
      group.colSpan = table.width;
      group.title = label;
    }
    const role = roleNames[c.role] || '重复 ' + c.sub_no;
    const caption = c.sub_title ? c.sub_title + ' · ' + role : role;
    add(subs, 'th', caption, c.sub_no === 1 ? 'group' : '').title = caption;
  }
  const body = add(matrix, 'tbody');
  for (const {base} of visible.slice(page * perPage, (page + 1) * perPage)) {
    const first = report.cells[base];
    const tr = add(body, 'tr');
    add(tr, 'th', first.row);
    if (hasLabel) add(tr, 'td', first.row_title).title = first.row_title;
    if (table.table_type === 'XY') valueCell(tr, first.x_raw, first.x_state, first.x_excluded, false);
    for (let k = 0; k < width; k++) {
      const c = report.cells[base + k];
      valueCell(tr, c.raw, c.state, c.excluded, c.sub_no === 1);
    }
  }
  const total = Math.ceil(visible.length / perPage);
  $('pager').hidden = total < 2;
  $('page').textContent = (page + 1) + ' / ' + total;
  $('prev').disabled = page === 0;
  $('next').disabled = page + 1 === total;
  $('scroller').scrollTop = 0;
}

function save(kind) {
  if (!current || (kind === 'cells' && !current.report.cells.length)) return;
  const json = kind === 'json';
  const type = json ? 'application/json;charset=utf-8' : 'text/csv;charset=utf-8';
  const link = document.createElement('a');
  link.href = URL.createObjectURL(new Blob([current.data[kind]], {type}));
  link.download = current.name.replace(/\.pzfx$/i, '') + (json ? '-report.json' : '-' + kind + '.csv');
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(link.href), 30000);
}

function demo(key) {
  const name = {cooling: '水温记录.pzfx', grouped: '分组数据.pzfx', edge: '异常表格.pzfx'}[key];
  openDocument(name, () => bytes(demos[key]).buffer, true);
}

function chooseFile(files) {
  if (files.length !== 1) return failed('FILE_COUNT', '请一次打开一个文件。');
  const f = files[0];
  openDocument(f.name, () => f.arrayBuffer());
}

for (const kind of ['tables', 'cells', 'json']) $(kind).onclick = () => save(kind);
for (const key of Object.keys(demos)) $(key).onclick = () => demo(key);
$('choose').onclick = () => $('file').click();
$('file').onchange = () => { if ($('file').files.length) chooseFile($('file').files); };
$('clear').onclick = () => reset('请选择一个 .pzfx 文件，或点击示例开始。');
$('filter').onchange = () => { current.page = 0; showRows(); };
$('prev').onclick = () => { current.page--; showRows(); };
$('next').onclick = () => { current.page++; showRows(); };
$('info').onclick = () => $('help').showModal();
$('dismiss').onclick = () => $('help').close();
window.addEventListener('dragover', e => {
  e.preventDefault();
  if (e.dataTransfer.types.includes('Files')) $('drop').hidden = false;
});
window.addEventListener('dragleave', e => {
  if (!e.relatedTarget) $('drop').hidden = true;
});
window.addEventListener('drop', e => {
  e.preventDefault();
  $('drop').hidden = true;
  chooseFile(e.dataTransfer.files);
});
demo('cooling');
