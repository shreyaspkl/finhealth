const { webkit, devices } = require('@playwright/test');
const path = require('path');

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

async function enableSemantics(page) {
  const p = page.locator('flt-semantics-placeholder');
  if (await p.count()) {
    await p.evaluate((el) => el.click());
    await page.waitForTimeout(400);
  }
}

async function clickText(page, text, fallback) {
  const locator = page.getByText(text, { exact: true });
  const box = await locator.boundingBox().catch(() => null);
  if (box) {
    await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  } else if (fallback) {
    await page.mouse.click(fallback.x, fallback.y);
  } else {
    await locator.evaluate((el) => el.click());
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
  const origins = new Set();
  page.on('request', (request) => {
    try {
      origins.add(new URL(request.url()).origin);
    } catch (_) {}
  });
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));

  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await page.screenshot({ path: path.join(out, 'review-install-guide.png') });
  await enableSemantics(page);
  await skipTour(page);
  const guideText = await page.locator('body').innerText();

  await clickText(page, 'Continue in browser anyway', { x: 195, y: 590 });
  await page.waitForTimeout(500);
  await page.screenshot({ path: path.join(out, 'review-install-warning.png') });
  await clickText(page, 'Continue in Safari', { x: 195, y: 700 });
  await page.waitForTimeout(5000);
  await enableSemantics(page);
  await skipTour(page);
  await page.screenshot({ path: path.join(out, 'pwa-home.png') });

  const sw = await page.evaluate(async () => {
    const reg = await navigator.serviceWorker.ready;
    return {
      controller: !!navigator.serviceWorker.controller,
      active: reg.active?.scriptURL,
      caches: await caches.keys(),
    };
  });
  await page.waitForTimeout(5000);

  await context.setOffline(true);
  await page.reload({ waitUntil: 'domcontentloaded' }).catch((e) => errors.push(e.message));
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await skipTour(page);
  await page.screenshot({ path: path.join(out, 'offline-home.png') });
  const offlineText = await page.locator('body').innerText().catch(() => '');
  await context.setOffline(false);
  await context.close();

  const desktop = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const desktopPage = await desktop.newPage();
  await desktopPage.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await desktopPage.waitForTimeout(9000);
  await desktopPage.screenshot({ path: path.join(out, 'desktop-width.png') });
  const desktopText = await desktopPage.locator('body').innerText();
  await desktop.close();

  console.log(
    JSON.stringify(
      {
        guideShown: guideText.includes('Install FinHealth'),
        guideHasSteps: guideText.includes('Add to Home Screen'),
        desktopGuideShown: desktopText.includes('Install FinHealth'),
        sw,
        offlineLoaded: offlineText.includes('Net worth'),
        origins: [...origins].sort(),
        errors,
      },
      null,
      2,
    ),
  );
  await browser.close();
})();

