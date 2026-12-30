// Exercise the offline editor's actual event handlers without a browser dependency.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createContext, runInContext } from 'node:vm';

const ui = {}, pickers = {}, submitted = [];
function control() {
  return {
    value: '', disabled: false, setAttribute() {}, focus() {},
    append(...children) {
      const picker = children.find(node => node.type === 'file');
      if (picker) {
        const text = children.find(node => node.id);
        ui[text.id] = text;
        pickers[text.id] = picker;
      }
    },
  };
}
const initial = {source: 'source draft', keep: '0,3', edited: 'edited draft'};
const context = createContext({
  Blob, TextDecoder, initial, samples: {},
  document: {
    createElement: control, getElementById: id => ui[id] ??= control(),
    querySelectorAll: () => [],
  },
  ResizeObserver: class { observe() {} },
  core: { inspectEdit(...args) { submitted.push(args); return '{}'; } },
});
runInContext(readFileSync(new URL('../demo/app.js', import.meta.url), 'utf8'), context);
// Supply an existing report and omit chart rendering. check_browser.mjs covers the engine.
runInContext('current = initial; load = value => { current = value; };', context);
ui.tol.reportValidity = ui.tol.checkValidity = () => true;
ui.editor.showModal = () => { ui.editor.open = true; };
ui.editor.close = () => { ui.editor.open = false; ui.editor.onclose?.(); };
ui.open.onclick();

function choose(key, file) {
  pickers[key].files = [file];
  return pickers[key].onchange();
}
function edit(key, value) {
  ui[key].value = value;
  ui[key].oninput();
}
const tooLarge = new Blob(['a'.repeat(2 * 1024 * 1024 + 1)]);
await choose('edited', tooLarge);
assert.equal(ui.edited.value, initial.edited);
assert.match(ui.error.textContent, /成片 SRT.*2 MiB/);
edit('source', 'updated draft');
assert.match(ui.error.textContent, /成片 SRT/);
assert.equal(ui.run.disabled, true);
ui.run.onclick();
assert.equal(submitted.length, 0, 'an unreadable track must not reach the engine');

// Each failure must be resolved independently, including an invalid UTF-8 file.
await choose('source', new Blob([Uint8Array.of(0xff)]));
assert.equal(ui.source.value, 'updated draft');
assert.match(ui.error.textContent, /原片 SRT.*UTF-8/);
edit('source', initial.source);
assert.match(ui.error.textContent, /成片 SRT/);
assert.equal(ui.run.disabled, true);
await choose('edited', new Blob([]));
assert.equal(ui.error.textContent, '');
assert.equal(ui.run.disabled, false);
ui.run.onclick();
assert.deepEqual(submitted[0].slice(0, 3), [initial.source, initial.keep, '']);

ui.open.onclick();
await choose('keep', { size: 10, async arrayBuffer() { throw Error('read failed'); } });
assert.equal(ui.keep.value, initial.keep);
assert.equal(ui.run.disabled, true);
await choose('keep', new Blob(['0,5']));
assert.equal(ui.keep.value, '0,5');
assert.equal(ui.seconds.checked, false);
assert.equal(ui.error.textContent, '');
await choose('source', tooLarge);
ui.clear.onclick();
assert.equal(ui.error.textContent, '');
assert.equal(ui.run.disabled, false);
assert.equal(ui.source.value, '');

// Interleave two reads without timers. A dismissed draft can finish after reopening.
const delayed = Promise.withResolvers();
const stale = choose('edited', { size: 3, arrayBuffer: () => delayed.promise });
await choose('source', tooLarge.slice(0, -1));
assert.equal(ui.source.value.length, 2 * 1024 * 1024);
assert.equal(ui.edited.disabled, true);
assert.equal(ui.clear.disabled, true);
assert.equal(ui.run.disabled, true);
ui.editor.close();
ui.open.onclick();
assert.equal(ui.edited.disabled, false);
edit('edited', 'new draft');
delayed.resolve(new TextEncoder().encode('old').buffer);
await stale;
assert.equal(ui.edited.value, 'new draft');
assert.equal(ui.run.disabled, false);
console.log('ok  file import errors, per-field recovery, empty tracks, reset and concurrent reads');
