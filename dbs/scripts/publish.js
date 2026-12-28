#!/usr/bin/env node
'use strict';

// Publishes a DBS Connect GitHub release from the rolling build-artifacts
// prerelease: copies the built executables into the versioned release.
// Usage: node dbs/scripts/publish.js <version> [--wait]
//   --wait  first waits for the running build workflow to finish

const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..', '..');
const REPO = 'dbsdeskza/dbs-connect';
const WORKFLOW = 'build-windows.yml';

function run(args, capture = false) {
  console.log(`\n> gh ${args.join(' ')}`);
  const result = spawnSync('gh', args, {
    cwd: ROOT,
    encoding: 'utf8',
    stdio: capture ? ['ignore', 'pipe', 'pipe'] : 'inherit',
    shell: process.platform === 'win32'
  });
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error(`gh failed (${result.status}): ${(result.stderr || '').trim()}`);
  return capture ? (result.stdout || '').trim() : '';
}

function latestRunId() {
  const out = run(['run', 'list', '--workflow', WORKFLOW, '-R', REPO, '--limit', '1', '--json', 'databaseId,status,conclusion'], true);
  const runs = JSON.parse(out);
  if (!runs.length) throw new Error('No workflow runs found');
  return runs[0];
}

async function main() {
  const version = process.argv[2];
  const wait = process.argv.includes('--wait');
  if (!version || !/^\d+\.\d+\.\d+$/.test(version)) {
    console.error('Usage: node dbs/scripts/publish.js <version> [--wait]');
    process.exit(1);
  }

  if (wait) {
    const runInfo = latestRunId();
    console.log(`Watching build run ${runInfo.databaseId}...`);
    run(['run', 'watch', String(runInfo.databaseId), '-R', REPO, '--exit-status']);
  }

  const distDir = path.join(ROOT, 'dbs', 'dist', `v${version}`);
  fs.rmSync(distDir, { recursive: true, force: true });
  fs.mkdirSync(distDir, { recursive: true });

  console.log('Downloading executables from the build-artifacts prerelease...');
  run(['release', 'download', 'build-artifacts', '-R', REPO, '-D', distDir, '--clobber', '-p', '*.exe']);

  const exes = fs.readdirSync(distDir).filter(f => f.toLowerCase().endsWith('.exe')).map(f => path.join(distDir, f));
  if (!exes.length) throw new Error('No executables found in the build-artifacts prerelease. Did the build finish and upload?');
  console.log('Executables:', exes.map(e => path.basename(e)).join(', '));

  const tag = `v${version}`;
  const existing = run(['release', 'list', '-R', REPO, '--limit', '50'], true);
  if (existing.includes(tag)) {
    console.log(`Release ${tag} exists, uploading files to it...`);
    run(['release', 'upload', tag, ...exes, '--clobber', '-R', REPO]);
  } else {
    console.log(`Creating release ${tag}...`);
    run(['release', 'create', tag, ...exes, '-R', REPO, '--title', `DBS Connect v${version}`, '--generate-notes']);
  }
  console.log(`\nDone. Release: https://github.com/${REPO}/releases/tag/${tag}`);
}

main().catch(error => {
  console.error('\nPublish failed:', error.message);
  process.exit(1);
});
