// Presentation only. Parsing, projection, pairing and classification all run in MoonBit.
const $ = id => document.getElementById(id);
function el(tag, cls, text) {
  const n = document.createElement(tag);
  if (cls) n.className = cls;
  if (text != null) n.textContent = text;
  return n;
}
const kinds = {
  matched: ['匹配', '#86d3b3', '#e2f5ea', '#156445'],
  shifted: ['偏移', '#ffd17a', '#fff1cf', '#865411'],
  missing: ['缺失', '#ff9287', '#ffebe8', '#a0322c'],
  review: ['复核', '#c5adff', '#efe9ff', '#63409d'],
  extra: ['多余', '#86c9ff', '#e4f2ff', '#215c89']
};
const reasons = {
  exact:'时间和文字一致。', within_tolerance:'文字一致，两个端点的误差都在容差内。',
  no_export:'成片缺少这句字幕。请回看对应位置，确认这一遍是否需要补回。',
  no_source:'在保留的片段中没有找到对应原句，请确认是否有意添加。',
  clipped:'切点截断了原句，请对照声音和画面检查保留的部分。',
  clipped_unmatched:'切点截断了原句，且未找到成片字幕。请确认剩余片段是否需要字幕。',
  text_changed:'文字发生了变化，请确认是否有意改写。',
  ambiguous:'对应关系不唯一，请检查是否拆句、合句或存在重复内容。'
};
const inputs = {source:'原片 SRT', keep:'保留清单 CSV', edited:'成片 SRT'};
const limit = 2 * 1024 * 1024;
const size = 30;
let current, data, all, visible, selected, corrected = false, page = 0;
const pad = n => String(n).padStart(2, '0');
function stamp(t, ms = true) {
  const h = Math.floor(t / 3600000);
  return (h ? pad(h) + ':' : '') + pad(Math.floor(t / 60000) % 60) + ':' +
    pad(Math.floor(t / 1000) % 60) + (ms ? '.' + String(t % 1000).padStart(3,'0') : '');
}
const start = f => f.expected_start_ms ?? f.actual_start_ms;
const delta = n => n ? (n > 0 ? '晚 ' : '早 ') + Math.abs(n) + ' ms' : '准时';
function describe(f) {
  if (f.reason === 'timing' || f.reason === 'within_tolerance') {
    const a = f.delta_start_ms, b = f.delta_end_ms;
    const offsets = a === b ? '起止均' + delta(a) : '开始' + delta(a) + '，结束' + delta(b);
    return offsets + (f.reason === 'timing' ? '，超出容差。' : '，在容差内。');
  }
  return reasons[f.reason] || f.reason;
}
function badge(kind) {
  const [name,, tint, label] = kinds[kind];
  const tag = el('span','badge',name);
  tag.style.setProperty('--tint',tint);
  tag.style.setProperty('--label',label);
  return tag;
}
function inspect(value) {
  const tol = $('tol');
  if (!tol.checkValidity()) {
    tol.reportValidity();
    return null;
  }
  return JSON.parse(core.inspectEdit(value.source, value.keep, value.edited, tol.valueAsNumber));
}
function load(value, result, mode) {
  $('tol').defaultValue = $('tol').value;
  current = value;
  data = result;
  const custom = $('sample').value === 'custom';
  const hasControl = samples[$('sample').value]?.control;
  $('compare').hidden = !hasControl;
  $('compare').textContent = corrected ? '查看原导出' : '查看修正版';
  $('variant').textContent = custom ? '本地文件' : corrected ? '修正对照' : '示例导出';
  $('meta').textContent = data.clips + ' 个片段 · ' + stamp(data.duration, data.duration % 1000 !== 0) +
    ' · 原片 ' + data.source.length + ' 条 · 成片 ' + data.edited.length + ' 条';
  all = data.report.findings.slice().sort((a,b) => start(a) - start(b));
  const counts = data.report.summary;
  const issues = all.length - counts.matched;
  $('status').textContent = !all.length ? '没有字幕记录' : issues ? issues + ' 条需要检查' : '全部匹配';
  $('legend').replaceChildren();
  $('filter').replaceChildren();
  for (const [kind, [label,tone]] of Object.entries(kinds)) {
    const b = el('button');
    b.append(el('i','dot'),label,el('b','',counts[kind]));
    b.style.setProperty('--tone',tone);
    b.dataset.kind = kind;
    b.disabled = !counts[kind];
    b.onclick = () => filter($('filter').value === kind ? 'all' : kind);
    $('legend').append(b);
  }
  for (const [key, name, count] of [
    ['issues','只看问题',issues], ['all','全部记录',all.length],
    ...Object.keys(kinds).map(k => [k, kinds[k][0], counts[k]])
  ]) {
    const option = new Option(name + ' (' + count + ')',key);
    option.disabled = !count && key !== 'all';
    $('filter').add(option);
  }
  const fallback = issues ? 'issues' : 'all';
  filter(mode && (mode === 'all' || counts[mode]) ? mode : fallback);
}
function sample() {
  const key = $('sample').value;
  const item = samples[key];
  if (!item) return;
  const value = {...item, edited: corrected ? item.control : item.edited};
  load(value, inspect(value));
}
$('sample').onchange = () => {
  corrected = false;
  $('tol').value = $('sample').value === 'studio' ? 40 : 0;
  sample();
};
$('compare').onclick = () => {
  if (!$('tol').reportValidity()) return;
  corrected = !corrected;
  sample();
};
$('tol').onchange = () => {
  if (!$('tol').reportValidity()) {
    $('tol').value = $('tol').defaultValue;
    return;
  }
  load(current,inspect(current),$('filter').value);
};
$('filter').onchange = () => filter($('filter').value);
function filter(mode, target) {
  $('filter').value = mode;
  for (const b of $('legend').children) b.setAttribute('aria-pressed', String(b.dataset.kind === mode));
  visible = all.filter(f => mode === 'all' || (mode === 'issues' ? f.kind !== 'matched' : f.kind === mode));
  choose(target || visible[0]);
}
function choose(f) {
  selected = f;
  const index = visible.indexOf(f);
  page = Math.max(0, Math.floor(index / size));
  const list = $('rows');
  const oldScroll = list.scrollTop;
  list.replaceChildren();
  if (!f) list.append(el('p','','没有可显示的记录。'));
  let active;
  for (const item of visible.slice(page * size, (page + 1) * size)) {
    const b = el('button','record');
    const content = el('span');
    const label = item.source_id != null ? '原片 #' + item.source_id + ' · 清单第 ' + item.clip_line + ' 行'
      : '成片 #' + item.edited_id;
    const text = data.source[item.source_index] ?? data.edited[item.edited_index];
    content.append(el('strong','',text.slice(0,120)),el('small','',label));
    b.append(el('span','time',stamp(start(item),false)),content,badge(item.kind),el('span','','›'));
    b.setAttribute('aria-current',String(item === f));
    b.onclick = () => {
      choose(item);
      if (matchMedia('(max-width:850px)').matches) $('detail').scrollIntoView({block:'nearest'});
    };
    if (item === f) active = b;
    list.append(b);
  }
  list.scrollTop = oldScroll;
  if (active) {
    const rect = active.getBoundingClientRect(), box = list.getBoundingClientRect();
    if (rect.bottom > box.bottom) list.scrollTop += rect.bottom - box.bottom;
    if (rect.top < box.top) list.scrollTop -= box.top - rect.top;
  }
  $('pages').hidden = visible.length <= size;
  $('page').textContent = (page + 1) + ' / ' + Math.ceil(visible.length / size);
  $('prevPage').disabled = !page;
  $('nextPage').disabled = (page + 1) * size >= visible.length;
  $('pos').textContent = (index + 1) + ' / ' + visible.length;
  $('prev').disabled = index <= 0;
  $('nextItem').disabled = index + 1 >= visible.length;
  detail(f);
  draw();
}
$('prev').onclick = () => choose(visible[visible.indexOf(selected)-1]);
$('nextItem').onclick = () => choose(visible[visible.indexOf(selected)+1]);
$('prevPage').onclick = () => choose(visible[(page-1)*size]);
$('nextPage').onclick = () => choose(visible[(page+1)*size]);

