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
  const browser = await webkit.launch();
  const context = await browser.newContext({ ...devices['iPhone 14'], locale: 'en-IN' });
  await context.addInitScript(() => window.sessionStorage.setItem('finhealth_install_dismissed', '1'));
  const page = await context.newPage();
  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(600);
  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 327);
  const chooser = await chooserPromise;
  await chooser.setFiles(path.resolve('android-backup.json'));
  await page.waitForTimeout(1400);
  const restoreText = page.getByText('Restore', { exact: true });
  console.log('restore box', await restoreText.boundingBox().catch(() => null));
  const rb = await restoreText.boundingBox().catch(() => null);
  if (rb) { await page.mouse.click(rb.x + rb.width / 2, rb.y + rb.height / 2); } else { await page.mouse.click(277, 533); }
  await page.waitForTimeout(2200);
  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(1200);
  await page.screenshot({ path: path.resolve('..', 'screenshots', 'web', 'seeded-home.png') });
  const body = await page.locator('body').innerText();
  console.log(body.slice(0, 900));
  await browser.close();
})();

