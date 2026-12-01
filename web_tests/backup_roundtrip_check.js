// End-to-end backup check: export a v4 file that includes holdings, owed and
// budget rows, then import that exact file and confirm everything restores.
const { webkit, devices } = require('@playwright/test');
const path = require('path');
const fs = require('fs');

const BASE = process.env.FH_BASE_URL || 'http://127.0.0.1:8081/finhealth/';
const OUT = path.resolve('..', 'screenshots', 'web');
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

async function waitForBodyText(page, text, timeout = 20000) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    const body = await page.locator('body').innerText();
    if (body.includes(text)) return true;
    await page.waitForTimeout(300);
  }
  return false;
}

async function waitForLabel(page, text, timeout = 15000) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    if ((await page.locator(`[aria-label*="${text}"]`).count()) > 0) return true;
    await page.waitForTimeout(300);
  }
  return false;
}

async function clickText(page, text, index = 0) {
  const all = page.getByText(text, { exact: true });
  const locator = index < 0 ? all.last() : all.nth(index);
  const box = await locator.boundingBox({ timeout: 8000 });
  if (!box) throw new Error(`no box for ${text}`);
  await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
}

async function fillField(page, labelPart, value) {
  const locator = page
    .locator(
      `input[aria-label*="${labelPart}"], textarea[aria-label*="${labelPart}"]`,
    )
    .first();
  await locator.click({ timeout: 8000 });
  await page.waitForTimeout(450);
  await page.keyboard.type(value, { delay: 80 });
  await page.waitForTimeout(300);
}

async function importFile(page, file) {
  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 327);
  const chooser = await chooserPromise;
  await chooser.setFiles(file);
  await page.waitForTimeout(1800);
  return (await page.getByText('Restore this backup?').count()) > 0;
}

(async () => {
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

  // Seed real holdings from the Android export.
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  check('seed import opens the dialog', await importFile(page, path.resolve('android-backup.json')));
  await page.getByText('Restore', { exact: true }).click();
  await page.waitForTimeout(3500);
  check('seed import restores holdings', await waitForBodyText(page, 'Restored 10 holdings'));

  // Add one budget row.
  await page.locator('[aria-label="Budget"]').click();
  await page.waitForTimeout(800);
  await clickText(page, 'Add', 0);
  await page.waitForTimeout(900);
  await fillField(page, 'What was it for', 'Roundtrip rent');
  await fillField(page, 'Amount', '1234');
  await clickText(page, 'Save row');
  await page.waitForTimeout(1800);
  check('budget row added', await waitForLabel(page, 'Roundtrip rent'));

  // Add one owed record.
  await page.locator('[aria-label="Owed"]').click();
  await page.waitForTimeout(800);
  await clickText(page, 'Add');
  await page.waitForTimeout(900);
  await fillField(page, 'Who ', 'Roundtrip friend');
  await fillField(page, 'Amount', '555');
  await clickText(page, 'Save record');
  await page.waitForTimeout(1800);
  check('owed record added', await waitForLabel(page, 'Roundtrip friend'));

  // Export.
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  const downloadPromise = page.waitForEvent('download', { timeout: 20000 });
  await page.mouse.click(195, 275);
  const download = await downloadPromise;
  const file = path.join(OUT, 'roundtrip-export.json');
  await download.saveAs(file);
  const exported = JSON.parse(fs.readFileSync(file, 'utf8'));
  check('export has schemaVersion 4', exported.schemaVersion === 4, String(exported.schemaVersion));
  check('export contains holdings', exported.entries.length === 10, String(exported.entries.length));
  check('export contains the owed row', exported.owed.length === 1, String(exported.owed?.length));
  check('export contains the budget row', exported.budgetItems.length === 1, String(exported.budgetItems?.length));

  // Import the same file.
  check('re-import opens the dialog', await importFile(page, file));
  await page.getByText('Restore', { exact: true }).click();
  await page.waitForTimeout(4000);
  const afterImport = await page.locator('body').innerText();
  console.log('after re-import tail:', afterImport.slice(-300));
  await page.screenshot({ path: path.join(OUT, 'backup-reimport.png') });
  check('re-import reports success', await waitForBodyText(page, 'Restored 10 holdings'));

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(1200);
  check('net worth intact', await waitForBodyText(page, '27,20,000'));

  await page.locator('[aria-label="Budget"]').click();
  await page.waitForTimeout(1000);
  check('budget row restored', await waitForLabel(page, 'Roundtrip rent'));

  await page.locator('[aria-label="Owed"]').click();
  await page.waitForTimeout(1000);
  check('owed record restored', await waitForLabel(page, 'Roundtrip friend'));

  check('no console or page errors', errors.length === 0, errors.slice(0, 3).join(' | '));
  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  process.exit(failures.length === 0 ? 0 : 1);
})().catch((error) => {
  console.error('check aborted:', error.message);
  console.log(JSON.stringify(report, null, 2));
  process.exit(1);
});
