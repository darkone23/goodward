const { test, expect, waitForScrubValues, spyViewTransitions } = require('./fixtures');

test('view navigation uses a view transition while result swaps opt out', async ({ page }) => {
  await page.goto('/console');
  await spyViewTransitions(page);
  await page.click('a[href="/explore"]');
  await expect(page).toHaveURL(/\/explore$/);
  await expect(page.locator('.experiment').first()).toBeVisible();
  await page.waitForTimeout(250);
  const navCount = await page.evaluate(() => window._vtCount);
  expect(navCount).toBeGreaterThanOrEqual(1);
  await page.locator('.experiment').first().locator('[data-knob-preset]').first().click();
  await page.waitForTimeout(500);
  expect(await page.evaluate(() => window._vtCount)).toBe(navCount);
});

test('Explore knobs preset/reset and worksheet cells target their own result', async ({ page }) => {
  await page.goto('/explore');
  await expect(page.locator('.experiment').first()).toBeVisible();
  const card = page.locator('.experiment').first();
  const knob = card.locator('.gw-knob input[data-knob]').first();
  const preset = card.locator('[data-knob-preset]').first();
  const presetValue = await preset.getAttribute('data-value');
  await preset.click();
  await expect(knob).toHaveValue(presetValue);
  await card.locator('[data-knob-reset]').first().click();
  await expect(knob).toHaveValue(await knob.getAttribute('data-default'));

  const cell = page.locator('#sheet .cell').first();
  const textarea = cell.locator('textarea');
  await textarea.fill('1 2 3');
  await cell.locator('button[type=submit]').click();
  const chartBox = page.locator('[data-cell="c1"] .cell-result .chart-box');
  await expect(chartBox.locator('canvas')).toBeVisible();
  await chartBox.evaluate((el) => { el._cellAlive = true; });

  await textarea.fill('1 2 5');
  await cell.locator('button[type=submit]').click();
  await expect.poll(() => page.locator('[data-cell="c1"] .cell-result script[type="application/json"]').first().textContent()).toContain('[1,2,5]');
  await expect.poll(() => page.evaluate(() => document.querySelector('[data-cell="c1"] .cell-result .chart-box')?._cellAlive)).toBe(true);

  await page.click('#add-cell');
  const added = page.locator('#sheet .cell').last();
  await added.locator('textarea').fill('7 8 9');
  await added.locator('button[type=submit]').click();
  await expect.poll(() => added.locator('.cell-result script[type="application/json"]').first().textContent()).toContain('[7,8,9]');
});

test.describe('mobile touch layout', () => {
  test.use({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true });

  test('keeps controls touch-sized, in view and free of horizontal overflow', async ({ page }) => {
    await page.goto('/explore');
    await expect(page.locator('.experiment').first()).toBeVisible();
    const metrics = await page.evaluate(() => ({
      rangeHeight: document.querySelector('.gw-knob .gw-range')?.getBoundingClientRect().height || 0,
      overflow: document.documentElement.scrollWidth - window.innerWidth,
    }));
    expect(metrics.rangeHeight).toBeGreaterThanOrEqual(40);
    expect(metrics.overflow).toBeLessThanOrEqual(2);

    await page.goto('/console');
    await page.fill('#expr', '0.5+0.5');
    await waitForScrubValues(page, ['0.5', '0.5']);
    await page.locator('.scrub-toggle').first().click();
    const panel = await page.evaluate(() => {
      const node = document.querySelector('.scrub-panel');
      const rect = node.getBoundingClientRect();
      return { hidden: node.hidden, left: rect.left, right: rect.right, width: window.innerWidth };
    });
    expect(panel.hidden).toBe(false);
    expect(panel.left).toBeGreaterThanOrEqual(-1);
    expect(panel.right).toBeLessThanOrEqual(panel.width + 1);
  });
});

test.describe('reduced motion', () => {
  test.use({ reducedMotion: 'reduce' });

  test('skips view transitions and result enter animations', async ({ page }) => {
    await page.goto('/console');
    await spyViewTransitions(page);
    await page.click('a[href="/explore"]');
    await expect(page.locator('.experiment').first()).toBeVisible();
    await page.waitForTimeout(250);
    expect(await page.evaluate(() => window._vtCount)).toBe(0);

    await page.goto('/console');
    await page.fill('#expr', '1+1');
    await expect(page.locator('[data-gw-key="scalar"]')).toHaveText('2');
    await expect(page.locator('.gw-result-enter')).toHaveCount(0);
  });
});
