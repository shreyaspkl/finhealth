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
  await page.mouse.click(327, 548);
  await page.waitForTimeout(1000);
  await page.mouse.click(195, 290);
  await page.keyboard.type('Web Savings');
  await page.mouse.click(195, 367);
  await page.keyboard.type('240000');
  await page.waitForTimeout(500);
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'add-form-filled.png'),
  });
  await page.mouse.click(195, 722);
  await page.waitForTimeout(1500);
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'home-after-add.png'),
  });
  const homeText = await page.locator('body').innerText();

  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'home-after-reload.png'),
  });
  const reloadText = await page.locator('body').innerText();

  console.log(
    JSON.stringify(
      {
        added: homeText.includes('2,40,000'),
        persisted: reloadText.includes('2,40,000'),
        errors,
      },
      null,
      2,
    ),
  );
  await browser.close();
})();
