const { webkit, devices } = require('@playwright/test');
const path = require('path');
const fs = require('fs');

async function enableSemantics(page) {
  const placeholder = page.locator('flt-semantics-placeholder');
  if (await placeholder.count()) {
    await placeholder.evaluate((el) => el.click());
    await page.waitForTimeout(400);
  }
}

(async () => {
  const out = path.resolve('..', 'screenshots', 'web');
  fs.mkdirSync(out, { recursive: true });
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

  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(800);

  await page.getByText('Light', { exact: true }).click();
  await page.waitForTimeout(600);
  await page.screenshot({ path: path.join(out, 'phase1-settings-light.png') });
  await page.getByText('Dark', { exact: true }).click();
  await page.waitForTimeout(800);
  await page.screenshot({ path: path.join(out, 'phase1-settings-dark.png') });

  // Reload and verify the web theme came from the settings table.
  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(7000);
  await enableSemantics(page);
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(600);
  await page.screenshot({ path: path.join(out, 'phase1-theme-persisted.png') });

  // Export a backup.
  const downloadPromise = page.waitForEvent('download', { timeout: 15000 });
  await page.getByText('Export backup', { exact: true }).click();
  const download = await downloadPromise;
  const backupPath = path.join(out, 'phase1-backup.json');
  await download.saveAs(backupPath);
  const backup = JSON.parse(fs.readFileSync(backupPath, 'utf8'));
  await page.waitForTimeout(800);
  await page.screenshot({ path: path.join(out, 'phase1-backup-exported.png') });

  console.log(
    JSON.stringify(
      {
        backupApp: backup.app,
        schema: backup.schemaVersion,
        entries: backup.entries.length,
        snapshots: backup.snapshots.length,
        themeScreenshot: true,
        errors,
      },
      null,
      2,
    ),
  );
  await browser.close();
})();