// Highlight the changed span only in the preview. Keep the underlying cues as text.
function highlight(node, a, b) {
  const aa = Array.from(a), bb = Array.from(b);
  let i = 0, j = 0;
  while (i < Math.min(aa.length,bb.length) && aa[i] === bb[i]) i++;
  while (j < Math.min(aa.length,bb.length)-i && aa.at(-1-j) === bb.at(-1-j)) j++;
  const end = aa.length - j;
  node.append(aa.slice(0,i).join(''),el('mark','',aa.slice(i,end).join('')),aa.slice(end).join(''));
}
function detail(f) {
  const box = $('detail');
  box.replaceChildren();
  if (!f) {
    box.append(el('p','','两轨没有可核对的字幕，请检查输入和保留区间。'));
    return;
  }
  const explain = el('div','explain');
  explain.append(badge(f.kind),el('span','',describe(f)));
  box.append(explain);
  const a = data.source[f.source_index], b = data.edited[f.edited_index];
  for (const original of [true,false]) {
    const text = original ? a : b, prefix = original ? 'expected_' : 'actual_';
    const time = text == null ? '' : stamp(f[prefix+'start_ms']) + ' – ' + stamp(f[prefix+'end_ms']);
    const line = original ? '预期' + (a == null ? '' : ' · 原片 #' + f.source_id + ' · 清单第 ' + f.clip_line + ' 行')
      : '实际' + (b == null ? '' : ' · 成片 #' + f.edited_id);
    const row = el('div','cue'), label = el('div','cue-label'), caption = el('div','cue-text');
    label.append(el('b','',line), el('span','',time));
    if (text == null) {
      caption.classList.add('empty');
      caption.textContent = f.candidate_count ? '没有唯一对应项' : original ? '无对应原句' : '未找到这次播放的字幕';
    } else if (f.reason === 'text_changed') {
      highlight(caption,text,original ? b : a);
    } else caption.textContent = text;
    row.append(label, caption);
    box.append(row);
  }
  if (f.candidate_count) {
    const ids = f.candidates.map(i => a == null ? '原片 #' + data.report.findings[i].source_id +
      '（行 ' + data.report.findings[i].clip_line + '）' : '成片第 ' + (i + 1) + ' 条');
    box.append(el('p','',f.candidate_count + ' 个候选 · ' + ids.join('、') + (ids.length < f.candidate_count ? '…' : '')));
  }
}

