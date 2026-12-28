#!/usr/bin/env node
'use strict';

// Publishes a DBS Connect GitHub release from the latest successful cloud
// build: downloads the workflow artifacts and attaches the executables.
// Usage: node dbs/scripts/publish.js <version> [--wait]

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

  let runInfo = latestRunId();
  if (wait) {
    console.log(`Watching build run ${runInfo.databaseId}...`);
    run(['run', 'watch', String(runInfo.databaseId), '-R', REPO, '--exit-status']);
    runInfo = latestRunId();
  }
  if (runInfo.conclusion !== 'success') {
    throw new Error(`Latest build did not succeed (status=${runInfo.status} conclusion=${runInfo.conclusion}). Not publishing.`);
  }

  const distDir = path.join(ROOT, 'dbs', 'dist', `v${version}`);
  fs.rmSync(distDir, { recursive: true, force: true });
  fs.mkdirSync(distDir, { recursive: true });

  console.log('Downloading artifacts...');
  run(['run', 'download', String(runInfo.databaseId), '-R', REPO, '-D', distDir, '-p', 'dbsconnect-windows-*-portable']);

  // Flatten: artifacts land in per-artifact subfolders.
  const exes = [];
  for (const entry of fs.readdirSync(distDir)) {
    const sub = path.join(distDir, entry);
    if (!fs.statSync(sub).isDirectory()) continue;
    for (const f of fs.readdirSync(sub)) {
      if (f.toLowerCase().endsWith('.exe')) {
        const target = path.join(distDir, f);
        fs.copyFileSync(path.join(sub, f), target);
        exes.push(target);
      }
    }
  }
  if (!exes.length) throw new Error('No executables found in the downloaded artifacts');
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
