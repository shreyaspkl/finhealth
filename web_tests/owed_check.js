// Feature check: Owed tab — empty state, add records, totals, dark mode,
// reload persistence. Captures screenshots for the review.
const { webkit, devices } = require('@playwright/test');
const path = require('path');

const BASE = process.env.FH_BASE_URL || 'http://127.0.0.1:8081/finhealth/';
const OUT = path.resolve('..', 'screenshots', 'web');
const failures = [];
const report = {};
const check = (name, ok, detail) => {
  report[name] = { ok: Boolean(ok), detail: detail ?? null };
  if (!ok) failures.push(name);
};

async function waitForLabel(page, text, timeout = 15000) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    if ((await page.locator(`[aria-label*="${text}"]`).count()) > 0) return true;
    await page.waitForTimeout(300);
  }
  return false;
}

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

async function clickText(page, text) {
  const locator = page.getByText(text, { exact: true }).first();
  const box = await locator.boundingBox({ timeout: 8000 });
  if (!box) throw new Error(`no box for ${text}`);
  await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
}

async function fillField(page, labelPart, value) {
  const locator = page
    .locator(`input[aria-label*="${labelPart}"], textarea[aria-label*="${labelPart}"]`)
    .first();
  await locator.click({ timeout: 8000 });
  await page.waitForTimeout(500);
  await page.keyboard.type(value, { delay: 90 });
  await page.waitForTimeout(400);
}

async function addRecord(page, { direction, party, amount, paid, note }) {
  if (direction === 'payable') {
    await clickText(page, 'I need to pay');
    await page.waitForTimeout(500);
  }
  await clickText(page, 'Add');
  await page.waitForTimeout(900);
  await fillField(page, 'Who ', party);
  await fillField(page, 'Amount', amount);
  if (paid) await fillField(page, 'Already paid', paid);
  await fillField(page, 'Description', note);
  await page.screenshot({ path: path.join(OUT, `owed-form-${direction}.png`) });
  await clickText(page, 'Save record');
  await page.waitForTimeout(1500);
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

  await page.locator('[aria-label="Owed"]').click();
  await page.waitForTimeout(900);
  await page.screenshot({ path: path.join(OUT, 'owed-empty.png') });
  await page.mouse.move(8, 300);
  const emptyText = await page.locator('body').innerText();
  check('empty state shown', emptyText.includes('Nothing to get yet'));

  await addRecord(page, {
    direction: 'receivable',
    party: 'Ravi Kumar',
    amount: '45000',
    paid: '5000',
    note: 'Goa trip, hotel share',
  });
  await addRecord(page, {
    direction: 'payable',
    party: 'Anil (carpenter)',
    amount: '12000',
    note: 'Sofa repair',
  });

  // Back to the receivable view for the light screenshot.
  await clickText(page, 'I will get');
  await page.waitForTimeout(800);
  await page.mouse.move(8, 300);
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(OUT, 'owed-list.png') });
  const savedParty = await waitForLabel(page, 'Ravi Kumar');
  const savedBalance = await waitForLabel(page, '40,000');
  check('receivable record saved', savedParty && savedBalance);
  check('no console or page errors', errors.length === 0, errors.slice(0, 3).join(' | '));

  // Reload and confirm persistence.
  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await skipTour(page);
  await page.locator('[aria-label="Owed"]').click();
  await page.waitForTimeout(1000);
  check(
    'record survives reload',
    (await waitForLabel(page, 'Ravi Kumar')) &&
      (await waitForLabel(page, 'Goa trip')),
  );

  // Dark mode capture.
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  await clickText(page, 'Dark');
  await page.waitForTimeout(600);
  await page.locator('[aria-label="Owed"]').click();
  await page.waitForTimeout(900);
  await page.mouse.move(8, 300);
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(OUT, 'owed-dark.png') });

  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  process.exit(failures.length === 0 ? 0 : 1);
})().catch((error) => {
  console.error('check aborted:', error.message);
  console.log(JSON.stringify(report, null, 2));
  process.exit(1);
});

