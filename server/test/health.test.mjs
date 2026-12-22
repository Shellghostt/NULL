import { spawn } from 'node:child_process';
import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { setTimeout as delay } from 'node:timers/promises';
import { after, before, test } from 'node:test';

const root = fileURLToPath(new URL('../', import.meta.url));
const cli = path.join(root, 'node_modules/wrangler/bin/wrangler.js');
const children = new Set();
let state;
let base;

function start(args) {
  const child = spawn(process.execPath, [cli, ...args], {
    cwd: root,
    env: { ...process.env, WRANGLER_SEND_METRICS: 'false', CI: 'true' },
    stdio: ['ignore', 'pipe', 'pipe'],
    windowsHide: true,
  });
  children.add(child);
  let output = '';
  for (const stream of [child.stdout, child.stderr]) {
    stream.on('data', (chunk) => { output = (output + chunk).slice(-12000); });
  }
  const completed = new Promise((resolve, reject) => {
    child.on('error', reject);
    child.on('exit', (code) => {
      children.delete(child);
      code === 0 ? resolve() : reject(new Error(`Wrangler exited ${code}: ${output}`));
    });
  });
  // A long-running dev process is terminated during teardown.
  completed.catch(() => {});
  return { child, completed, output: () => output };
}

async function unusedPort() {
  const server = net.createServer();
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const port = server.address().port;
  await new Promise((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
  return port;
}

before(async () => {
  state = await mkdtemp(path.join(os.tmpdir(), 'null-worker-test-'));
  await start(['d1', 'migrations', 'apply', 'NULL_DB', '--local', '--persist-to', state]).completed;
  const port = await unusedPort();
  base = `http://127.0.0.1:${port}`;
  const dev = start(['dev', '--local', '--ip', '127.0.0.1', '--port', String(port), '--persist-to', state]);
  for (let attempt = 0; attempt < 120; attempt++) {
    if (dev.child.exitCode !== null) throw new Error(dev.output());
    try {
      await fetch(`${base}/health`, { signal: AbortSignal.timeout(1000) });
      return;
    } catch {
      await delay(500);
    }
  }
  throw new Error(`Local Worker did not start: ${dev.output()}`);
}, { timeout: 120000 });

after(async () => {
  for (const child of children) {
    // Wrangler owns a workerd subprocess; kill its process tree on Windows.
    if (process.platform === 'win32') {
      await new Promise((resolve) => {
        const killer = spawn('taskkill', ['/pid', String(child.pid), '/t', '/f'], { windowsHide: true });
        killer.on('close', resolve);
        killer.on('error', resolve);
      });
    } else {
      child.kill('SIGTERM');
      await new Promise((resolve) => child.once('exit', resolve));
    }
  }
  if (state) {
    assert.equal(path.dirname(path.resolve(state)), path.resolve(os.tmpdir()));
    assert.match(path.basename(state), /^null-worker-test-/);
    await rm(state, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
  }
});

test('health confirms a migrated D1 database and disables caching', async () => {
  const response = await fetch(`${base}/health`);
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('cache-control'), 'no-store');
  assert.deepEqual(await response.json(), { status: 'ok', database: 'ready' });
});

test('no registration or vault API exists in the foundation', async () => {
  const response = await fetch(`${base}/v1/register`, { method: 'POST' });
  assert.equal(response.status, 404);
});

test('health rejects mutations', async () => {
  const response = await fetch(`${base}/health`, { method: 'POST' });
  assert.equal(response.status, 405);
  assert.equal(response.headers.get('allow'), 'GET');
});

test('unmigrated storage fails closed without leaking database errors', async () => {
  const empty = await mkdtemp(path.join(state, 'unmigrated-'));
  const port = await unusedPort();
  const dev = start(['dev', '--local', '--ip', '127.0.0.1', '--port', String(port), '--persist-to', empty]);
  let response;
  for (let attempt = 0; attempt < 120; attempt++) {
    if (dev.child.exitCode !== null) throw new Error(dev.output());
    try {
      response = await fetch(`http://127.0.0.1:${port}/health`, { signal: AbortSignal.timeout(1000) });
      break;
    } catch { await delay(500); }
  }
  assert.ok(response, 'unmigrated worker must start');
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { status: 'unavailable' });
}, { timeout: 90000 });
