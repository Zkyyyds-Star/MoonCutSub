// Exercise the compiled CLI as an external consumer, independent of its matcher.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const entry = process.argv[2]
  ? resolve(process.argv[2])
  : join(root, '_build/js/release/build/cmd/main/main.js');
const originals = new Map();

function inputs(name, exportFile = 'edited.srt') {
  return ['source.srt', 'keep.csv', exportFile].map(file => {
    const path = join(root, 'examples', name, file);
    if (!originals.has(path)) originals.set(path, readFileSync(path));
    return path;
  });
}

function run(label, args, status) {
  const result = spawnSync(process.execPath, [entry, ...args], {
    cwd: root, encoding: 'utf8', windowsHide: true, timeout: 15_000,
  });
  if (result.error) throw result.error;
  assert.equal(result.status, status,
    `${label}: expected exit ${status}, got ${result.status}\n${result.stderr}\n${result.stdout}`);
  return result.stdout;
}

function check(name, counts, expected, exportFile = 'edited.srt', tolerance = 0) {
  const totals = { matched: 0, missing: 0, extra: 0, shifted: 0, review: 0, ...counts };
  const exit = totals.missing + totals.extra + totals.shifted + totals.review ? 1 : 0;
  const output = run(name, [...inputs(name, exportFile), '--seconds', '--json',
    '--tolerance-ms', String(tolerance)], exit);
  const report = JSON.parse(output);
  assert.equal(report.schema, 'mooncutsub/v1', name);
  assert.ok(Array.isArray(report.findings), `${name}: missing findings array`);
  for (const [kind, total] of Object.entries(totals)) {
    assert.equal(report.summary[kind], total, `${name}: wrong summary for ${kind}`);
    assert.equal(report.findings.filter(f => f.kind === kind).length, total,
      `${name}: findings disagree with summary for ${kind}`);
  }
  // Remove each matched record so one actual cue cannot satisfy two expectations.
  const unused = report.findings.slice();
  for (const fields of expected) {
    const index = unused.findIndex(f =>
      Object.entries(fields).every(([key, value]) => f[key] === value));
    assert.ok(index >= 0, `${name}: missing ${JSON.stringify(fields)}\ngot ${output}`);
    unused.splice(index, 1);
  }
  assert.deepEqual(unused, [], `${name}: unexpected findings`);
  console.log(`ok  ${name}/${exportFile} (exit ${exit})`);
}

function matched(source, line, edited, start, end) {
  return {
    kind: 'matched', source_id: source, clip_line: line, edited_id: edited,
    expected_start_ms: start, expected_end_ms: end,
    actual_start_ms: start, actual_end_ms: end,
  };
}

const first = matched(7, 2, 1, 1000, 3000);
const second = {
  source_id: 7, clip_line: 3, expected_start_ms: 11000, expected_end_ms: 13000,
};

check('replay', { matched: 1, missing: 1 }, [
  first,
  { ...second, kind: 'missing' },
]);

// A time-only comparison sees identical cue IDs and exactly the same
// intervals. The one-character substitution must still trigger a review.
const asText = file => originals.get(file).toString('utf8').replace(/\r\n/g, '\n').trimEnd();
const control = asText(inputs('wrong-line', 'control.srt')[2]);
const changed = asText(inputs('wrong-line')[2]);
assert.notEqual(changed, control);
assert.equal(changed.replace('油', '水'), control);
check('wrong-line', { matched: 2 }, [
  first, matched(7, 3, 2, 11000, 13000),
], 'control.srt');
check('wrong-line', { matched: 1, review: 1 }, [
  first,
  {
    ...second, kind: 'review', reason: 'text_changed', edited_id: 2,
    actual_start_ms: 11000, actual_end_ms: 13000,
  },
]);

check('shift', { shifted: 1 }, [
  {
    ...second, kind: 'shifted', edited_id: 1,
    actual_start_ms: 16000, actual_end_ms: 18000,
    delta_start_ms: 5000, delta_end_ms: 5000,
  },
]);

check('clipped', { review: 1, extra: 1 }, [
  {
    kind: 'review', reason: 'clipped', source_id: 4, clip_line: 2, edited_id: 1,
    expected_start_ms: 9000, expected_end_ms: 10000,
    actual_start_ms: 9000, actual_end_ms: 10000,
  },
  { kind: 'extra', edited_id: 2, actual_start_ms: 15000, actual_end_ms: 17000 },
]);

check('clean', { matched: 3 }, [
  first,
  matched(4, 3, 2, 12000, 14000),
  matched(7, 4, 3, 21000, 23000),
]);

const [source, , edited] = inputs('clean');
check('replay-lag', { shifted: 4 }, Array.from({length: 4}, (_, i) => ({
  kind: 'shifted', source_id: 7 + (i % 2), clip_line: i < 2 ? 2 : 3,
  edited_id: i + 1, expected_start_ms: i * 1000, actual_start_ms: i * 1000 + 2000,
  delta_start_ms: 2000, delta_end_ms: 2000,
})));

const rounded = [
  {...matched(12, 2, 1, 1000, 3000), actual_end_ms: 3008, reason: 'within_tolerance'},
  {...matched(13, 2, 2, 3000, 5000), actual_start_ms: 3008, reason: 'within_tolerance'},
];
const windowShot = [matched(21, 3, 4, 9000, 11000), matched(22, 3, 5, 12000, 15000)];
check('studio', {matched: 4, shifted: 1, missing: 1, review: 1, extra: 1}, [
  ...rounded,
  {kind:'shifted', source_id:14, edited_id:3, delta_start_ms:300, delta_end_ms:300},
  ...windowShot,
  {kind:'missing', source_id:21, clip_line:4, expected_start_ms:17000, expected_end_ms:19000},
  {kind:'review', reason:'text_changed', source_id:22, edited_id:6, clip_line:4, delta_start_ms:0},
  {kind:'extra', edited_id:7, actual_start_ms:23000},
], 'edited.srt', 40);
check('studio', {matched: 7}, [
  ...rounded, matched(14, 2, 3, 6000, 7500), ...windowShot,
  matched(21, 4, 6, 17000, 19000), matched(22, 4, 7, 20000, 23000),
], 'control.srt', 40);

run('help', ['--help'], 0);
run('missing time unit', inputs('clean'), 2);
run('SRT passed as CSV', [source, source, edited, '--seconds', '--json'], 2);
for (const [path, bytes] of originals) {
  assert.deepEqual(readFileSync(path), bytes, `Modified input: ${path}`);
}
console.log(`ok  help, invalid inputs, ${originals.size} unchanged files`);
