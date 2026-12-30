#!/usr/bin/env node
'use strict';

// DBS Connect release manager.
// Bumps the version, commits and tags it, pushes, then triggers the cloud
// build workflow. Optionally waits for the build and publishes a GitHub
// release with the built executables attached.

const fs = require('fs');
const path = require('path');
const readline = require('readline');
const { spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..', '..');
const REPO = 'dbsdeskza/dbs-connect';
const WORKFLOW = 'build-windows.yml';
const VERSION_FILE = path.join(ROOT, 'dbs', 'version.json');

function command(root, executable, args, capture = false) {
  console.log(`\n> ${executable} ${args.join(' ')}`);
  const result = spawnSync(executable, args, {
    cwd: root,
    encoding: 'utf8',
    stdio: capture ? ['ignore', 'pipe', 'pipe'] : 'inherit',
    shell: false
  });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    throw new Error(`${executable} failed (${result.status}): ${(result.stderr || '').trim()}`);
  }
  return capture ? (result.stdout || '').trim() : '';
}

function parseVersion(value) {
  const match = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/.exec(value);
  if (!match) throw new Error('Version must be a stable X.Y.Z version');
  return match.slice(1).map(Number);
}

function bumpVersion(version, kind) {
  const parts = parseVersion(version);
  const index = { major: 0, minor: 1, patch: 2 }[kind];
  parts[index]++;
  for (let i = index + 1; i < 3; i++) parts[i] = 0;
  return parts.join('.');
}

function readVersion() {
  try {
    return JSON.parse(fs.readFileSync(VERSION_FILE, 'utf8')).version;
  } catch {
    return '0.0.0';
  }
}

function writeVersion(version) {
  fs.writeFileSync(VERSION_FILE, JSON.stringify({ version }, null, 2) + '\n');
}

function ask(rl, question) {
  return new Promise(resolve => rl.question(question, answer => resolve(answer.trim())));
}

async function main() {
  console.log('DBS Connect release manager');
  console.log('Repository:', REPO);
  console.log('');

  const status = command(ROOT, 'git', ['status', '--porcelain'], true);
  if (status) {
    console.log('Working tree has uncommitted changes:');
    console.log(status);
    const rl0 = readline.createInterface({ input: process.stdin, output: process.stdout });
    const proceed = await ask(rl0, 'Continue anyway? (y/N): ');
    rl0.close();
    if (!/^y/i.test(proceed)) { console.log('Aborted.'); return; }
  }

  const branch = command(ROOT, 'git', ['rev-parse', '--abbrev-ref', 'HEAD'], true);
  if (branch !== 'main') {
    console.log(`Releases run from main, you are on ${branch}.`);
    const rl0 = readline.createInterface({ input: process.stdin, output: process.stdout });
    const proceed = await ask(rl0, 'Continue anyway? (y/N): ');
    rl0.close();
    if (!/^y/i.test(proceed)) { console.log('Aborted.'); return; }
  }

  const current = readVersion();
  console.log(`Current version: ${current}`);
  console.log('');
  console.log('  [1] Patch  ->', bumpVersion(current, 'patch'));
  console.log('  [2] Minor  ->', bumpVersion(current, 'minor'));
  console.log('  [3] Major  ->', bumpVersion(current, 'major'));
  console.log('  [4] Custom version');
  console.log('  [5] Rebuild current version (no bump)');
  console.log('  [6] Publish existing dist/ build (skip rebuild)');
  console.log(`  [7] Retry macOS CI build for v${current} (push main + trigger)`);
  console.log('  [0] Exit');

  const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
  const choice = await ask(rl, 'Choice: ');

  let version = current;
  let bump = false;
  let skipBuild = false;
  if (choice === '1') { version = bumpVersion(current, 'patch'); bump = true; }
  else if (choice === '2') { version = bumpVersion(current, 'minor'); bump = true; }
  else if (choice === '3') { version = bumpVersion(current, 'major'); bump = true; }
  else if (choice === '4') {
    version = await ask(rl, 'Version (X.Y.Z): ');
    parseVersion(version);
    bump = true;
  } else if (choice === '5') {
    bump = false;
  } else if (choice === '6') {
    bump = false;
    skipBuild = true;
  } else if (choice === '7') {
    rl.close();
    command(ROOT, 'git', ['push', 'origin', 'main']);
    command(ROOT, 'gh', ['workflow', 'run', 'build-macos.yml', '-R', REPO, '-f', 'role=both', '-f', `tag=v${current}`]);
    console.log(`macOS build triggered for v${current}. Track progress: https://github.com/${REPO}/actions/workflows/build-macos.yml`);
    console.log('DMGs attach to the release when the jobs finish (~25-75 min on arm64 runners).');
    return;
  } else {
    console.log('Aborted.');
    rl.close();
    return;
  }

  const notes = skipBuild ? '' : await ask(rl, 'Release notes (one line): ');
  const pub = await ask(rl, `Publish executables to GitHub release v${version} when done? (Y/n): `);
  const willPublish = !/^n/i.test(pub);
  const mac = willPublish
    ? await ask(rl, `Trigger macOS build on GitHub Actions and attach DMGs to v${version}? (Y/n): `)
    : 'n';
  const willMac = willPublish && !/^n/i.test(mac);
  rl.close();

  console.log(`\nRunning unattended for v${version} (build: ${!skipBuild}, publish: ${willPublish}, macOS CI: ${willMac})...`);

  if (bump) {
    writeVersion(version);
    command(ROOT, 'git', ['add', 'dbs/version.json']);
    command(ROOT, 'git', ['commit', '-m', `Release v${version}${notes ? ' - ' + notes : ''}`]);
    command(ROOT, 'git', ['tag', '-a', `v${version}`, '-m', `DBS Connect v${version}`]);
    command(ROOT, 'git', ['push', 'origin', 'main', '--follow-tags']);
  } else if (!skipBuild) {
    command(ROOT, 'git', ['push', 'origin', 'main']);
  }

  if (!skipBuild) {
    console.log(`\nBuilding v${version} locally (both roles)...`);
    console.log('This takes 10-30 minutes depending on cache. You can leave this running.');
    command(ROOT, 'powershell', ['-ExecutionPolicy', 'Bypass', '-File', path.join(ROOT, 'dbs', 'build-local.ps1'), '-Role', 'both', '-SkipBridge']);
  }

  if (willPublish) {
    const { execSync } = require('child_process');
    try {
      execSync(`node "${path.join(__dirname, 'publish.js')}" ${version}`, { cwd: ROOT, stdio: 'inherit' });
    } catch (e) {
      console.error('Publish failed:', e.message);
      process.exit(1);
    }
    if (willMac) {
      command(ROOT, 'gh', ['workflow', 'run', 'build-macos.yml', '-R', REPO, '-f', 'role=both', '-f', `tag=v${version}`]);
      console.log(`macOS build triggered for v${version}. Track progress: https://github.com/${REPO}/actions/workflows/build-macos.yml`);
    }
  } else {
    console.log(`Publish later with: node dbs\\scripts\\publish.js ${version}`);
  }
}

main().catch(error => {
  console.error('\nRelease failed:', error.message);
  process.exit(1);
});
