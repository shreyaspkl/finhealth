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

async function addEntry(page, name, amount) {
  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(500);
  await page.mouse.click(327, 548);
  await page.waitForTimeout(900);
  for (let i = 0; i < 5; i++) await page.keyboard.press('Tab');
  await page.waitForTimeout(500);
  await page.keyboard.type(name, { delay: 80 });
  await page.waitForTimeout(400);
  await page.keyboard.press('Tab');
  await page.waitForTimeout(600);
  await page.keyboard.type(amount, { delay: 80 });
  await page.waitForTimeout(400);
  for (let i = 0; i < 4; i++) await page.keyboard.press('Tab');
  await page.keyboard.press('Enter');
  await page.waitForTimeout(1200);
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

  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);

  await addEntry(page, 'Primary Savings', '240000');
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(600);
  const downloadPromise = page.waitForEvent('download');
  await page.mouse.click(195, 275);
  const download = await downloadPromise;
  const backupPath = path.resolve('..', 'screenshots', 'web', 'roundtrip-backup.json');
  await download.saveAs(backupPath);
  const backup = JSON.parse(fs.readFileSync(backupPath, 'utf8'));

  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 345);
  const chooser = await chooserPromise;
  await chooser.setFiles(backupPath);
  await page.waitForTimeout(1200);
  await page.mouse.click(277, 533);
  await page.waitForTimeout(1500);
  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(600);
  const body = await page.locator('body').innerText();
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'backup-roundtrip.png'),
  });
  console.log(
    JSON.stringify(
      {
        exportedEntries: backup.entries.length,
        exportedSnapshots: backup.snapshots.length,
        restoredPrimary: body.includes('2,40,000'),
        restoredPrimaryAfterImport: body.includes('2,40,000'),
        body: body.slice(0, 500),
        errors,
      },
      null,
      2,
    ),
  );
  await browser.close();
})();
