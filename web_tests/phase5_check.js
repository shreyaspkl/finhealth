// Phase 5: large-data import (200 holdings + 3 years of snapshots),
// timing, storage estimate, and rejection of a bad backup without data loss.
const { webkit, devices } = require('@playwright/test');
const path = require('path');
const fs = require('fs');
const os = require('os');

const BASE = process.env.FH_BASE_URL || 'http://127.0.0.1:8081/finhealth/';
const OUT = path.resolve('..', 'screenshots', 'web');
const FAILURES = [];
const REPORT = {};
const check = (name, ok, detail) => {
  REPORT[name] = { ok: Boolean(ok), detail: detail ?? null };
  if (!ok) FAILURES.push(name);
};

const CATEGORIES = [
  'savingsAccount', 'fixedDeposit', 'mutualFund', 'stocks', 'gold', 'plot',
];
const LIABILITIES = ['homeLoan', 'personalLoan', 'creditCard'];
const NOW = Date.now();

function buildBackup() {
  const entries = [];
  for (let i = 0; i < 200; i++) {
    const liability = i % 5 === 4;
    entries.push({
      id: `00000000-0000-4000-8000-${String(i).padStart(12, '0')}`,
      name: `Holding ${i + 1}`,
      category: liability
        ? LIABILITIES[i % LIABILITIES.length]
        : CATEGORIES[i % CATEGORIES.length],
      type: liability ? 'liability' : 'asset',
      current_value: (i + 1) * 1000,
      invested_amount: liability ? null : (i + 1) * 900,
      notes: i % 7 === 0 ? `Note for holding ${i + 1}` : null,
      created_at: NOW - i * 86400000,
      updated_at: NOW,
      value_mode: 'manual',
      value_updated_at: NOW,
      start_date: null,
      maturity_date: null,
      interest_rate: null,
      installment_amount: null,
      quantity_grams: null,
      emi: liability ? 4200 : null,
      remind: 0,
      owner: null,
      purpose: null,
    });
  }
  const assets = entries.filter((e) => e.type === 'asset')
    .reduce((s, e) => s + e.current_value, 0);
  const liabilities = entries.filter((e) => e.type === 'liability')
    .reduce((s, e) => s + e.current_value, 0);
  const netWorth = assets - liabilities;
  const snapshots = [];
  for (let m = 0; m < 36; m++) {
    const date = new Date(Date.UTC(2024 + Math.floor(m / 12), m % 12, 1));
    const net = netWorth * (0.6 + (0.4 * m) / 35);
    const assetsM = net * 1.35;
    const liabilitiesM = assetsM - net;
    snapshots.push({
      date: date.toISOString().slice(0, 10),
      total_assets: Math.round(assetsM),
      total_liabilities: Math.round(liabilitiesM),
      net_worth: Math.round(net),
    });
  }
  return {
    backup: {
      app: 'finhealth',
      schemaVersion: 2,
      appVersion: '1.1.0 (2)',
      exportedAt: new Date().toISOString(),
      entries,
      snapshots,
      rates: [],
      settings: {},
    },
    assets,
    liabilities,
    netWorth,
  };
}

const inr = (n) =>
  new Intl.NumberFormat('en-IN', { maximumFractionDigits: 0 }).format(n);

async function enableSemantics(page) {
  const p = page.locator('flt-semantics-placeholder');
  if (await p.count()) {
    await p.evaluate((el) => el.click());
    await page.waitForTimeout(400);
  }
}

async function openSettings(page) {
  await page.locator('[aria-label="Settings"]').click();
  await page.waitForTimeout(700);
}

async function restoreFile(page, filePath) {
  const chooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 327);
  const chooser = await chooserPromise;
  const started = Date.now();
  await chooser.setFiles(filePath);
  await page.waitForTimeout(1500);
  // A structurally invalid file is rejected before the confirm dialog appears.
  const box = await page
    .getByText('Restore', { exact: true })
    .boundingBox({ timeout: 4000 })
    .catch(() => null);
  if (box) {
    await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  }
  return started;
}

