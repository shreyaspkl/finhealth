const { webkit, devices } = require('@playwright/test');
const path = require('path');
const fs = require('fs');

(async () => {
  const outDir = path.resolve('..', 'screenshots', 'web');
  fs.mkdirSync(outDir, { recursive: true });
  const browser = await webkit.launch();
  const context = await browser.newContext({
    ...devices['iPhone 14'],
    locale: 'en-IN',
  });
  const page = await context.newPage();
  const errors = [];
  page.on('console', (msg) => {
    if (msg.type() === 'error') errors.push(`console: ${msg.text()}`);
  });
  page.on('pageerror', (err) => errors.push(`pageerror: ${err.message}`));

  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(12000);
  const dbs1 = await page.evaluate(async () => {
    if (!indexedDB.databases) return 'unsupported';
    return (await indexedDB.databases()).map((d) => d.name);
  });
  await page.screenshot({ path: path.join(outDir, 'spike-first-load.png') });

  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(10000);
  const dbs2 = await page.evaluate(async () => {
    if (!indexedDB.databases) return 'unsupported';
    return (await indexedDB.databases()).map((d) => d.name);
  });
  await page.screenshot({ path: path.join(outDir, 'spike-reload.png') });

  console.log(JSON.stringify({ dbs1, dbs2, errors }, null, 2));
  await browser.close();
})();
