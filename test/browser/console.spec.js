const { test, expect, waitForScrubValues } = require('./fixtures');

test.beforeEach(async ({ page }) => {
  await page.goto('/console');
});

test('keeps a living chart, clears stale marks and ignores stale resize listeners', async ({ page }) => {
  await page.fill('#expr', '1 2 3');
  await expect(page.locator('#chart canvas')).toBeVisible();
  await page.evaluate(() => { document.querySelector('#chart')._checkAlive = true; });

  await page.fill('#expr', '1 2 4');
  await expect.poll(() => page.locator('#chart-data').textContent()).toContain('[1,2,4]');
  await expect.poll(() => page.evaluate(() => document.querySelector('#chart')?._checkAlive)).toBe(true);

  await page.fill('#expr', '(1 2;3 4;5 6)');
  await expect.poll(() => page.locator('#chart-data').textContent()).toContain('"kind":"path"');
  await page.fill('#expr', '1 2 3');
  await expect.poll(() => page.locator('#chart-data').textContent()).toContain('"kind":"line"');
  await expect.poll(() => page.evaluate(() => {
    const inst = window.echarts && echarts.getInstanceByDom(document.querySelector('#chart'));
    const option = inst && inst.getOption();
    return option ? [option.series?.[0]?.type, option.series?.[0]?.markPoint?.data?.length || 0] : null;
  })).toEqual(['line', 0]);

  await page.fill('#expr', '42');
  await expect(page.locator('[data-gw-key="scalar"]')).toHaveText('42');
  await page.fill('#expr', '4 5');
  await expect.poll(() => page.locator('#chart-data').textContent()).toContain('[4,5]');
  await page.evaluate(() => window.dispatchEvent(new Event('resize')));
  await page.waitForTimeout(350);
  expect(await page.evaluate(() => {
    const inst = echarts.getInstanceByDom(document.querySelector('#chart'));
    return inst.getOption().series[0].data;
  })).toEqual([4, 5]);
});

test('explains every phrase in place and runs a textbook line in a scratch session', async ({ page }) => {
  await page.fill('#expr', '2*3+4');
  await expect(page.locator('[data-explain-math] mjx-container svg')).toHaveCount(1);
  await expect(page.locator('[data-explain-math] svg')).toBeVisible();
  await expect(page.locator('[data-explainer]')).toBeVisible();
  await page.locator('[data-explainer] > summary').click();
  await expect(page.locator('.explain-row')).toHaveCount(5);
  await page.locator('.explain-row').nth(1).click();
  await expect.poll(() => page.locator('.explain-source mark').textContent()).toBe('3+4');
  await expect(page.locator('.explain-row.explain-current')).toContainText('3+4');

  await page.fill('#expr', '1 2 4');
  await expect(page.locator('#chart canvas')).toBeVisible();
  const tip = await page.evaluate(() => {
    const inst = window.echarts && echarts.getInstanceByDom(document.querySelector('#chart'));
    const tooltip = inst && inst.getOption().tooltip;
    const opt = Array.isArray(tooltip) ? tooltip[0] : tooltip;
    return opt && opt.formatter ? opt.formatter({ name: '0', dataIndex: 0, value: 1 }) : null;
  });
  expect(tip).toContain('index 0');
  expect(tip).toContain('value 1');

  await page.goto('/textbook');
  await expect(page.locator('[data-textbook-example="0"]')).toContainText('Count to ten');
  await page.locator('[data-textbook-example="0"] button[type=submit]').click();
  await expect(page.locator('#textbook-result-0 [data-gw-result]')).toBeVisible();
  await expect(page.locator('#textbook-result-0 [data-explainer]')).toHaveAttribute('open', '');
  await expect(page.locator('#textbook-result-0 [data-explain-math] mjx-container svg')).toBeVisible();
  await expect(page.locator('#textbook-result-0')).toContainText('1 2 3 4 5 6 7 8 9 10');
});

