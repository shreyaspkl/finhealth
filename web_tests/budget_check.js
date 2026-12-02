// Budget tab: income editing, seeded month with spent/planned rows, month
// switching, reload persistence and dark mode. The row editor itself is
// covered by Flutter widget tests; this checks the redesigned screen.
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

async function enableSemantics(page) {
  const p = page.locator('flt-semantics-placeholder');
  if (await p.count()) {
    await p.evaluate((el) => el.click());
    await page.waitForTimeout(400);
  }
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

async function waitForBodyText(page, text, timeout = 15000) {
  const start = Date.now();
  while (Date.now() - start < timeout) {
    if ((await page.locator('body').innerText()).includes(text)) return true;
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

async function clickLabelTop(page, text, offset = 24) {
  const locator = page.locator(`[aria-label*="${text}"]`).first();
  const box = await locator.boundingBox({ timeout: 8000 });
  if (!box) throw new Error(`no box for ${text}`);
  await page.mouse.click(box.x + Math.min(80, box.width / 2), box.y + offset);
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

function writeSeed() {
  const now = new Date();
  const month = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
  const stamp = Date.now();
  const seed = {
    app: 'finhealth',
    schemaVersion: 4,
    appVersion: '1.6.0 (9)',
    exportedAt: new Date().toISOString(),
    entries: [],
    snapshots: [],
    rates: [],
    owed: [],
    budgetMonths: [
      { month, salary: 85000, created_at: stamp, updated_at: stamp },
    ],
    budgetItems: [
      {
        id: 'seed-spent-1',
        month,
        kind: 'spent',
        label: 'Groceries',
        amount: 6200,
        created_at: stamp,
        sort_order: 0,
      },
      {
        id: 'seed-spent-2',
        month,
        kind: 'spent',
        label: 'Petrol',
        amount: 1800,
        created_at: stamp,
        sort_order: 1,
      },
      {
        id: 'seed-plan-1',
        month,
        kind: 'planned',
        label: 'House rent',
        amount: 18000,
        created_at: stamp,
        sort_order: 2,
      },
    ],
    settings: {},
  };
  const file = path.join(require('os').tmpdir(), 'finhealth-budget-seed.json');
  fs.writeFileSync(file, JSON.stringify(seed), 'utf8');
  return file;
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
  check('budget screen renders', await waitForLabel(page, 'Monthly income'));

  // Edit income through the row.
  await clickLabelTop(page, 'Monthly income');
  await page.waitForTimeout(700);
  await fillField(page, 'Amount', '85000');
  await clickText(page, 'Save');
  await page.waitForTimeout(1400);
  check('income saved', await waitForLabel(page, '85,000'));

  // Seed spent/planned rows through a real backup import.
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 327);
  const chooser = await chooserPromise;
  await chooser.setFiles(writeSeed());
  await page.waitForTimeout(1500);
  await page.getByText('Restore', { exact: true }).click();
  await page.waitForTimeout(3500);

  await page.locator('[aria-label="Budget"]').click();
  await page.waitForTimeout(1200);
  await page.mouse.move(8, 300);
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(OUT, 'budget-data.png') });
  check('left amount shown', await waitForLabel(page, '₹59,000'));
  check('spent list shows rows', await waitForLabel(page, 'Groceries'));

  // Planned switch.
  await page.mouse.click(285, 333);
  await page.waitForTimeout(700);
  await page.screenshot({ path: path.join(OUT, 'budget-planned.png') });
  check('planned list shows rows', await waitForLabel(page, 'House rent'));
  await page.mouse.click(105, 333);
  await page.waitForTimeout(500);

  // Month arrows.
  await page.mouse.click(350, 72);
  await page.waitForTimeout(900);
  const next = new Date();
  next.setMonth(next.getMonth() + 1);
  const monthName = next.toLocaleString('en-IN', { month: 'short' });
  check('month arrows move forward', await waitForLabel(page, monthName));
  check('next month starts empty', await waitForBodyText(page, 'No spends yet'));
  await page.mouse.click(40, 72);
  await page.waitForTimeout(900);

  // Reload persistence.
  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await page.locator('[aria-label="Budget"]').click();
  await page.waitForTimeout(1000);
  check(
    'budget survives reload',
    (await waitForLabel(page, 'Groceries')) &&
      (await waitForLabel(page, '₹59,000')),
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
