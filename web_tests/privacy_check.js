// Privacy (eye) toggle: hides amounts on Home and Holdings, survives reload.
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

  // Seed data.
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 327);
  const chooser = await chooserPromise;
  await chooser.setFiles(path.resolve('android-backup.json'));
  await page.waitForTimeout(1500);
  await page.getByText('Restore', { exact: true }).click();
  await page.waitForTimeout(3500);
  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(1200);
  await page.screenshot({ path: path.join(OUT, 'privacy-visible.png') });
  check('amounts visible by default', await waitForBodyText(page, '27,20,000'));

  // Eye toggle in the Home app bar.
  await page.mouse.click(362, 28);
  await page.waitForTimeout(900);
  await page.screenshot({ path: path.join(OUT, 'privacy-hidden.png') });
  const hiddenBody = await page.locator('body').innerText();
  check('amounts hidden after toggle', hiddenBody.includes('₹••••'));
  check('net worth no longer shown', !hiddenBody.includes('27,20,000'));

  // Holdings dashboard is masked too.
  await page.locator('[aria-label="Holdings"]').click();
  await page.waitForTimeout(1200);
  await page.screenshot({ path: path.join(OUT, 'holdings-hidden.png') });
  const holdingsBody = await page.locator('body').innerText();
  check('holdings amounts hidden', !holdingsBody.includes('27,20,000'));

  // Reload: preference persists.
  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  const reloadBody = await page.locator('body').innerText();
  check('hidden state survives reload', reloadBody.includes('₹••••'));
  check('still no net worth after reload', !reloadBody.includes('27,20,000'));

  // Toggle back on.
  await page.mouse.click(362, 28);
  await page.waitForTimeout(900);
  check('amounts visible again', await waitForBodyText(page, '27,20,000'));

  check('no console or page errors', errors.length === 0, errors.slice(0, 3).join(' | '));
  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  process.exit(failures.length === 0 ? 0 : 1);
})().catch((error) => {
  console.error('check aborted:', error.message);
  console.log(JSON.stringify(report, null, 2));
  process.exit(1);
});