test('scrubs repeated literals, keeps the panel open, and resets literals verbatim', async ({ page }) => {
  await page.fill('#expr', '0.5+0.5');
  await waitForScrubValues(page, ['0.5', '0.5']);
  const chip = page.locator('.scrub-widget').nth(1).locator('.scrub');
  const box = await chip.boundingBox();
  await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width / 2 + 40, box.y + box.height / 2, { steps: 4 });
  await page.mouse.up();
  await expect.poll(() => page.inputValue('#expr')).toMatch(/^0\.5\+[-0-9.]+$/);
  expect(await page.inputValue('#expr')).not.toBe('0.5+0.5');

  await page.fill('#expr', '2*3');
  await waitForScrubValues(page, ['2', '3']);
  await page.locator('.scrub-toggle').first().click();
  await expect(page.locator('.scrub-panel').first()).toBeVisible();
  await page.locator('.scrub-widget').first().locator('[data-scrub-range]').fill('5');
  await expect.poll(() => page.inputValue('#expr')).toMatch(/^5\*3/);
  await expect(page.locator('.scrub-widget.is-open')).toHaveCount(1);

  await page.fill('#expr', '0.0000000000001+1');
  await waitForScrubValues(page, ['0.0000000000001', '1']);
  await page.locator('.scrub-widget').first().locator('.scrub-toggle').click();
  await page.locator('.scrub-widget').first().locator('[data-scrub-nudge="1"]').click();
  await expect.poll(() => page.inputValue('#expr')).toMatch(/^0\.0000000000002\+1/);
  await page.locator('.scrub-widget').first().locator('[data-scrub-reset]').click();
  await expect.poll(() => page.inputValue('#expr')).toBe('0.0000000000001+1');
  await expect(page.locator('.scrub-value').first()).toHaveText('0.0000000000001');

  await page.fill('#expr', '1.0e30+1');
  await expect.poll(() => page.locator('.scrub-value').allTextContents()).toContain('1.0e30');
  await page.locator('.scrub-widget').first().locator('.scrub-toggle').click();
  await page.locator('.scrub-widget').first().locator('[data-scrub-nudge="1"]').click();
  await expect.poll(() => page.inputValue('#expr')).toMatch(/^1\.[0-9]+e\+?30\+1$/);
  await page.locator('.scrub-widget').first().locator('[data-scrub-reset]').click();
  await expect.poll(() => page.inputValue('#expr')).toBe('1.0e30+1');
});

test('htmx Run keeps the living chart and restores scrub focus', async ({ page }) => {
  await page.fill('#expr', '1 2 3');
  await expect(page.locator('#chart canvas')).toBeVisible();
  await page.evaluate(() => { document.querySelector('#chart')._runAlive = true; });
  await page.click('button.run-btn');
  await expect(page.locator('#history')).toContainText('1 2 3');
  await expect.poll(() => page.evaluate(() => document.querySelector('#chart')?._runAlive)).toBe(true);
  await expect(page.locator('#chart canvas')).toBeVisible();

  await page.fill('#expr', '2*3');
  await waitForScrubValues(page, ['2', '3']);
  await page.locator('.scrub-toggle').first().click();
  const number = page.locator('.scrub-widget').first().locator('[data-scrub-input]');
  await number.focus();
  await number.evaluate((el) => {
    el.value = '4';
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  });
  await expect(page.locator('#history')).toContainText('4*3');

  await page.fill('#expr', '2*3');
  await waitForScrubValues(page, ['2', '3']);
  await page.locator('.scrub-toggle').first().click();
  const number2 = page.locator('.scrub-widget').first().locator('[data-scrub-input]');
  await number2.focus();
  await number2.evaluate((el) => {
    el.value = '4.5';
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  });
  await expect.poll(() => page.inputValue('#expr')).toBe('4.5*3');
  await expect(page.locator('.scrub-value').first()).toHaveText('4.5');
  await expect(page.locator('#history')).toContainText('4.5*3');
  await expect.poll(() => page.evaluate(() => ({
    cls: document.activeElement?.className || '',
    inRow: Boolean(document.activeElement?.closest('.scrub-row')),
  }))).toEqual({ cls: expect.stringContaining('scrub-input'), inRow: true });
});

