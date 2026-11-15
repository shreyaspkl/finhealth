const { webkit, devices } = require('@playwright/test');
const path = require('path');

(async () => {
  const out = path.resolve('..', 'screenshots', 'web');
  const browser = await webkit.launch();
  const context = await browser.newContext({
    ...devices['iPhone 14'],
    locale: 'en-IN',
  });
  await context.addInitScript(() => {
    window.sessionStorage.setItem('finhealth_install_dismissed', '1');
  });
  const page = await context.newPage();
  const errors = [];
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));

  async function enableSemantics() {
    const p = page.locator('flt-semantics-placeholder');
    if (await p.count()) {
      await p.evaluate((el) => el.click());
      await page.waitForTimeout(400);
    }
  }

  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics();

  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(600);

  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 345);
  const chooser = await chooserPromise;
  await chooser.setFiles(path.resolve('android-backup.json'));
  await page.waitForTimeout(1200);
  await page.mouse.click(277, 533);
  await page.waitForTimeout(1800);

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(1200);
  await page.screenshot({ path: path.join(out, 'review-home-data.png') });
  const homeText = await page.locator('body').innerText();

  await page.locator('[aria-label="Holdings"]').click();
  await page.waitForTimeout(1000);
  await page.screenshot({ path: path.join(out, 'review-holdings.png') });

  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  await page.screenshot({ path: path.join(out, 'review-settings.png') });
  await page.getByText('Dark', { exact: true }).click();
  await page.waitForTimeout(700);
  await page.screenshot({ path: path.join(out, 'review-settings-dark.png') });

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(900);
  await page.screenshot({ path: path.join(out, 'review-home-dark.png') });

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(300);
  await page.mouse.click(327, 548);
  await page.waitForTimeout(1000);
  await page.screenshot({ path: path.join(out, 'review-add-form.png') });

  console.log(
    JSON.stringify(
      {
        homeHasData: homeText.includes('27,20,000') || homeText.includes('2,72'),
        homeText: homeText.slice(0, 600),
        errors,
      },
      null,
      2,
    ),
  );
  await browser.close();
})();
