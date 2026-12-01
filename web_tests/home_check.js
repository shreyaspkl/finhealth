// First-run tour, new Home overview, and the Holdings dashboard drill-down.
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

async function enableSemantics(page) {
  const p = page.locator('flt-semantics-placeholder');
  if (await p.count()) {
    await p.evaluate((el) => el.click());
    await page.waitForTimeout(400);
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

async function clickLabel(page, text) {
  await page.locator(`[aria-label*="${text}"]`).first().click({ timeout: 8000 });
}

async function clickText(page, text, index = 0) {
  const all = page.getByText(text, { exact: true });
  const locator = index < 0 ? all.last() : all.nth(index);
  const box = await locator.boundingBox({ timeout: 8000 });
  if (!box) throw new Error(`no box for ${text}`);
  await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
}

async function importSeed(page) {
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 327);
  const chooser = await chooserPromise;
  await chooser.setFiles(path.resolve('android-backup.json'));
  await page.waitForTimeout(1600);
  await page.getByText('Restore', { exact: true }).click();
  await page.waitForTimeout(4000);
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

  // First launch shows the tour.
  const tourVisible = await waitForBodyText(page, 'Welcome to FinHealth');
  check('tour shows on first launch', tourVisible);
  await page.screenshot({ path: path.join(OUT, 'tour-welcome.png') });
  await clickText(page, 'Next');
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(OUT, 'tour-home.png') });
  check('tour explains Home', await waitForBodyText(page, 'Home is your overview'));

  for (let i = 0; i < 3; i++) {
    await clickText(page, 'Next');
    await page.waitForTimeout(450);
  }
  await clickText(page, 'Start using FinHealth');
  await page.waitForTimeout(1500);

  check('tour finishes into Home', await waitForBodyText(page, 'Overview'));

  // Seed data so the tiles show real numbers.
  await importSeed(page);
  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(1500);
  await page.screenshot({ path: path.join(OUT, 'home-overview.png') });
  check('net worth tile', await waitForBodyText(page, 'Net worth'));
  check('net worth value', await waitForBodyText(page, '27,20,000'));
  check('budget tile', await waitForBodyText(page, 'This month'));
  check(
    'owed tile',
    (await waitForBodyText(page, 'Nothing owed')) ||
      (await waitForBodyText(page, 'in your favour')),
  );
  check('quick add', await waitForBodyText(page, 'Quick add'));

  // Budget tile navigates.
  await page.mouse.click(278, 287);
  await page.waitForTimeout(1200);
  check('budget tile opens Budget', await waitForLabel(page, 'Monthly income'));

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(900);

  // Holdings dashboard and drill-down.
  await page.mouse.click(195, 180);
  await page.waitForTimeout(1500);
  await page.screenshot({ path: path.join(OUT, 'holdings-overview.png') });
  check('holdings dashboard', await waitForBodyText(page, 'Net worth trend'));
  check('allocation on holdings', await waitForBodyText(page, 'Allocation'));

  await clickText(page, 'Browse all holdings');
  await page.waitForTimeout(1500);
  await page.screenshot({ path: path.join(OUT, 'holdings-assets.png') });
  const listBody = await page.locator('body').innerText();
  check('assets list opened', !listBody.includes('Net worth trend'));

  await page.mouse.click(28, 28);
  await page.waitForTimeout(1000);

  // Reload: the tour must not show again.
  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  check('tour does not return', await waitForBodyText(page, 'Overview'));
  check('tour flag survived reload', (await page.getByText('Welcome to FinHealth').count()) === 0);

  // Dark mode capture.
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  await clickText(page, 'Dark');
  await page.waitForTimeout(600);
  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(900);
  await page.screenshot({ path: path.join(OUT, 'home-dark.png') });

  check('no console or page errors', errors.length === 0, errors.slice(0, 3).join(' | '));
  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  process.exit(failures.length === 0 ? 0 : 1);
})().catch((error) => {
  console.error('check aborted:', error.message);
  console.log(JSON.stringify(report, null, 2));
  process.exit(1);
});
