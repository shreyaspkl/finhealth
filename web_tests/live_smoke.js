// Smoke test for a deployed URL. Checks the shell, manifest, service worker and
// (when the network allows) that the Flutter app actually boots.
//   FH_BASE_URL=https://user.github.io/repo/ node live_smoke.js
const { webkit, devices } = require('@playwright/test');

const BASE = process.env.FH_BASE_URL || 'https://shreyaspkl.github.io/finhealth/';
const BOOT_TIMEOUT = Number(process.env.FH_BOOT_TIMEOUT_MS || 180000);
const OUT = require('path').resolve('..', 'screenshots', 'web');
const failures = [];
const report = {};
const check = (name, ok, detail) => {
  report[name] = { ok: Boolean(ok), detail: detail ?? null };
  if (!ok) failures.push(name);
};

(async () => {
  const browser = await webkit.launch();
  const context = await browser.newContext({
    ...devices['iPhone 14'],
    locale: 'en-IN',
  });
  const page = await context.newPage();
  const errors = [];
  const origins = new Set();
  page.on('request', (r) => {
    try {
      origins.add(new URL(r.url()).origin);
    } catch (_) {}
  });
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));

  await page.goto(BASE, { waitUntil: 'domcontentloaded', timeout: 120000 });
  const shell = await page.evaluate(() => {
    const link = document.querySelector('link[rel="manifest"]');
    return {
      base: document.querySelector('base')?.getAttribute('href'),
      manifest: link?.href,
      appleIcon: document.querySelector('link[rel="apple-touch-icon"]')?.href,
      title: document.title,
      loading: Boolean(document.getElementById('fh-loading')),
    };
  });
  check('shell served with the deploy base path', shell.base === new URL(BASE).pathname, shell.base);
  check('apple-touch-icon linked', Boolean(shell.appleIcon));
  check('title is FinHealth', shell.title === 'FinHealth', shell.title);

  const manifest = await page.evaluate(async () => {
    const link = document.querySelector('link[rel="manifest"]');
    const response = await fetch(link.href);
    const data = await response.json();
    return {
      scope: new URL(data.scope, link.href).href,
      startUrl: new URL(data.start_url, link.href).href,
      display: data.display,
      icons: data.icons.length,
    };
  });
  check('manifest scope matches', manifest.scope === BASE, manifest.scope);
  check('manifest start_url matches', manifest.startUrl === BASE, manifest.startUrl);
  check('manifest is installable', manifest.display === 'standalone' && manifest.icons >= 4);

  // Boot the Flutter app. First load size is ~8 MB, so this can take a while on
  // a throttled connection.
  const started = Date.now();
  await page
    .waitForSelector('flutter-view', { timeout: BOOT_TIMEOUT })
    .catch(() => null);
  const booted = (await page.locator('flutter-view').count()) > 0;
  check('Flutter app boots', booted, `${Date.now() - started} ms`);
  if (booted) {
    await page.waitForTimeout(3000);
    const placeholder = page.locator('flt-semantics-placeholder');
    if (await placeholder.count()) {
      await placeholder.evaluate((el) => el.click());
      await page.waitForTimeout(600);
    }
    // A fresh profile shows the first-run tour; skip it for the smoke test.
    const skip = page.getByText('Skip', { exact: true });
    if ((await skip.count()) > 0) {
      const box = await skip.first().boundingBox();
      if (box) {
        await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
        await page.waitForTimeout(900);
      }
    }
    const text = await page.locator('body').innerText().catch(() => '');
    check(
      'app renders Home',
      text.includes('Overview') || text.includes('Install FinHealth'),
    );
    await page.screenshot({ path: `${OUT}/live-home.png` });

    const sw = await page.evaluate(async () => {
      const reg = await navigator.serviceWorker.ready;
      return {
        scope: reg.scope,
        caches: await caches.keys(),
      };
    });
    check('service worker scope matches', sw.scope === BASE, sw.scope);
    check('offline cache created', /^finhealth-[0-9a-f]{8}-[0-9a-f]{8}$/.test(sw.caches[0] ?? ''), sw.caches.join(','));

    await context.setOffline(true);
    await page.reload({ waitUntil: 'domcontentloaded' }).catch(() => {});
    await page.waitForTimeout(12000);
    check('offline reload works', (await page.locator('flutter-view').count()) > 0);
    await context.setOffline(false);
  }

  const others = [...origins].filter((o) => o !== new URL(BASE).origin);
  check('no cross-origin requests', others.length === 0, others.join(','));
  report.origins = [...origins].sort();
  report.errors = errors.slice(0, 5);
  console.log(JSON.stringify(report, null, 2));
  await browser.close();
  process.exit(failures.length === 0 ? 0 : 1);
})().catch((error) => {
  console.error('smoke test aborted:', error.message);
  console.log(JSON.stringify(report, null, 2));
  process.exit(1);
});

