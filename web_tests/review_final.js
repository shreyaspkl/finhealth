const { webkit, devices } = require('@playwright/test');
const path = require('path');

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
    return true;
  }
  if (fallback) await page.mouse.click(fallback.x, fallback.y);
  return false;
}

(async () => {
  const out = path.resolve('..', 'screenshots', 'web');
  const browser = await webkit.launch();

  // Install guide (iOS Safari, not standalone).
  const guideContext = await browser.newContext({ ...devices['iPhone 14'], locale: 'en-IN' });
  const guidePage = await guideContext.newPage();
  await guidePage.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await guidePage.waitForTimeout(9000);
  await guidePage.screenshot({ path: path.join(out, 'review-install-guide.png') });
  await enableSemantics(guidePage);
  await clickText(guidePage, 'Continue in browser anyway', { x: 195, y: 590 });
  await guidePage.waitForTimeout(500);
  await guidePage.screenshot({ path: path.join(out, 'review-install-warning.png') });
  await clickText(guidePage, 'Continue in Safari', { x: 195, y: 700 });
  await guidePage.waitForTimeout(3000);
  await guideContext.close();

  // Seeded app with the backup exported from the Android app.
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
  await page.waitForTimeout(1400);
  const restoreBox = await page.getByText('Restore', { exact: true }).boundingBox();
  await page.mouse.click(
    restoreBox.x + restoreBox.width / 2,
    restoreBox.y + restoreBox.height / 2,
  );
  await page.waitForTimeout(4200);

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(1200);
  await page.screenshot({ path: path.join(out, 'review-home-data.png') });
  const homeText = await page.locator('body').innerText();

  await page.locator('[aria-label="Holdings"]').click();
  await page.waitForTimeout(1000);
  await page.screenshot({ path: path.join(out, 'review-holdings.png') });
  // Mobile WebKit has no mouse wheel and Flutter ignores mouse drags, so use a
  // taller viewport to capture the rest of the holdings list in one shot.
  const phoneViewport = page.viewportSize();
  await page.setViewportSize({ width: 390, height: 1700 });
  await page.waitForTimeout(900);
  await page.screenshot({ path: path.join(out, 'review-holdings-full.png') });
  await page.setViewportSize(phoneViewport);
  await page.waitForTimeout(700);

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(400);
  await page.mouse.click(327, 548);
  await page.waitForTimeout(1000);
  await page.screenshot({ path: path.join(out, 'review-add-form.png') });
  await page.mouse.click(30, 28);
  await page.waitForTimeout(700);

  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  await page.screenshot({ path: path.join(out, 'review-settings-light.png') });
  await page.getByText('Dark', { exact: true }).click();
  await page.waitForTimeout(700);
  await page.screenshot({ path: path.join(out, 'review-settings-dark.png') });

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(900);
  await page.screenshot({ path: path.join(out, 'review-home-dark.png') });

  console.log(
    JSON.stringify(
      {
        homeLoaded: homeText.includes('27,20,000') || homeText.includes('2,72'),
        homeText: homeText.slice(0, 600),
        errors,
      },
      null,
      2,
    ),
  );
  await browser.close();
})();
