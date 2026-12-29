// check linked selections without assuming a particular snapshot
const {chromium} = require('playwright-core');
const assert = require('node:assert/strict');
const base = process.env.PREVIEW_URL || 'http://127.0.0.1:4321/';

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH || undefined,
    headless: true
  });
  try {
    const page = await browser.newPage({viewport: {width: 1366, height: 768}});
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(base, {waitUntil: 'networkidle'});
    const cells = page.locator('.geom1_tile_heatmap rect.geom');
    await cells.first().waitFor();
    const choices = await cells.evaluateAll(nodes => nodes.map(node => {
      const data = node.__data__;
      const counts = data.tooltip.match(/(\d+) \/ (\d+) problems/);
      return counts && {key: data.clickSelects, count: Number(counts[1])};
    }));
    assert(choices.length > 0 && choices.every(Boolean), 'Invalid heatmap data');
    const positive = choices.filter(cell => cell.count > 0);
    assert(positive.length, 'No positive cells');
    const selected = [positive[0]];
    const other = positive.find(cell => cell.key !== positive[0].key);
    const empty = choices.find(cell => cell.count === 0);
    if (other) selected.push(other);
    if (empty) selected.push(empty);
    for (const cell of selected) {
      const index = choices.findIndex(item => item.key === cell.key);
      await cells.nth(index).click();
      const [topic, rating] = cell.key.split(' | ');
      const label = 'Topic: ' + topic + ' | Rating: ' + rating + ' | n = ' + cell.count;
      await page.waitForFunction(expected =>
        document.querySelector('.geom6_text_cooccurrence text.geom')?.textContent === expected, label);
      const state = await page.evaluate(() => ({
        bars: [...document.querySelectorAll('.geom2_rect_cooccurrence rect.geom')].map(n => n.__data__),
        points: [...document.querySelectorAll('.geom7_point_explorer circle')].map(n => n.__data__),
        explorer: document.querySelector('.geom9_text_explorer text.geom')?.textContent
      }));
      assert.equal(state.explorer, label);
      assert(state.bars.length <= 10);
      assert(state.points.length <= cell.count);
      assert([...state.bars, ...state.points].every(row => row.showSelected1 === cell.key));
      if (!cell.count) {
        assert.equal(state.points.length, 0);
        assert.equal(state.bars.length, 0);
      }
    }
    assert.deepEqual(errors, []);
    console.log('Linked selection smoke check passed for', selected.length, 'cells.');
    if (!empty) console.log('No empty cell exists in this snapshot.');
  } finally {
    await browser.close();
  }
}
main().catch(error => { console.error(error); process.exitCode = 1; });