// The chart is an overview. Exact values, duplicate IDs and overlaps stay in the list.
const canvas = $('timeline');
let bars = [];
function draw() {
  const w = canvas.clientWidth, h = canvas.clientHeight;
  const dpr = window.devicePixelRatio || 1;
  canvas.width = Math.round(w * dpr);
  canvas.height = Math.round(h * dpr);
  const ctx = canvas.getContext('2d');
  ctx.scale(dpr,dpr);
  const max = all.reduce((t,f) => Math.max(t,f.actual_end_ms || 0),data.duration);
  const x = t => 2 + t / max * (w - 4);
  const steps = Math.max(2,Math.min(8,Math.floor(w / (max >= 3600000 ? 115 : 85))));
  ctx.fillStyle = '#203f42';
  for (const y of [40,86]) ctx.fillRect(0,y,w,34);
  ctx.font = '12px Consolas,monospace';
  ctx.fillStyle = '#afc8c3';
  for (let i = 0; i <= steps; i++) {
    const t = Math.round(max * i / steps), xx = x(t);
    ctx.textAlign = i === 0 ? 'left' : i === steps ? 'right' : 'center';
    ctx.fillText(stamp(t,max < steps * 1000),xx,17);
    ctx.strokeStyle = '#426064';
    ctx.beginPath(); ctx.moveTo(xx,28); ctx.lineTo(xx,126); ctx.stroke();
  }
  bars = [];
  function bar(item,original) {
    const prefix = original ? 'expected_' : 'actual_';
    const startMs = item[prefix + 'start_ms'], endMs = item[prefix + 'end_ms'];
    if (startMs == null) return;
    const y = original ? 41 : 87;
    const l = x(startMs), len = Math.max(1.5,x(endMs) - l - 2);
    const label = '#' + (original ? item.source_id : item.edited_id);
    ctx.fillStyle = kinds[item.kind][1];
    ctx.beginPath(); ctx.roundRect(l,y,len,32,Math.min(len/2,5)); ctx.fill();
    if (item === selected) {
      ctx.strokeStyle = '#ffffff';
      ctx.lineWidth = 2;
      ctx.beginPath(); ctx.roundRect(l-1,y-2,len+2,36,5); ctx.stroke();
    }
    ctx.font = 'bold 12px Consolas,monospace';
    if (len >= ctx.measureText(label).width + 10) {
      ctx.fillStyle = '#103135'; ctx.textAlign = 'center';
      ctx.fillText(label,l + len/2,y+20);
    }
    bars.push({item, l, r:l+len, y});
  }
  function row(f) { bar(f,true); bar(f,false); }
  for (const f of all) if (f !== selected) row(f);
  if (selected) row(selected);
}
function hit(e) {
  return bars.findLast(b => e.offsetX >= b.l && e.offsetX <= b.r &&
    e.offsetY >= b.y && e.offsetY <= b.y + 32)?.item;
}
canvas.onclick = e => {
  const f = hit(e);
  if (f) filter(visible.includes(f) ? $('filter').value : 'all',f);
};
canvas.onmousemove = e => {
  const f = hit(e);
  canvas.style.cursor = f ? 'pointer' : 'default';
  canvas.title = f ? stamp(start(f)) + ' · ' + kinds[f.kind][0] : '';
};
new ResizeObserver(draw).observe(canvas);

