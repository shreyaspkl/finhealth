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
  const context = await browser.newContext({
    ...devices['iPhone 14'],
    locale: 'en-IN',
  });
  const page = await context.newPage();
  const errors = [];
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  console.log(
    'labels-home',
    await page.locator('[aria-label]').evaluateAll((els) =>
      els.map((e) => e.getAttribute('aria-label')).filter(Boolean),
    ),
  );
  await page.mouse.click(330, 660);
  await page.waitForTimeout(1200);
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'add-form-probe.png'),
  });
  console.log(
    'labels-form',
    await page.locator('[aria-label]').evaluateAll((els) =>
      els.map((e) => e.getAttribute('aria-label')).filter(Boolean),
    ),
  );
  console.log('inputs', await page.locator('input').count());
  console.log('body', (await page.locator('body').innerText()).slice(0, 1000));
  console.log('errors', errors);
  await browser.close();
})();
