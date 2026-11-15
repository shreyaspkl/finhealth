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
  const page = await context.newPage();
  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await page.mouse.click(327, 548);
  await page.waitForTimeout(1000);

  for (let i = 1; i <= 8; i++) {
    await page.keyboard.press('Tab');
    await page.waitForTimeout(150);
    const active = await page.evaluate(() => {
      const el = document.activeElement;
      return {
        tag: el?.tagName,
        role: el?.getAttribute('role'),
        aria: el?.getAttribute('aria-label'),
        text: (el?.textContent || '').slice(0, 40),
      };
    });
    console.log(i, active);
  }
  await page.keyboard.type('Web Savings');
  await page.waitForTimeout(500);
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'tab-name-probe.png'),
  });
  await browser.close();
})();
