// run against preview.r with --no-browser
const {chromium} = require('playwright-core');
const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');
const root = path.resolve(__dirname, '..');
const shots = path.join(root, 'screenshots');
const saveScreenshots = process.argv.includes('--screenshots');
if (saveScreenshots) fs.mkdirSync(shots, {recursive: true});
const base = process.env.PREVIEW_URL || 'http://127.0.0.1:4321/';
const chrome = process.env.CHROME_PATH || undefined;

async function main() {
  const browser = await chromium.launch({executablePath: chrome, headless: true});
  try {
    const context = await browser.newContext({viewport: {width: 1366, height: 768}});
    const page = await context.newPage();
    const errors = [], failed = [];
    page.on('pageerror', e => errors.push(e.message));
    page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
    page.on('response', r => { if (r.status() >= 400) failed.push(r.status() + ' ' + r.url()); });
    page.on('requestfailed', r => failed.push(r.url() + ' ' + JSON.stringify(r.failure())));
    const tiles = page.locator('.geom1_tile_heatmap rect.geom');
    async function tileStroke(key) {
      return tiles.evaluateAll((els, k) => {
        const tile = els.find(e => e.__data__?.clickSelects === k);
        return tile && getComputedStyle(tile).stroke;
      }, key);
    }
    async function select(key) {
      const i = await tiles.evaluateAll((els, k) =>
        els.findIndex(e => e.__data__ && e.__data__.clickSelects === k), key);
      assert(i >= 0, 'Missing cell ' + key);
      await tiles.nth(i).click();
      await page.waitForFunction(k => {
        const [topic, rating] = k.split(' | ');
        return document.querySelector('.geom6_text_cooccurrence text.geom')
          ?.textContent?.startsWith('Topic: ' + topic + ' | Rating: ' + rating + ' | n = ');
      }, key);
      await page.waitForTimeout(300);
    }
    async function state() {
      return page.evaluate(() => ({
        label: document.querySelector('.geom6_text_cooccurrence text.geom')?.textContent,
        bars: [...document.querySelectorAll('.geom2_rect_cooccurrence rect.geom')].map(e => e.__data__),
        points: [...document.querySelectorAll('.geom7_point_explorer circle')].map(e => e.__data__)
      }));
    }
    await page.goto(base, {waitUntil: 'networkidle'});
    await page.waitForTimeout(800);
    let s = await state();
    assert.equal(s.label, 'Topic: dp | Rating: 1600 | n = 98');
    assert.equal(s.points.length, 98);
    assert.equal(s.bars.length, 10);
    assert(s.bars.some(b => b.tooltip.includes('39 / 98')));
    assert(s.points.every(p => p.showSelected1 === 'dp | 1600'));
    assert.equal(await tileStroke('dp | 1600'), 'rgb(36, 55, 70)');
    const shot = name => saveScreenshots ? page.screenshot({path: path.join(shots, name)}) : Promise.resolve();
    console.log('1366 viewport document width:', await page.evaluate(() => document.documentElement.scrollWidth));
    await shot('01_dp_1600.png');
    await page.setViewportSize({width: 1920, height: 1080});
    await shot('06_dp_1600_1920x1080.png');
    console.log('1920 viewport document width:', await page.evaluate(() => document.documentElement.scrollWidth));
    const wideIndex = await tiles.evaluateAll(els =>
      els.findIndex(e => e.__data__?.clickSelects === 'greedy | 1600'));
    await tiles.nth(wideIndex).hover();
    const wideTile = await tiles.nth(wideIndex).boundingBox();
    const wideTip = await page.locator('.animint-tooltip').boundingBox();
    assert(wideTip && wideTile, 'Missing wide-screen tooltip');
    assert(Math.abs(wideTip.x - (wideTile.x + wideTile.width / 2)) < 40,
      'Wide-screen tooltip is displaced');
    await select('greedy | 1600');
    await select('dp | 1600');
    console.log('Wide-screen selection and tooltip positioning passed.');
    await page.setViewportSize({width: 1366, height: 768});
    console.log('Initial DP / 1600: 98 points, 10 bars; greedy 39 / 98.');

    const dpTile = await tiles.evaluateAll(els =>
      els.findIndex(e => e.__data__?.clickSelects === 'dp | 1600'));
    await tiles.nth(dpTile).hover();
    const tooltip = page.locator('.animint-tooltip');
    assert((await tooltip.innerText()).includes('problems'));
    assert(Number(await tooltip.evaluate(e => getComputedStyle(e).opacity)) > 0);
    await page.waitForTimeout(250);
    await shot('02_heatmap_tooltip.png');
    await page.locator('.geom2_rect_cooccurrence rect.geom').first().hover();
    assert((await tooltip.innerText()).includes('focal problems'));
    console.log('Heatmap and co-occurrence hover tooltips visible.');

    await select('greedy | 1600');
    s = await state();
    assert.equal(await tileStroke('greedy | 1600'), 'rgb(36, 55, 70)');
    assert.equal(await tileStroke('dp | 1600'), 'rgb(255, 255, 255)');
    assert.equal(s.points.length, 199);
    assert(s.points.every(p => p.showSelected1 === 'greedy | 1600'));
    await select('greedy | 900');
    s = await state();
    assert.equal(s.points.length, 137);
    assert(s.bars.every(b => b.showSelected1 === 'greedy | 900'));
    await page.mouse.move(5, 5);
    await page.waitForTimeout(350);
    await shot('03_greedy_900.png');
    await select('dp | 800');
    s = await state();
    assert.equal(s.points.length, 29);
    await select('communication | 800');
    s = await state();
    assert.equal(s.points.length, 0);
    assert.equal(s.bars.length, 0);
    assert((await page.locator('body').innerText()).includes('No focal problems at this rating'));
    assert((await page.locator('body').innerText()).includes('No solver counts to display'));
    await page.mouse.move(5, 5);
    await page.waitForTimeout(350);
    await shot('04_empty_selection.png');
    console.log('Topic, rating and empty selections updated both panels.');

    await select('dp | 1600');
    // intercept the external destination to test the browser's link navigation
    // without depending on codeforces availability.
    await context.route('https://codeforces.com/**', route =>
      route.fulfill({status: 200, contentType: 'text/plain', body: 'Link target test'}));
    const links = page.locator('.geom7_point_explorer a.geom');
    const i = await links.evaluateAll(els => {
      let best = 0;
      for (let j = 1; j < els.length; j++) {
        if (+els[j].querySelector('circle').getAttribute('cx') >
            +els[best].querySelector('circle').getAttribute('cx')) best = j;
      }
      return best;
    });
    const link = links.nth(i);
    const href = await link.evaluate(e => e.getAttributeNS('http://www.w3.org/1999/xlink', 'href'));
    assert(/^https:\/\/codeforces\.com\/contest\/\d+\/problem\/[A-Za-z0-9]+$/.test(href));
    await link.locator('circle').hover();
    assert((await tooltip.innerText()).includes('Lifetime solvers'));
    await page.waitForTimeout(250);
    const tipBox = await tooltip.boundingBox();
    assert(tipBox && tipBox.x >= 0 && tipBox.x + tipBox.width <= 1366 &&
      tipBox.y >= 0 && tipBox.y + tipBox.height <= 768, 'Problem tooltip is clipped');
    await shot('05_problem_tooltip.png');
    const popupPromise = page.waitForEvent('popup');
    await link.locator('circle').click();
    const popup = await popupPromise;
    await popup.waitForLoadState('domcontentloaded');
    assert.equal(popup.url(), href);
    await popup.close();
    console.log('Problem tooltip and link navigation verified with intercepted destination.');
    assert.deepEqual(errors, []);
    assert.deepEqual(failed, []);
    console.log('No page errors or failed HTTP requests observed.');
  } finally {
    await browser.close();
  }
}
main().catch(e => { console.error(e); process.exitCode = 1; });
