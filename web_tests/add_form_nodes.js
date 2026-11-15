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
  await page.goto('http://127.0.0.1:8080', { waitUntil: 'domcontentloaded' });
  await page.waitForTimeout(9000);
  await enableSemantics(page);
  await page.mouse.click(327, 548);
  await page.waitForTimeout(1200);
  await page.screenshot({ path: path.resolve('..', 'screenshots', 'web', 'add-form-probe.png') });
  const nodes = await page.locator('flt-semantics').evaluateAll((els) =>
    els
      .map((e) => {
        const r = e.getBoundingClientRect();
        return {
          text: (e.textContent || '').slice(0, 80),
          aria: e.getAttribute('aria-label'),
          role: e.getAttribute('role'),
          x: Math.round(r.x),
          y: Math.round(r.y),
          w: Math.round(r.width),
          h: Math.round(r.height),
        };
      })
      .filter((n) => n.role || n.aria || n.text.includes('Name') || n.text.includes('Current')),
  );
  console.log(JSON.stringify(nodes, null, 2));
  await browser.close();
})();
