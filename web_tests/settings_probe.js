const { webkit, devices } = require('@playwright/test');
const path = require('path');

async function enableSemantics(page) {
  const placeholder = page.locator('flt-semantics-placeholder');
  if (await placeholder.count()) {
    await placeholder.evaluate((el) => el.click());
    await page.waitForTimeout(500);
  }
}

(async () => {
  const browser = await webkit.launch();
  const context = await browser.newContext({
    ...devices['iPhone 14'],
    locale: 'en-IN',
    acceptDownloads: true,
  });
  const page = await context.newPage();
  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(10000);
  await enableSemantics(page);
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(1500);
  await page.screenshot({ path: path.resolve('..', 'screenshots', 'web', 'settings-light.png') });
  const labels = await page.locator('[aria-label]').evaluateAll((els) =>
    els.map((e) => e.getAttribute('aria-label')).filter(Boolean),
  );
  console.log('labels', labels);
  console.log('text', (await page.locator('body').innerText()).slice(0, 1200));
  await browser.close();
})();
