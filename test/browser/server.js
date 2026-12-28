// Starts a dedicated Goodward server on a temporary database for the
// Playwright webServer. It shuts the server down and removes its data file
// when Playwright stops the test run.
const { spawn, execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const root = path.resolve(__dirname, '../..');
const port = process.env.BROWSER_PORT || '8092';
const data = path.join(os.tmpdir(), `goodward-browser-${process.pid}.duckdb`);

function binary() {
  if (process.env.GOODWARD_BIN) return process.env.GOODWARD_BIN;
  try {
    return execFileSync('cabal', ['list-bin', 'exe:goodward'], { cwd: root, encoding: 'utf8' }).trim();
  } catch (err) {
    console.error('Could not find the goodward binary. Run `cabal build all` or set GOODWARD_BIN.');
    process.exit(1);
  }
}

function cleanup() {
  for (const file of [data, data + '.wal', data + '.tmp']) {
    try { fs.rmSync(file, { force: true }); } catch (err) { /* best effort */ }
  }
}

const bin = binary();
if (!fs.existsSync(bin)) {
  console.error(`Goodward binary not found at ${bin}. Run \`cabal build all\` or set GOODWARD_BIN.`);
  process.exit(1);
}

const child = spawn(bin, ['serve'], {
  cwd: root,
  env: { ...process.env, GOODWARD_DATA: data, PORT: port, HOST: '127.0.0.1' },
  stdio: ['ignore', 'inherit', 'inherit'],
});

let stopping = false;
function stop(signal) {
  if (stopping) return;
  stopping = true;
  try { child.kill(signal || 'SIGTERM'); } catch (err) { /* already gone */ }
  cleanup();
  setTimeout(() => process.exit(0), 200).unref();
}

process.on('SIGTERM', () => stop('SIGTERM'));
process.on('SIGINT', () => stop('SIGINT'));
child.on('error', (err) => {
  console.error('Could not start goodward:', err.message);
  cleanup();
  process.exit(1);
});
child.on('exit', (code) => {
  cleanup();
  if (!stopping) process.exit(code === null ? 1 : code);
});
