// Backup compatibility: import an Android v2 export on web, then export a v3
// file and confirm the owed list is present.
const { webkit, devices } = require('@playwright/test');
const path = require('path');
const fs = require('fs');

const BASE = process.env.FH_BASE_URL || 'http://127.0.0.1:8081/finhealth/';
const failures = [];
const report = {};
const check = (name, ok, detail) => {
  report[name] = { ok: Boolean(ok), detail: detail ?? null };
  if (!ok) failures.push(name);
};

async function skipTour(page) {
  const skip = page.getByText('Skip', { exact: true });
  if ((await skip.count()) > 0) {
    const box = await skip.first().boundingBox();
    if (box) {
      await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
      await page.waitForTimeout(900);
    }
  }
}

async function enableSemantics(page) {
  const p = page.locator('flt-semantics-placeholder');
  if (await p.count()) {
    await p.evaluate((el) => el.click());
    await page.waitForTimeout(400);
  }
}

async function waitForText(page, text, timeout = 20000) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    const body = await page.locator('body').innerText();
    if (body.includes(text)) return true;
    await page.waitForTimeout(250);
  }
  return false;
}

async function openSettings(page) {
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
}

(async () => {
  const out = path.resolve('..', 'screenshots', 'web');
  const browser = await webkit.launch();
  const context = await browser.newContext({
    ...devices['iPhone 14'],
    locale: 'en-IN',
    acceptDownloads: true,
  });
  await context.addInitScript(() =>
    window.sessionStorage.setItem('finhealth_install_dismissed', '1'),
  );
  const page = await context.newPage();
  const errors = [];
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));

  await page.goto(BASE, { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await skipTour(page);
  await openSettings(page);

  // Import the backup exported by the Android release build (schema v2).
  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 327);
  const chooser = await chooserPromise;
  await chooser.setFiles(path.resolve('android-backup.json'));
  await page.waitForTimeout(1500);
  const restoreBox = await page.getByText('Restore', { exact: true }).boundingBox();
  await page.mouse.click(
    restoreBox.x + restoreBox.width / 2,
    restoreBox.y + restoreBox.height / 2,
  );
  const restored = await waitForText(page, 'Restored 10 holdings');
  check('Android v2 backup imports', restored);

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(1200);
  check('imported net worth intact', await waitForText(page, '27,20,000'));

  await page.locator('[aria-label="Owed"]').click();
  await page.waitForTimeout(900);
  check('owed starts empty after v2 import', await waitForText(page, 'Nobody owes you yet'));

  // Let the restore snackbar clear so it cannot sit over the FAB.
  await page.waitForTimeout(4000);

  // Add one record so the export contains the new table.
  const addBox = await page.getByText('Add', { exact: true }).boundingBox();
  await page.mouse.click(addBox.x + addBox.width / 2, addBox.y + addBox.height / 2);
  await page.waitForTimeout(900);
  const fill = async (label, value) => {
    const locator = page
      .locator(`input[aria-label*="${label}"], textarea[aria-label*="${label}"]`)
      .first();
    await locator.click();
    await page.waitForTimeout(400);
    await page.keyboard.type(value, { delay: 80 });
    await page.waitForTimeout(300);
  };
  await fill('Who ', 'Backup check');
  await fill('Amount', '2500');
  await page.getByText('Save record', { exact: true }).click();
  await page.waitForTimeout(1500);

  await openSettings(page);
  const downloadPromise = page.waitForEvent('download', { timeout: 20000 });
  await page.mouse.click(195, 275);
  const download = await downloadPromise;
  const file = path.join(out, 'owed-backup.json');
  await download.saveAs(file);
  const data = JSON.parse(fs.readFileSync(file, 'utf8'));
  check('export uses schemaVersion 3', data.schemaVersion === 3, String(data.schemaVersion));
  check('export keeps the 10 holdings', data.entries.length === 10, String(data.entries.length));
  check('export includes the owed record', data.owed.length === 1, String(data.owed?.length));
  check(
    'owed record round-trips its fields',
    data.owed[0].party === 'Backup check' &&
      data.owed[0].direction === 'receivable' &&
      data.owed[0].status === 'open',
  );
  check('no console or page errors', errors.length === 0, errors.slice(0, 3).join(' | '));

  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  process.exit(failures.length === 0 ? 0 : 1);
})().catch((error) => {
  console.error('check aborted:', error.message);
  console.log(JSON.stringify(report, null, 2));
  process.exit(1);
});

