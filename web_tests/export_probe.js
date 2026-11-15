const { webkit, devices } = require('@playwright/test');
const path = require('path');
const fs = require('fs');

async function enableSemantics(page) {
  const p = page.locator('flt-semantics-placeholder');
  if (await p.count()) {
    await p.evaluate((el) => el.click());
    await page.waitForTimeout(400);
  }
}

(async () => {
  const browser = await webkit.launch();
  const context = await browser.newContext({
    ...devices['iPhone 14'],
    locale: 'en-IN',
    acceptDownloads: true,
  });
  const page = await context.newPage();
  const errors = [];
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('download', (d) => console.log('download event', d.suggestedFilename()));

  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);

  const downloadPromise = page
    .waitForEvent('download', { timeout: 12000 })
    .catch(() => null);
  await page.mouse.click(195, 275);
  const download = await downloadPromise;
  await page.waitForTimeout(1000);
  if (download) {
    const out = path.resolve('..', 'screenshots', 'web', 'phase1-backup.json');
    await download.saveAs(out);
    const data = JSON.parse(fs.readFileSync(out, 'utf8'));
    console.log('saved', out, data.app, data.schemaVersion, data.entries.length);
  }
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'phase1-export-click.png'),
  });
  console.log('body', (await page.locator('body').innerText()).slice(0, 800));
  console.log('errors', errors);
  await browser.close();
})();

