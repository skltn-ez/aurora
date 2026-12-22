// Checks the release setup without building anything. Run it before tagging:
//   node tools/release-check.mjs            checks the files and the version in pubspec.yaml
//   node tools/release-check.mjs v0.1.0     also checks that the tag matches the version
// Exits with 1 and a list of problems when something is wrong. Reads files only.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const read = (rel) => fs.readFileSync(path.join(root, rel), 'utf8');
const problems = [];
const ok = [];
const check = (cond, good, bad) => (cond ? ok.push(good) : problems.push(bad));

// 1. Version in pubspec.yaml: name without +, and a whole-number build code after the +.
const pubspec = read('pubspec.yaml');
const versionLine = pubspec.match(/^version:\s*(\S+)/m)?.[1] ?? '';
const [name = '', code = ''] = versionLine.split('+');
check(/^\d+\.\d+\.\d+$/.test(name) && /^\d+$/.test(code), `pubspec version ${name} (code ${code})`,
  `pubspec.yaml version must look like 1.2.3+4, found "${versionLine}"`);

// 2. Optional tag argument.
const tag = process.argv[2];
if (tag !== undefined) {
  check(tag === `v${name}`, `tag ${tag} matches pubspec version`,
    `tag ${tag} does not match pubspec version v${name}`);
}

// 3. Workflows exist and every action is pinned to a full commit SHA with a version comment.
const workflowFiles = ['.github/workflows/check.yml', '.github/workflows/release.yml'];
for (const file of workflowFiles) {
  if (!fs.existsSync(path.join(root, file))) {
    problems.push(`${file} is missing`);
    continue;
  }
  const text = read(file);
  const uses = [...text.matchAll(/^\s*(?:-\s*)?uses:\s*(\S+)(.*)$/gm)];
  for (const [, ref, rest] of uses) {
    const pinned = /@[0-9a-f]{40}$/.test(ref) && /#\s*v\d/.test(rest);
    check(pinned, `${file}: ${ref.split('@')[0]} pinned`,
      `${file}: "${ref}" is not pinned to a 40-character SHA with a "# vX" comment`);
  }
  check(!/TODO-SHA/.test(text), `${file}: no TODO-SHA left`, `${file} still contains TODO-SHA`);
  check(/flutter-version:\s*'3\.50\.4'/.test(text), `${file}: Flutter 3.50.4`,
    `${file} does not pin Flutter 3.50.4`);
  check(!/echo[^\n]*\$\{\{\s*secrets\./.test(text), `${file}: secrets are not echoed`,
    `${file} echoes a secret`);
}

// 4. check.yml: no secrets, read-only token.
if (fs.existsSync(path.join(root, workflowFiles[0]))) {
  const check1 = read(workflowFiles[0]);
  check(!/secrets\./.test(check1), 'check.yml uses no secrets', 'check.yml must not use secrets');
  check(/^permissions:\n\s+contents: read\s*$/m.test(check1), 'check.yml permissions: contents read',
    'check.yml must set permissions: contents: read');
}

// 5. release.yml: tag trigger, secrets and variables, write permission only in publish.
if (fs.existsSync(path.join(root, workflowFiles[1]))) {
  const rel = read(workflowFiles[1]);
  check(/tags:\s*\n\s+- 'v\*\.\*\.\*'/.test(rel), 'release.yml runs on tags v*.*.*',
    'release.yml must trigger only on tags v*.*.*');
  for (const s of ['AURORA_KEYSTORE_BASE64', 'AURORA_KEYSTORE_PASSWORD', 'AURORA_KEY_ALIAS']) {
    check(rel.includes(`secrets.${s}`), `release.yml reads ${s}`, `release.yml does not read secret ${s}`);
  }
  check(rel.includes('vars.AURORA_CERT_SHA256'), 'release.yml checks AURORA_CERT_SHA256',
    'release.yml must compare the certificate with vars.AURORA_CERT_SHA256');
  check(/^permissions:\n\s+contents: read\s*$/m.test(rel), 'release.yml default permissions: read',
    'release.yml default permissions must be contents: read');
  const publishBlock = rel.slice(rel.indexOf('  publish:'));
  const buildBlock = rel.slice(0, rel.indexOf('  publish:'));
  check(/permissions:\n\s+contents: write/.test(publishBlock), 'contents: write only in publish',
    'publish job must have contents: write');
  check(!/contents: write/.test(buildBlock), 'build job has no write permission',
    'build job must not have contents: write');
  check(rel.includes('--pattern "aurora-*.apk"') && rel.includes('release/aurora-*.apk'),
    'release asset names aurora-<version>.apk', 'release.yml must publish aurora-<version>.apk');
  check(rel.includes('aurora-*.apk.sha256') || rel.includes('aurora-$NAME.apk.sha256'),
    'release asset aurora-<version>.apk.sha256 published', 'release.yml must write aurora-<version>.apk.sha256');
  check(rel.includes('always()') && rel.includes('rm -rf "$RUNNER_TEMP/aurora-signing"'),
    'keystore removed in always() step', 'release.yml must delete the keystore in an always() step');
}

// 6. The app's updater reads these names: aurora-<version>.apk and aurora-<version>.apk.sha256.
const checker = read('lib/platform/updates/src/checker.dart');
check(checker.includes("r'^aurora-(.+)\\.apk$'") && checker.includes("r'^aurora-(.+)\\.apk\\.sha256$'"),
  'updater expects aurora-<version>.apk and .sha256', 'lib/platform/updates/src/checker.dart asset names changed; match release.yml');

// 7. Gradle: release never falls back to the debug key, and stops without a key.
const gradle = read('android/app/build.gradle.kts');
check(!/signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)/.test(gradle),
  'gradle never signs release with debug', 'build.gradle.kts signs release with the debug key');
check(gradle.includes('GradleException') && gradle.includes('Nothing was built'),
  'gradle stops without a key', 'build.gradle.kts must stop release builds without a signing key');

// 8. Documentation.
const docPath = 'docs/RELEASE.md';
if (!fs.existsSync(path.join(root, docPath))) {
  problems.push(`${docPath} is missing`);
} else {
  const doc = read(docPath);
  check(/back ?up/i.test(doc), 'RELEASE.md explains the key backup', 'docs/RELEASE.md must explain the key backup');
}

for (const line of ok) console.log(`ok   ${line}`);
for (const line of problems) console.log(`FAIL ${line}`);
if (problems.length) {
  console.log(`${problems.length} problem(s) found.`);
  process.exit(1);
}
console.log(`All ${ok.length} checks passed.`);