$('export').onclick = () => {
  const blob = new Blob([JSON.stringify(data.report,null,2) + '\n'],{type:'application/json'});
  const link = el('a');
  link.href = URL.createObjectURL(blob);
  link.download = 'MoonCutSub.json';
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href),30000);
};
const editor = $('editor');
for (const button of document.querySelectorAll('.dismiss')) {
  button.onclick = () => button.closest('dialog').close();
}
$('license').onclick = () => $('licenses').showModal();
const importFields = [];
function error(message) {
  const alert = $('error');
  if (alert.textContent !== message) alert.textContent = message;
}
function updateImports() {
  const errors = [];
  for (const {text,open,reading,problem} of importFields) {
    text.disabled = open.disabled = Boolean(reading);
    text.setAttribute('aria-invalid',String(Boolean(problem)));
    if (problem) errors.push(problem);
  }
  const busy = importFields.some(field => field.reading);
  $('clear').disabled = busy;
  $('run').disabled = busy || errors.length > 0;
  error(errors.length ? errors.join(' ') + ' 已保留原内容，请重新选取文件或编辑对应的输入框。' : '');
}
function resetInputs(value) {
  for (const field of importFields) {
    field.reading = null;
    field.problem = '';
    field.text.value = value?.[field.key] ?? '';
  }
  $('seconds').checked = Boolean(value);
  updateImports();
}
for (const [key,label] of Object.entries(inputs)) {
  const group = el('div','field'), head = el('div','file-head');
  const name = el('label','',label), open = el('button','','选取文件');
  const file = el('input'), text = el('textarea');
  const field = {key,open,text,reading:null,problem:''};
  importFields.push(field);
  file.type = 'file';
  file.accept = key === 'keep' ? '.csv,.txt' : '.srt,.txt';
  file.hidden = true;
  name.htmlFor = text.id = key;
  text.setAttribute('aria-errormessage','error');
  text.spellcheck = false;
  text.autocomplete = 'off';
  text.placeholder = key === 'keep' ? 'Start,End,Name\n0,8,开场' : '1\n00:00:01,000 --> 00:00:03,000\n字幕正文';
  open.setAttribute('aria-label','选取' + label);
  open.onclick = () => file.click();
  text.oninput = () => {
    if (key === 'keep') $('seconds').checked = false;
    field.problem = '';
    updateImports();
  };
  file.onchange = async () => {
    const input = file.files[0];
    if (!input) return;
    file.value = '';
    field.reading = input;
    updateImports();
    // An empty track is valid. Only replace the draft after a successful read.
    let content, problem;
    if (input.size > limit) {
      problem = label + ' 超过 2 MiB，请用命令行核对。';
    } else {
      try {
        content = new TextDecoder('utf-8',{fatal:true,ignoreBOM:true}).decode(await input.arrayBuffer());
      } catch {
        problem = label + ' 读取失败，请确认文件可读且采用 UTF-8 编码。';
      }
    }
    // The user may have closed and reopened the editor during the read.
    if (field.reading !== input) return;
    field.reading = null;
    if (problem) {
      field.problem = problem;
      updateImports();
    } else {
      text.value = content;
      text.oninput();
    }
  };
  head.append(name,open);
  group.append(head,text,file);
  $('fields').append(group);
}
$('open').onclick = () => {
  if (!$('tol').reportValidity()) return;
  resetInputs(current);
  editor.showModal();
};
$('clear').onclick = () => {
  resetInputs();
  $('source').focus();
};
$('run').onclick = () => {
  if ($('run').disabled) return;
  if (!$('seconds').checked) return error('请确认保留清单的单位和顺序。');
  const value = {};
  for (const [key,label] of Object.entries(inputs)) {
    value[key] = $(key).value;
    if (new Blob([value[key]]).size > limit) return error(label + ' 超过 2 MiB，请用命令行核对。');
  }
  const result = inspect(value);
  if (result.error) {
    const field = $(result.part), lines = field.value.split('\n');
    const offset = lines.slice(0,result.line - 1).reduce((sum,s) => sum + s.length + 1,0);
    field.focus();
    field.setSelectionRange(offset,offset + (lines[result.line - 1] || '').length);
    return error(inputs[result.part] + ' 第 ' + result.line + ' 行 · ' + result.error);
  }
  corrected = false;
  $('sample').value = 'custom';
  load(value,result);
  editor.close();
};
sample();
