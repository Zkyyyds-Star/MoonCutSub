// Exercise the actual MoonBit browser binding and CLI after moon build --target js --release.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const build = join(root, '_build/js/release/build/cmd');
const { inspectEdit } = createRequire(import.meta.url)(join(build, 'browser/browser.js'));
const cli = join(build, 'main/main.js');

function compare(paths, tolerance, expectedExit) {
  const label = paths.join(' ') + ' @ ' + tolerance + ' ms';
  const inputs = paths.map(path => readFileSync(join(root, path), 'utf8'));
  const view = JSON.parse(inspectEdit(...inputs, tolerance));
  const result = spawnSync(process.execPath, [
    cli, ...paths, '--seconds', '--json', '--tolerance-ms', String(tolerance),
  ], { cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15_000 });
  if (result.error) throw result.error;
  assert.equal(result.status, expectedExit, label + '\n' + result.stderr);
  if (expectedExit === 2) {
    const index = ['source', 'keep', 'edited'].indexOf(view.part);
    assert.ok(index >= 0, label);
    assert.equal(result.stdout, '', label);
    assert.equal(result.stderr.trim(), 'MoonCutSub: ' + paths[index] + ':' + view.line + ': ' + view.error);
    assert.equal(view.report, undefined);
    return view;
  }
  assert.equal(result.stderr, '', label);
  assert.equal(view.error, undefined, label);
  assert.deepEqual(view.report, JSON.parse(result.stdout), label);
  assert.equal(view.report.schema, 'mooncutsub/v1');
  assert.equal(Number(view.report.findings.some(row => row.kind !== 'matched')), result.status, label);
  const exported = JSON.stringify(view.report);
  for (const text of [...view.source, ...view.edited]) {
    assert.ok(!exported.includes(JSON.stringify(text)), 'Subtitle in exported report: ' + label);
  }
  return view;
}

function sample(name, file, exit, clips, duration, tolerance = 0) {
  const paths = ['source.srt', 'keep.csv', file].map(f => join('examples', name, f));
  const view = compare(paths, tolerance, exit);
  assert.equal(view.clips, clips, name);
  assert.equal(view.duration, duration, name);
  for (const row of view.report.findings) {
    if ('source_index' in row) assert.ok(view.source[row.source_index], name);
    if ('edited_index' in row) assert.ok(view.edited[row.edited_index], name);
  }
  console.log('ok  browser/CLI', name, file, tolerance + ' ms', 'exit', exit);
}

sample('replay', 'edited.srt', 1, 2, 20000);
sample('shift', 'edited.srt', 1, 2, 20000);
sample('clipped', 'edited.srt', 1, 2, 20000);
sample('clean', 'edited.srt', 0, 3, 30000);
sample('wrong-line', 'edited.srt', 1, 2, 20000);
sample('wrong-line', 'control.srt', 0, 2, 20000);
sample('replay-lag', 'edited.srt', 1, 2, 4000);
sample('studio', 'edited.srt', 1, 3, 24000, 40);
sample('studio', 'control.srt', 0, 3, 24000, 40);
sample('studio', 'control.srt', 1, 3, 24000, 0);

// Swap input formats to exercise the error path without writing to the checkout.
const srt = join('examples', 'clean', 'source.srt');
const csv = join('examples', 'clean', 'keep.csv');
for (const [part, paths] of [
  ['source', [csv, csv, srt]], ['keep', [srt, srt, srt]], ['edited', [srt, csv, csv]],
]) {
  const view = compare(paths, 0, 2);
  assert.equal(view.part, part);
  assert.equal(view.line, 1);
}

const cue = '1\r\n00:00:00,000 --> 00:00:01,000\r\n';
const broken = cue + 'First\r\n00:00:02,000 --> 00:00:03,000\r\nSecond';
for (const [part, source, keep, edited] of [
  ['source', broken, '0,4', ''],
  ['keep', '', 'Start,End,Name\n0,1,"a\nb"\n1,oops', ''],
  ['edited', '', '0,4', broken],
]) {
  const view = JSON.parse(inspectEdit(source, keep, edited, 0));
  assert.equal(view.part, part);
  assert.equal(view.line, 4);
  assert.ok(view.error);
  assert.equal(view.report, undefined);
}

// Quoted strings, markup and line breaks belong to the local preview only.
const original = '原片 🎬 "quoted" \\ tab\t</script>\nA --> B';
const edited = '成片 <b>海风</b> & "rain"\n下一行';
const track = text => '\uFEFF' + cue + text.replaceAll('\n', '\r\n');
const view = JSON.parse(inspectEdit(track(original), '0,1,"take, one"', track(edited), 0));
assert.deepEqual(view.source, [original]);
assert.deepEqual(view.edited, [edited]);
assert.equal(view.report.findings[0].reason, 'text_changed');
assert.doesNotMatch(JSON.stringify(view.report), /原片|成片|quoted|script|下一行|海风|rain|take/);
console.log('ok  browser/CLI input errors, physical lines, local text and report privacy');
