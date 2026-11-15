const { webkit, devices } = require('@playwright/test');
const path = require('path');

async function enableSemantics(page) {
  const p = page.locator('flt-semantics-placeholder');
  if (await p.count()) {
    await p.evaluate((el) => el.click());
    await page.waitForTimeout(400);
  }
}

(async () => {
  const out = path.resolve('..', 'screenshots', 'web');
  const browser = await webkit.launch();
  const context = await browser.newContext({ ...devices['iPhone 14'], locale: 'en-IN' });
  await context.addInitScript(() => window.sessionStorage.setItem('finhealth_install_dismissed', '1'));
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
  await page.waitForTimeout(600);

  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 327);
  const chooser = await chooserPromise;
  await chooser.setFiles(path.resolve('android-backup.json'));
  await page.waitForTimeout(1500);
  await page.screenshot({ path: path.join(out, 'import-dialog-probe.png') });
  await page.mouse.click(277, 533);
  await page.waitForTimeout(2500);
  await page.screenshot({ path: path.join(out, 'import-result-probe.png') });
  const body = await page.locator('body').innerText();
  console.log(JSON.stringify({ body: body.slice(0, 1200), errors }, null, 2));
  await browser.close();
})();
