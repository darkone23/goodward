const { test: base, expect } = require('@playwright/test');

// Fail any test that leaves a page error or console error behind.
const test = base.extend({
  errors: [
    async ({ page }, use) => {
      const errors = [];
      page.on('pageerror', (error) => errors.push('pageerror: ' + error.message));
      page.on('console', (message) => {
        if (message.type() === 'error') errors.push('console: ' + message.text());
      });
      await use(errors);
      expect(errors, 'browser errors').toEqual([]);
    },
    { auto: true },
  ],
});

async function waitForScrubValues(page, values) {
  await expect
    .poll(() => page.locator('.scrub-value').allTextContents())
    .toEqual(values);
}

async function spyViewTransitions(page) {
  return page.evaluate(() => {
    window._vtCount = 0;
    const original = document.startViewTransition && document.startViewTransition.bind(document);
    document.startViewTransition = (callback) => {
      window._vtCount++;
      if (original) return original(callback);
      callback();
      return { finished: Promise.resolve(), ready: Promise.resolve(), updateCallbackDone: Promise.resolve() };
    };
    return true;
  });
}

module.exports = { test, expect, waitForScrubValues, spyViewTransitions };