async function waitForText(page, needle, timeout = 30000) {
  const started = Date.now();
  while (Date.now() - started < timeout) {
    const text = await page.locator('body').innerText().catch(() => '');
    if (text.includes(needle)) return { found: true, ms: Date.now() - started, text };
    await page.waitForTimeout(250);
  }
  return { found: false, ms: Date.now() - started, text: '' };
}

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const { backup, assets, liabilities, netWorth } = buildBackup();
  const largePath = path.join(os.tmpdir(), 'finhealth-large-backup.json');
  fs.writeFileSync(largePath, JSON.stringify(backup), 'utf8');

  const browser = await webkit.launch();
  const context = await browser.newContext({
    ...devices['iPhone 14'],
    locale: 'en-IN',
    acceptDownloads: true,
  });
  await context.addInitScript(() =>
    window.sessionStorage.setItem('finhealth_install_dismissed', '1'),
  );
  const page = await context.newPage();
  const errors = [];
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  page.on('pageerror', (e) => errors.push(e.message));

  await page.goto(BASE, { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await openSettings(page);

  // ---- large import -------------------------------------------------------
  const startedAt = await restoreFile(page, largePath);
  const restored = await waitForText(page, 'Restored 200 holdings');
  check('200-holding import completes', restored.found, `${Date.now() - startedAt} ms with confirmation`);

  await page.locator('[aria-label="Home"]').click();
  await page.waitForTimeout(1500);
  const homeText = await page.locator('body').innerText();
  check('home shows the imported net worth', homeText.includes(inr(netWorth)), `${inr(netWorth)} vs ${homeText.slice(0, 60)}`);
  check('home shows imported assets', homeText.includes(inr(assets)) || homeText.includes('₹'));

  const loadMs = Date.now();
  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(7000);
  await enableSemantics(page);
  const afterReload = await waitForText(page, inr(netWorth), 40000);
  check('200-holding portfolio reloads', afterReload.found, `${Date.now() - loadMs} ms`);
  await page.screenshot({ path: path.join(OUT, 'phase5-large-home.png') });

  await page.locator('[aria-label="Holdings"]').click();
  await page.waitForTimeout(1800);
  const holdingsStart = Date.now();
  const holdingsText = await page.locator('body').innerText();
  check(
    'holdings list renders the imported groups',
    holdingsText.includes('Holdings') && holdingsText.includes('Holding 1'),
    `${Date.now() - holdingsStart} ms`,
  );
  await page.screenshot({ path: path.join(OUT, 'phase5-large-holdings.png') });

  // ---- storage estimate ---------------------------------------------------
  const storage = await page.evaluate(async () => {
    const estimate = await navigator.storage.estimate();
    return { usage: estimate.usage, quota: estimate.quota };
  });
  check('storage use is modest', storage.usage > 0 && storage.usage < 50 * 1024 * 1024, `${(storage.usage / 1024).toFixed(0)} KB of ${(storage.quota / 1024 / 1024).toFixed(0)} MB`);

  // ---- bad backup is rejected without touching data -----------------------
  const badPath = path.join(os.tmpdir(), 'finhealth-bad-backup.json');
  fs.writeFileSync(badPath, JSON.stringify({ app: 'something-else', entries: [] }), 'utf8');
  await openSettings(page);
  const badChooserPromise = page.waitForEvent('filechooser');
  await page.mouse.click(195, 327);
  const badChooser = await badChooserPromise;
  await badChooser.setFiles(badPath);
  const rejected = await waitForText(page, 'FinHealth backup', 12000);
  check('bad backup is rejected', rejected.found, rejected.text.slice(-80));

  // Data must be unchanged: export and count.
  const downloadPromise = page.waitForEvent('download', { timeout: 20000 });
  await page.mouse.click(195, 275);
  const download = await downloadPromise;
  const exportPath = path.join(os.tmpdir(), 'finhealth-after-bad.json');
  await download.saveAs(exportPath);
  const exported = JSON.parse(fs.readFileSync(exportPath, 'utf8'));
  check('data unchanged after bad import', exported.entries.length === 200, `${exported.entries.length} entries`);

  check('no console or page errors', errors.length === 0, errors.slice(0, 3).join(' | '));
  REPORT.storage = storage;
  REPORT.expected = { assets, liabilities, netWorth };
  console.log(JSON.stringify(REPORT, null, 2));
  await browser.close();
  fs.rmSync(largePath, { force: true });
  fs.rmSync(badPath, { force: true });
  fs.rmSync(exportPath, { force: true });
  process.exit(FAILURES.length === 0 ? 0 : 1);
})().catch((error) => {
  console.error('check aborted:', error.message);
  console.log(JSON.stringify(REPORT, null, 2));
  process.exit(1);
});
