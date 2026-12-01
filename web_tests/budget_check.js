// Feature check: Budget tab — salary, spent/planned rows, left amount,
// month switching, dark mode and reload persistence.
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
  await page.keyboard.type(value, { delay: 90 });
  await page.waitForTimeout(300);
}

async function addRow(page, { label, amount, planned }) {
  await clickText(page, 'Add', planned ? 1 : 0);
  await page.waitForTimeout(900);
  if (planned) {
    await clickText(page, 'Planned', -1);
    await page.waitForTimeout(300);
  }
  await fillField(page, 'What was it for', label);
  await fillField(page, 'Amount', amount);
  await page.getByText('Save row', { exact: true }).click();
  await page.waitForTimeout(1400);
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

  await page.locator('[aria-label="Budget"]').click();
  await page.waitForTimeout(900);
  await page.mouse.move(8, 300);
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(OUT, 'budget-empty.png') });
  check('empty month prompts for salary', await waitForLabel(page, 'Set your income'));

  // Salary (the pencil sits inside the summary card, which merges semantics).
  await page.mouse.click(339, 125);
  await page.waitForTimeout(700);
  await fillField(page, 'Amount', '85000');
  await clickText(page, 'Save');
  await page.waitForTimeout(1400);
  check('salary saved', await waitForLabel(page, '85,000'));

  await addRow(page, { label: 'Groceries', amount: '6200', planned: false });
  await addRow(page, { label: 'Petrol', amount: '1800', planned: false });
  await addRow(page, { label: 'House rent', amount: '18000', planned: true });

  await page.mouse.move(8, 300);
  await page.waitForTimeout(400);
  await page.screenshot({ path: path.join(OUT, 'budget-data.png') });
  check('spent row saved', await waitForLabel(page, 'Groceries'));
  check('planned row saved', await waitForLabel(page, 'House rent'));
  check('left amount shown', await waitForLabel(page, '₹59,000'));

  // Month switch keeps the header moving and the new month empty.
  await page.mouse.click(350, 79);
  await page.waitForTimeout(900);
  const nextLabel = new Date();
  nextLabel.setMonth(nextLabel.getMonth() + 1);
  const monthName = nextLabel.toLocaleString('en-IN', { month: 'short' });
  check('month arrows move to next month', await waitForLabel(page, monthName));
  check('next month starts empty', await waitForLabel(page, 'Set your income'));
  await page.mouse.click(40, 79);
  await page.waitForTimeout(900);

  // Reload persistence.
  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await skipTour(page);
  await page.locator('[aria-label="Budget"]').click();
  await page.waitForTimeout(1000);
  check(
    'budget survives reload',
    (await waitForLabel(page, 'Groceries')) && (await waitForLabel(page, '₹59,000')),
  );

  // Dark mode.
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  await clickText(page, 'Dark');
  await page.waitForTimeout(600);
  await page.locator('[aria-label="Budget"]').click();
  await page.waitForTimeout(900);
  await page.mouse.move(8, 300);
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(OUT, 'budget-dark.png') });

  check('no console or page errors', errors.length === 0, errors.slice(0, 3).join(' | '));
  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  process.exit(failures.length === 0 ? 0 : 1);
})().catch((error) => {
  console.error('check aborted:', error.message);
  console.log(JSON.stringify(report, null, 2));
  process.exit(1);
});
