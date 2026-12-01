// Phase 4/5 check: GitHub-Pages-style subpath deploy, single-origin audit,
// offline reload, and persistence across a browser restart.
const { webkit, devices } = require('@playwright/test');
const path = require('path');
const fs = require('fs');
const os = require('os');

const BASE = process.env.FH_BASE_URL || 'http://127.0.0.1:8081/finhealth/';
const OUT = path.resolve('..', 'screenshots', 'web');
const EXPECTED_ORIGIN = new URL(BASE).origin;
const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'fh-profile-'));

const failures = [];
const report = {};
function check(name, ok, detail) {
  report[name] = { ok: Boolean(ok), detail: detail ?? null };
  if (!ok) failures.push(name);
}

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

async function launch() {
  const context = await webkit.launchPersistentContext(profile, {
    ...devices['iPhone 14'],
    locale: 'en-IN',
    acceptDownloads: true,
  });
  await context.addInitScript(() =>
    window.sessionStorage.setItem('finhealth_install_dismissed', '1'),
  );
  return context;
}

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const origins = new Set();
  const errors = [];
  const watch = (page) => {
    page.on('request', (request) => {
      try {
        origins.add(new URL(request.url()).origin);
      } catch (_) {}
    });
    page.on('console', (m) => {
      if (m.type() === 'error') errors.push(m.text());
    });
    page.on('pageerror', (e) => errors.push(e.message));
  };

  // ---- first session -------------------------------------------------------
  let context = await launch();
  let page = context.pages()[0] ?? (await context.newPage());
  watch(page);
  await page.goto(BASE, { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await skipTour(page);
  check('loads under /finhealth/', await page.locator('body').innerText().then((t) => t.includes('FinHealth')));

  const manifest = await page.evaluate(async () => {
    const link = document.querySelector('link[rel="manifest"]');
    const response = await fetch(link.href);
    const data = await response.json();
    return {
      href: link.href,
      scope: new URL(data.scope, link.href).href,
      startUrl: new URL(data.start_url, link.href).href,
      display: data.display,
      icons: data.icons.length,
    };
  });
  check('manifest scope is /finhealth/', manifest.scope === BASE, manifest.scope);
  check('manifest start_url is /finhealth/', manifest.startUrl === BASE, manifest.startUrl);
  check('manifest is standalone with 4 icons', manifest.display === 'standalone' && manifest.icons >= 4);

  // Add one entry through the real form. Home no longer has a FAB, so use the
  // Add button on the Holdings dashboard.
  await page.locator('[aria-label="Holdings"]').click();
  await page.waitForTimeout(900);
  await page.mouse.click(327, 548);
  await page.waitForTimeout(900);
  for (let i = 0; i < 5; i++) await page.keyboard.press('Tab');
  await page.waitForTimeout(500);
  await page.keyboard.type('Deploy Check', { delay: 70 });
  await page.waitForTimeout(400);
  await page.keyboard.press('Tab');
  await page.waitForTimeout(600);
  await page.keyboard.type('123456', { delay: 70 });
  await page.waitForTimeout(400);
  for (let i = 0; i < 4; i++) await page.keyboard.press('Tab');
  await page.keyboard.press('Enter');
  await page.waitForTimeout(1500);
  check('entry saved', (await page.locator('body').innerText()).includes('1,23,456'));

  // Export a backup.
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
  const downloadPromise = page.waitForEvent('download', { timeout: 15000 });
  await page.mouse.click(195, 275);
  const download = await downloadPromise;
  const backupPath = path.join(os.tmpdir(), 'finhealth-phase4-backup.json');
  await download.saveAs(backupPath);
  const backup = JSON.parse(fs.readFileSync(backupPath, 'utf8'));
  check('export contains the entry', backup.entries.length === 1 && backup.app === 'finhealth', `${backup.entries.length} entries`);

  // Service worker scope + cache.
  const sw = await page.evaluate(async () => {
    const reg = await navigator.serviceWorker.ready;
    return {
      scope: reg.scope,
      controlled: Boolean(navigator.serviceWorker.controller),
      caches: await caches.keys(),
    };
  });
  check('service worker scope matches the deploy path', sw.scope === BASE, sw.scope);
  check('service worker controls the page', sw.controlled);
  check('offline cache present', /^finhealth-[0-9a-f]{8}-[0-9a-f]{8}$/.test(sw.caches[0] ?? ''), sw.caches.join(','));

  // Flutter loads CanvasKit before the worker controls the page; the page then
  // seeds those URLs into the cache. Wait for that before going offline.
  const seeded = await page.evaluate(async () => {
    const deadline = Date.now() + 20000;
    while (Date.now() < deadline) {
      const keys = await caches.keys();
      if (keys.length) {
        const cache = await caches.open(keys[0]);
        const requests = await cache.keys();
        if (requests.some((request) => request.url.includes('canvaskit'))) {
          return requests.length;
        }
      }
      await new Promise((resolve) => setTimeout(resolve, 500));
    }
    return 0;
  });
  check('CanvasKit cached for offline use', seeded > 0, `${seeded} cached responses`);

  // Offline reload.
  await context.setOffline(true);
  await page.reload({ waitUntil: 'domcontentloaded' }).catch((e) => errors.push(`offline reload: ${e.message}`));
  await page.waitForTimeout(8000);
  await enableSemantics(page);
  await skipTour(page);
  const offlineText = await page.locator('body').innerText().catch(() => '');
  await page.screenshot({ path: path.join(OUT, 'phase4-offline-subpath.png') });
  check('offline reload renders Home', offlineText.includes('Net worth'), offlineText.slice(0, 80));
  check('offline keeps the entry', offlineText.includes('1,23,456'));
  await context.setOffline(false);
  await context.close();

  // ---- restart with the same browser profile ------------------------------
  context = await launch();
  page = context.pages()[0] ?? (await context.newPage());
  watch(page);
  await page.goto(BASE, { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await skipTour(page);
  const restartText = await page.locator('body').innerText();
  check('entry survives a browser restart', restartText.includes('1,23,456'), restartText.slice(0, 80));
  await page.screenshot({ path: path.join(OUT, 'phase4-restart.png') });
  await context.close();

  // ---- audits -------------------------------------------------------------
  const otherOrigins = [...origins].filter((o) => o !== EXPECTED_ORIGIN);
  check('no cross-origin requests', otherOrigins.length === 0, [...origins].join(','));
  const offlineErrors = errors.filter((e) => !/Load failed|offline/i.test(e));
  check('no console or page errors', offlineErrors.length === 0, offlineErrors.slice(0, 3).join(' | '));

  report.origins = [...origins].sort();
  report.errors = errors.slice(0, 6);
  console.log(JSON.stringify(report, null, 2));
  fs.rmSync(profile, { recursive: true, force: true });
  process.exit(failures.length === 0 ? 0 : 1);
})().catch(async (error) => {
  console.error('check aborted:', error.message);
  console.log(JSON.stringify(report, null, 2));
  try {
    fs.rmSync(profile, { recursive: true, force: true });
  } catch (_) {}
  process.exit(1);
});


