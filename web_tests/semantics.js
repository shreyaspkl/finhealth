const { webkit, devices } = require('@playwright/test');

(async () => {
  const browser = await webkit.launch();
  const context = await browser.newContext({ ...devices['iPhone 14'], locale: 'en-IN' });
  const page = await context.newPage();
  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(10000);
  console.log('placeholder', await page.locator('flt-semantics-placeholder').count());
  const placeholder = page.locator('flt-semantics-placeholder');
  if (await placeholder.count()) {
    await placeholder.evaluate((el) => el.click());
    await page.waitForTimeout(2000);
  }
  console.log('semantics nodes', await page.locator('flt-semantics').count());
  console.log('settings text', await page.getByText('Settings', { exact: true }).count());
  const labels = await page.locator('[aria-label]').evaluateAll((els) => els.map((e) => e.getAttribute('aria-label')).filter(Boolean));
  console.log('labels', labels);
  console.log('body text snippet', (await page.locator('body').innerText()).slice(0, 500));
  await page.screenshot({ path: '../screenshots/web/semantics.png' });
  await browser.close();
})();


