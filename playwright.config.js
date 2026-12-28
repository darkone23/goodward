const { defineConfig } = require('@playwright/test');
const path = require('node:path');

const port = process.env.BROWSER_PORT || '8092';
const externalBase = process.env.BASE_URL;
const baseURL = externalBase || `http://127.0.0.1:${port}`;
const chromiumPath = process.env.CHROMIUM_PATH || undefined;
const browserUse = chromiumPath
  ? { browserName: 'chromium', executablePath: chromiumPath }
  : { browserName: 'chromium', channel: 'chromium' };

module.exports = defineConfig({
  testDir: path.join(__dirname, 'test/browser'),
  timeout: 30000,
  expect: { timeout: 10000 },
  fullyParallel: false,
  workers: 1,
  reporter: [['list']],
  use: {
    baseURL,
    headless: true,
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
    launchOptions: {
      executablePath: chromiumPath,
      args: ['--no-sandbox'],
    },
  },
  projects: [{ name: 'chromium', use: browserUse }],
  webServer: externalBase
    ? undefined
    : {
        command: `node "${path.join(__dirname, 'test/browser/server.js')}"`,
        url: `${baseURL}/console`,
        reuseExistingServer: false,
        timeout: 120000,
        env: { ...process.env, BROWSER_PORT: port },
      },
});
