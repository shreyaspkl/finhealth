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
  const errors = [];
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await page.mouse.click(327, 548);
  await page.waitForTimeout(1000);

  for (let i = 0; i < 5; i++) await page.keyboard.press('Tab');
  await page.waitForTimeout(600);
  await page.keyboard.type('Web Savings', { delay: 120 });
  await page.waitForTimeout(600);
  await page.keyboard.press('Tab');
  await page.waitForTimeout(700);
  await page.keyboard.type('240000', { delay: 120 });
  await page.waitForTimeout(500);
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'add-form-filled-2.png'),
  });

  for (let i = 0; i < 4; i++) await page.keyboard.press('Tab');
  await page.keyboard.press('Enter');
  await page.waitForTimeout(1500);
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'home-after-add-2.png'),
  });
  const homeText = await page.locator('body').innerText();

  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'home-after-reload-2.png'),
  });
  const reloadText = await page.locator('body').innerText();
  console.log(
    JSON.stringify(
      {
        added: homeText.includes('2,40,000'),
        persisted: reloadText.includes('2,40,000'),
        homeText: homeText.slice(0, 500),
        errors,
      },
      null,
      2,
    ),
  );
  await browser.close();
})();

