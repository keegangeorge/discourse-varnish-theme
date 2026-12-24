// Read-only mobile regression pass on an installed theme. No known users,
// admin credentials, board fixtures or fixed topic IDs required.
const assert = require("node:assert/strict");
const { chromium } = require("playwright");
const base = process.env.VARNISH_URL?.replace(/\/$/, "");

async function check(browser, colorScheme) {
  const page = await browser.newPage({
    isMobile: true,
    hasTouch: true,
    colorScheme,
    serviceWorkers: "block",
    ignoreHTTPSErrors: process.env.VARNISH_LOCAL_TLS === "1",
    userAgent:
      "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1",
    viewport: { width: 393, height: 852 },
  });
  page.setDefaultTimeout(9000);
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  async function visit(path) {
    const response = await page.goto(base + path, {
      waitUntil: "domcontentloaded",
    });
    assert.ok(response.ok(), path);
    await page.locator(".mobile-view .d-header").first().waitFor();
    await page.evaluate(() => document.fonts.ready);
  }
  async function checkWidth(path) {
    for (const width of [320, 393, 430]) {
      await page.setViewportSize({ width, height: 812 });
      await page.evaluate(
        () =>
          new Promise((resolve) =>
            requestAnimationFrame(() => requestAnimationFrame(() => resolve()))
          )
      );
      const spill = await page.evaluate(
        () => document.documentElement.scrollWidth - innerWidth
      );
      assert.equal(spill, 0, `${path} at ${width}px: ${spill}px overflow`);
      assert.equal(
        await page
          .locator(".vn-context,.vn-browser,.vn-index,.vn-rail-slot")
          .count(),
        0
      );
    }
  }
  await visit("/latest");
  const topic = page.locator(".topic-list-item a.title").first();
  await topic.waitFor();
  await checkWidth("/latest");
  await topic.tap();
  await page.locator(".topic-post .cooked").first().waitFor();
  await checkWidth("topic");
  for (const path of ["/top", "/categories", "/about", "/filter", "/search"]) {
    await visit(path);
    await checkWidth(path);
    if (path === "/top") {
      const trigger = page.locator(
        "#navigation-bar .list-control-toggle-link-trigger"
      );
      if (await trigger.count()) {
        assert((await trigger.boundingBox()).height >= 40);
        await trigger.tap();
        await page.locator(".nav-item_top").first().waitFor();
      }
    }
  }
  assert.deepEqual(errors, []);
  await page.close();
  console.log(`${colorScheme}: guest mobile navigation and widths passed`);
}

(async () => {
  assert(base, "Set VARNISH_URL to the forum root");
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM_PATH,
  });
  try {
    for (const mode of ["dark", "light"]) {
      await check(browser, mode);
    }
  } finally {
    await browser.close();
  }
})().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