test('focus mode inerts the page and traps Tab in the HUD', async ({ page }) => {
  await page.fill('#expr', '1+1');
  await expect(page.locator('[data-gw-key="scalar"]')).toHaveText('2');
  await page.click('[data-result-focus]');
  expect(await page.evaluate(() => ({
    header: document.querySelector('header').inert,
    side: document.querySelector('.side-dock').inert,
    form: document.querySelector('.console-form').inert,
    skip: document.querySelector('.skip-link').inert,
  }))).toEqual({ header: true, side: true, form: true, skip: true });
  for (let i = 0; i < 6; i++) {
    await page.keyboard.press('Tab');
    expect(await page.evaluate(() => Boolean(document.activeElement?.closest('.result-hud')))).toBe(true);
  }
  await page.keyboard.press('Escape');
  expect(await page.evaluate(() => ({
    header: document.querySelector('header').inert,
    side: document.querySelector('.side-dock').inert,
    form: document.querySelector('.console-form').inert,
  }))).toEqual({ header: false, side: false, form: false });
});

test('cancels a pending preview when navigating away', async ({ page }) => {
  await page.goto('/guide');
  const initialPath = new URL(page.url()).pathname;
  let previews = 0;
  page.on('request', (request) => { if (request.url().includes('/guide/preview')) previews++; });
  const next = await page.evaluate(() => {
    const link = [...document.querySelectorAll('a[hx-target="#view"]')]
      .find((a) => a.getAttribute('href') && a.getAttribute('href') !== window.location.pathname + window.location.search);
    return link ? link.getAttribute('href') : null;
  });
  expect(next).not.toBeNull();
  await page.evaluate((href) => {
    const input = document.querySelector('#guide-expr');
    input.value = '1+1';
    input.dispatchEvent(new Event('input', { bubbles: true }));
    document.querySelector(`a[hx-target="#view"][href="${href}"]`).click();
  }, next);
  await expect.poll(() => new URL(page.url()).pathname).not.toBe(initialPath);
  await page.waitForTimeout(700);
  expect(previews).toBe(0);
});

test('history back clears a stale focus lock from another page', async ({ page }) => {
  await page.goto('/guide');
  await page.click('a[href="/console"]');
  await expect(page).toHaveURL(/\/console$/);
  await page.fill('#expr', '1+1');
  await expect(page.locator('[data-gw-key="scalar"]')).toHaveText('2');
  await page.click('[data-result-focus]');
  await expect.poll(() => page.evaluate(() => document.body.classList.contains('result-focus-open'))).toBe(true);
  await page.goBack();
  await expect(page).toHaveURL(/\/guide$/);
  const restored = await page.evaluate(() => ({
    locked: document.body.classList.contains('result-focus-open'),
    header: document.querySelector('header').inert,
    overflow: getComputedStyle(document.body).overflow,
  }));
  expect(restored.locked).toBe(false);
  expect(restored.header).toBe(false);
  expect(restored.overflow).not.toContain('hidden');
});

test('Escape cancels a scrub drag and reverts the expression', async ({ page }) => {
  await page.fill('#expr', '0.5+0.5');
  await waitForScrubValues(page, ['0.5', '0.5']);
  const chip = page.locator('.scrub-widget').first().locator('.scrub');
  const box = await chip.boundingBox();
  await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width / 2 + 80, box.y + box.height / 2, { steps: 4 });
  await expect.poll(() => page.inputValue('#expr')).not.toBe('0.5+0.5');
  await page.keyboard.press('Escape');
  await page.mouse.up();
  await expect.poll(() => page.inputValue('#expr')).toBe('0.5+0.5');
  await expect.poll(() => page.locator('.scrub-value').allTextContents()).toEqual(['0.5', '0.5']);
  await expect(page.locator('#history')).not.toContainText('0.5+0.5');
});

test('answers Guide previews as you type', async ({ page }) => {
  await page.goto('/guide');
  await page.fill('#guide-expr', '1+1');
  await expect(page.locator('#guide-result [data-gw-key="scalar"]')).toHaveText('2');
});
