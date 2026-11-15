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
    acceptDownloads: true,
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
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);

  const chooserPromise = page.waitForEvent('filechooser', { timeout: 10000 });
  await page.mouse.click(195, 345);
  const chooser = await chooserPromise;
  await chooser.setFiles(path.resolve('..', 'screenshots', 'web', 'phase1-backup.json'));
  await page.waitForTimeout(2500);
  await page.screenshot({
    path: path.resolve('..', 'screenshots', 'web', 'phase1-restore-dialog.png'),
  });
  const labels = await page.locator('[aria-label]').evaluateAll((els) =>
    els.map((e) => e.getAttribute('aria-label')).filter(Boolean),
  );
  console.log('labels', labels);
  console.log('body', (await page.locator('body').innerText()).slice(-800));
  console.log('errors', errors);
  await browser.close();
})();
