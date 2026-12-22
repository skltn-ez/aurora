// One-way mirror of the Aurora design into design/project.
//   node tools/design-sync.mjs version
//       prints the design version this folder holds
//   node tools/design-sync.mjs apply <version> <downloadedProjectDir> <fileCount>
//       makes design/project match a complete download of the design's project/ folder
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'design');
const dest = path.join(root, 'project');
const stateFile = path.join(root, 'sync.json');
const sha = (f) => createHash('sha256').update(fs.readFileSync(f)).digest('hex');
const list = (dir) => fs.existsSync(dir)
  ? fs.readdirSync(dir, { recursive: true, withFileTypes: true }).filter((e) => e.isFile())
      .map((e) => path.relative(dir, path.join(e.parentPath, e.name)).split(path.sep).join('/')).sort()
  : [];
const fail = (msg) => { console.error(msg + '; nothing changed'); process.exit(1); };

const [cmd, version, from, count] = process.argv.slice(2);
if (cmd === 'version') {
  console.log(fs.existsSync(stateFile) ? JSON.parse(fs.readFileSync(stateFile, 'utf8')).version : 'none');
  process.exit(0);
}
if (cmd !== 'apply' || !version || !from || !count) {
  console.error('usage: version | apply <version> <downloadedProjectDir> <fileCount>');
  process.exit(2);
}

// Check the whole download first, so an incomplete one changes nothing.
const incoming = list(from);
if (incoming.length !== Number(count)) fail(`expected ${count} files, found ${incoming.length}`);
if (!incoming.includes('Main.dc.html') || !incoming.includes('canvas.json')) fail('Main.dc.html or canvas.json is missing');
if (fs.statSync(path.join(from, 'Main.dc.html')).size < 10000) fail('Main.dc.html looks cut short');

const before = list(dest);
const added = incoming.filter((f) => !before.includes(f));
const changed = incoming.filter((f) => before.includes(f) && sha(path.join(dest, f)) !== sha(path.join(from, f)));
const removed = before.filter((f) => !incoming.includes(f));
for (const f of [...added, ...changed]) {
  fs.mkdirSync(path.dirname(path.join(dest, f)), { recursive: true });
  fs.copyFileSync(path.join(from, f), path.join(dest, f));
}
for (const f of removed) fs.rmSync(path.join(dest, f));

const now = new Date().toISOString();
fs.writeFileSync(stateFile, JSON.stringify({ version, syncedAt: now, fileCount: incoming.length }, null, 2) + '\n');
const parts = [['added', added], ['changed', changed], ['removed', removed]].filter(([, l]) => l.length).map(([n, l]) => `${n} ${l.join(', ')}`);
if (parts.length) fs.appendFileSync(path.join(root, 'CHANGES.md'), `- ${now} (${version}): ${parts.join('; ')}\n`);
console.log(`design ${version}: ${parts.join('; ') || 'no file differences'} (${incoming.length} files)`);
