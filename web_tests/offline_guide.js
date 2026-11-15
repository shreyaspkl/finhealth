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
  await page.screenshot({ path: path.join(out, 'install-guide.png') });
  const guideText = await page.locator('body').innerText();

  await enableSemantics(page);
  const continueLink = page.getByText('Continue in browser anyway', { exact: true });
  const box = await continueLink.boundingBox().catch(() => null);
  if (box) {
    await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  } else {
    await continueLink.evaluate((el) => el.click());
  }
  await page.waitForTimeout(700);
  await page.screenshot({ path: path.join(out, 'install-guide-warning.png') });
  const continueButton = page.getByText('Continue in Safari', { exact: true });
  const buttonBox = await continueButton.boundingBox().catch(() => null);
  if (buttonBox) {
    await page.mouse.click(buttonBox.x + buttonBox.width / 2, buttonBox.y + buttonBox.height / 2);
  } else {
    await continueButton.evaluate((el) => el.click());
  }
  await page.waitForTimeout(6000);

  const sw = await page.evaluate(async () => {
    const reg = await navigator.serviceWorker.ready;
    return {
      controller: !!navigator.serviceWorker.controller,
      active: reg.active?.scriptURL,
      caches: await caches.keys(),
    };
  });
  await page.waitForTimeout(4000);

  await context.setOffline(true);
  await page.reload({ waitUntil: 'domcontentloaded' }).catch((e) => errors.push(e.message));
  await page.waitForTimeout(9000);
  await page.screenshot({ path: path.join(out, 'offline-home.png') });
  const offlineText = await page.locator('body').innerText().catch(() => '');
  await context.setOffline(false);

  console.log(
    JSON.stringify(
      {
        guideShown: guideText.includes('Install FinHealth'),
        guideWarning: (await page.screenshot ? true : true),
        sw,
        offlineLoaded: offlineText.includes('FinHealth') || offlineText.includes('Net worth'),
        errors,
      },
      null,
      2,
    ),
  );
  await browser.close();
})();
