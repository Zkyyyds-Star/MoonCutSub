// Build an offline document from the same compiled engine and input files as CI.
import {readFileSync, writeFileSync, mkdirSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {join} from 'node:path';
import {Script} from 'node:vm';
import {homedir} from 'node:os';

const root = fileURLToPath(new URL('../', import.meta.url));
const read = path => readFileSync(join(root, path), 'utf8');
const version = read('moon.mod').match(/^version\s*=\s*"([^"]+)"/m)[1];
const samples = {};
for (const name of ['studio', 'replay', 'replay-lag', 'wrong-line', 'shift', 'clipped', 'clean']) {
  const input = file => read('examples/' + name + '/' + file);
  samples[name] = {source: input('source.srt'), keep: input('keep.csv'), edited: input('edited.srt')};
  if (['studio', 'wrong-line'].includes(name)) samples[name].control = input('control.srt');
}
const bridge = read('_build/js/release/build/cmd/browser/browser.js');
const script = [
  'const core = (function(exports) {', bridge, 'return exports; })({});',
  'const samples = ' + JSON.stringify(samples).replaceAll('<', '\\u003c') + ';',
  read('demo/app.js'),
].join('\n');
if (/<\/script/i.test(script)) throw Error('Unexpected HTML end tag in script');
const escapeHtml = s => s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
// Include the license and notices of the standard library actually linked.
// Both files can change independently of the project's own version.
const core = join(process.env.MOON_HOME || join(homedir(), '.moon'), 'lib', 'core');
const library = file => readFileSync(join(core, file), 'utf8');
const revision = library('moon.mod').match(/^version\s*=\s*"([^"]+)"/m)[1];
const notice = read('THIRD_PARTY_NOTICES.txt').split('--- moonbitlang/core LICENSE ---')[0]
  .replace(/^Version in the build toolchain: .*$/m, 'Version in the build toolchain: ' + revision)
  + '--- moonbitlang/core LICENSE ---\n' + library('LICENSE') +
    '\n--- moonbitlang/core NOTICE ---\n' + library('NOTICE');
const assets = {
  VERSION: version,
  LICENSES: escapeHtml(read('LICENSE') + '\n' + notice),
  CSS: read('demo/style.css'),
  SCRIPT: script,
};
const html = read('demo/index.html').replace(/\{\{([A-Z]+)\}\}/g, (_, key) => assets[key]);
new Script(script, {filename: 'MoonCutSub.html'});
mkdirSync(join(root, '_build'), {recursive: true});
writeFileSync(join(root, '_build', 'THIRD_PARTY_NOTICES.txt'), notice);
const output = join(root, '_build', 'MoonCutSub.html');
writeFileSync(output, html);
console.log('Offline demo ' + version + ' · ' + output);
