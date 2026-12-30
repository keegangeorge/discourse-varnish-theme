// Guest workflow on an installed theme, with an optional member feed check.
const assert = require("node:assert/strict");
const { chromium } = require("playwright");
const { color_schemes: schemes } = require("../about.json");

async function check(page, base) {
  const errors = [];
  page.setDefaultTimeout(8000);
  page.on("pageerror", (error) => errors.push(error.message));
  const visible = (selector) => page.locator(selector).first().waitFor();
  const accent = async (name) => {
    await page.waitForFunction(
      (hex) =>
        getComputedStyle(document.body)
          .getPropertyValue("--tertiary")
          .trim()
          .toLowerCase() === `#${hex}`,
      schemes[name].tertiary
    );
  };
  await page.goto(`${base}/latest`, { waitUntil: "domcontentloaded" });
  await visible(".vn-welcome #welcome-banner-search-input");
  assert.equal(await page.locator(".vn-browser").count(), 1);
  const geometry = () =>
    page.evaluate(() =>
      [
        ".header-sidebar-toggle",
        ".sidebar-wrapper",
        ".vn-browser, .vn-index",
        "#main-outlet",
      ].map((selector) =>
        Math.round(
          document.querySelector(selector).getBoundingClientRect().left
        )
      )
    );
  const positions = await geometry();
  const assertFeeds = async () => {
    await visible(".vn-feeds .category-breadcrumb");
    assert.equal(
      await page.locator("#main-outlet .category-breadcrumb:visible").count(),
      0
    );
    assert.equal(
      await page
        .locator("#reply-control.closed")
        .evaluate((el) => el.offsetHeight),
      0
    );
    // Core renders either a plain list or a horizontal overflow scroller.
    assert.equal(
      await page.locator("#navigation-bar .nav-item_latest:visible").count(),
      0
    );
    const current = await geometry();
    assert.deepEqual(current.slice(0, 3), positions.slice(0, 3));
    if (await page.locator(".vn-index").count()) {
      assert(current[3] < positions[3], "Browse is narrower than Topics");
    } else {
      assert.equal(current[3], positions[3]);
    }
  };
  await assertFeeds();
  assert.equal(await page.locator(".vn-feeds .personalized").count(), 0);
  const hot = page.locator('.vn-feeds__links a[href$="/hot"]');
  if (await hot.count()) {
    await hot.click();
    await page.waitForURL(`${base}/hot`);
    await visible('.vn-feeds__links a.active[href$="/hot"]');
    await assertFeeds();
    await page.locator('.vn-feeds__links a[href$="/latest"]').click();
    await page.waitForURL(`${base}/latest`);
    await visible('.vn-feeds__links a.active[href$="/latest"]');
    console.log("Feed navigation and desktop geometry passed");
  }
  const rail = page.locator(".sidebar-wrapper .sidebar-container");
  const toggle = await page
    .locator(".header-sidebar-toggle button")
    .boundingBox();
  const collapsed = await rail.boundingBox();
  assert(
    Math.abs(toggle.x + toggle.width / 2 - collapsed.x - collapsed.width / 2) <
      2
  );
  // Guests have no unread state. Exercise both forms of core's markup
  // without changing any account's tracking preferences.
  const link = rail.locator("a.sidebar-section-link").first();
  const marker = () =>
    link.evaluate(
      (el) =>
        getComputedStyle(
          el.querySelector(".sidebar-section-link-prefix"),
          "::after"
        ).content
    );
  assert.equal(await marker(), "none");
  await link.evaluate((el) => {
    const suffix = document.createElement("span");
    suffix.className = "sidebar-section-link-suffix icon unread";
    el.append(suffix);
  });
  assert.notEqual(await marker(), "none");
  await link.evaluate((el) => {
    const badge = el.lastElementChild;
    badge.className = "sidebar-section-link-content-badge";
    badge.textContent = "3";
  });
  assert.notEqual(await marker(), "none");
  const heading = rail.locator(".sidebar-section-header-wrapper").first();
  if (await heading.count()) {
    assert.equal(
      await heading.evaluate((el) => getComputedStyle(el).pointerEvents),
      "none"
    );
  }
  const footer = rail.locator(".sidebar-footer-actions-button");
  if ((await footer.count()) > 1) {
    await rail.locator(".varnish-palette-trigger").focus();
    await page.keyboard.press("Tab");
    assert.equal(
      await rail
        .locator(
          ".sidebar-footer-actions :focus-visible:not(.varnish-palette-trigger)"
        )
        .count(),
      1
    );
  }
  await rail.hover();
  await page.waitForFunction(
    (width) =>
      document.querySelector(".sidebar-container").offsetWidth > width + 40,
    collapsed.width
  );
  assert.notEqual(
    await rail.evaluate((el) => getComputedStyle(el).backgroundColor),
    "rgba(0, 0, 0, 0)"
  );
  assert.equal(await marker(), "none");
  await link
    .locator(".sidebar-section-link-content-badge")
    .evaluate((el) => el.remove());
  if (await heading.count()) {
    await heading.evaluate(async (el) => {
      await Promise.all(
        el.getAnimations().map((animation) => animation.finished)
      );
    });
    assert.equal(
      await heading.evaluate((el) => getComputedStyle(el).pointerEvents),
      "auto"
    );
  }
  // More is rendered outside the rail. Move to the far side and let the
  // collapse transition finish before checking the original click target.
  const more = rail.locator(".sidebar-more-section-trigger").first();
  if (await more.isVisible()) {
    const settledWidth = () =>
      rail.evaluate(async (el) => {
        await Promise.all(
          el.getAnimations().map((animation) => animation.finished)
        );
        return el.offsetWidth;
      });
    const expanded = await settledWidth();
    await more.click();
    const menu = page.locator(".sidebar-more-section-content").first();
    await menu.waitFor();
    const bounds = await menu.boundingBox();
    await page.mouse.move(bounds.x + bounds.width - 20, bounds.y + 24);
    assert.equal(await settledWidth(), expanded);
    assert(await menu.evaluate((el) => el.matches(":hover")));
    await page.keyboard.press("Escape");
    await menu.waitFor({ state: "hidden" });
    console.log("Sidebar More menu stayed under the pointer");
  }
  await page.locator(".vn-controls button:has(.d-icon-list)").click();
  await visible(".topic-list-item");
  await assertFeeds();
  const divider = page.locator(".vn-index .vn-resizer");
  const browseWidth = (await geometry())[3];
  const bounds = await divider.boundingBox();
  const edge = bounds.x + bounds.width / 2;
  await page.mouse.move(edge, bounds.y + 100);
  await page.mouse.down();
  await page.mouse.move(edge + 24, bounds.y + 100, { steps: 4 });
  await page.mouse.up();
  assert.equal((await geometry())[3], browseWidth + 24);
  await divider.press("ArrowLeft");
  assert.equal((await geometry())[3], browseWidth + 16);
  const pairs = Object.keys(schemes).filter((name) => !name.endsWith(" Dark"));
  for (const name of pairs) {
    console.log(name);
    await page.locator(".varnish-palette-trigger").click();
    await visible(".varnish-palette__choice");
    assert.equal(
      await page.locator(".varnish-palette__choice").count(),
      pairs.length
    );
    await page
      .locator(".varnish-palette__choice")
      .filter({ hasText: name })
      .click();
    await page.locator(".varnish-palette").waitFor({ state: "detached" });
    await accent(name + " Dark");
    await page.emulateMedia({ colorScheme: "light" });
    await accent(name);
    await page.emulateMedia({ colorScheme: "dark" });
    await accent(name + " Dark");
  }
  await page.reload({ waitUntil: "domcontentloaded" });
  await visible(".topic-list-item");
  await accent(pairs.at(-1) + " Dark");
  assert.equal((await geometry())[3], browseWidth + 16);
  await divider.dblclick();
  assert.equal((await geometry())[3], browseWidth);
  console.log("Browse drag, keyboard, persistence and reset passed");
  console.log(`${pairs.length} palette pairs and reload passed`);

  await page.locator(".vn-controls button:has(.d-icon-table-columns)").click();
  await visible(".vn-welcome #welcome-banner-search-input");
  const browserPane = await page.locator(".vn-browser").elementHandle();
  assert.equal(await page.locator(".welcome-banner").count(), 1);
  assert.equal(
    await page.locator(".vn-row[aria-current], .topic-post").count(),
    0
  );
  await page.locator(".vn-row .title").first().click();
  await visible(".vn-row[aria-current]");
  assert.equal(await page.locator(".vn-dock").count(), 0);
  const filter = page.locator(".vn-search input");
  await filter.fill("varnish-no-match-9730201");
  await visible(".vn-browser__rows p");
  assert.equal(await page.locator(".vn-row").count(), 0);
  await filter.clear();
  const previousTopic = page.url();
  await page.locator(".vn-row:not([aria-current]) .title").first().click();
  await page.waitForURL((url) => url.href !== previousTopic);
  await visible(".vn-row[aria-current]");
  assert(await browserPane.evaluate((el) => el.isConnected));
  await page.locator(".vn-details-trigger").click();
  await visible(".vn-details");
  await page.keyboard.press("Escape");
  await page.locator(".vn-controls button:has(.d-icon-expand)").click();
  await visible("body.vn-focus");
  await page.reload({ waitUntil: "domcontentloaded" });
  await visible("body.vn-focus");
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.locator(".vn-controls button:has(.d-icon-table-columns)").click();
  await visible(".vn-browser");
  assert.equal(
    await page
      .locator(".vn-browser")
      .evaluate((el) => getComputedStyle(el).animationName),
    "none"
  );
  await page.setViewportSize({ width: 820, height: 900 });
  await page.locator(".vn-browser").waitFor({ state: "detached" });
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.locator(".vn-controls a").click();
  await page.waitForURL(`${base}/latest`);
  await visible(".topic-list-item");
  assert.equal(
    new URL(page.url()).pathname,
    new URL(`${base}/latest`).pathname
  );
  // Community pages have their own navigation, not a copy of the feed.
  await page.goto(`${base}/about`, { waitUntil: "domcontentloaded" });
  await visible('.vn-context a[aria-current="page"][href$="/about"]');
  assert.equal(await page.locator(".vn-index, .vn-browser").count(), 0);
  const toggleContext = page.locator(".vn-context__toggle");
  const openWidth = (await page.locator("#main-outlet").boundingBox()).width;
  await toggleContext.click();
  await visible("body.vn-context-closed");
  assert((await page.locator("#main-outlet").boundingBox()).width > openWidth);
  await toggleContext.click();
  await visible(".vn-context__scroll");
  await page.setViewportSize({ width: 820, height: 900 });
  await page.locator(".vn-context").waitFor({ state: "detached" });
  await page.setViewportSize({ width: 1440, height: 900 });
  await visible(".vn-context__scroll");
  assert.equal(
    await page.locator(".vn-context a[href*='/preferences']").count(),
    0
  );
  console.log("Community navigation, collapse and responsive return passed");
  await page.goto(`${base}/latest`, { waitUntil: "domcontentloaded" });
  await visible(".vn-index");
  await visible(".topic-list-item");
  // Follow a public category from the sidebar, if the site has one.
  const categoryLink = page
    .locator('.sidebar-container a[href*="/c/"]')
    .first();
  if (await categoryLink.count()) {
    await page
      .locator(".vn-controls button:has(.d-icon-table-columns)")
      .click();
    await visible(".vn-welcome");
    await rail.hover();
    await categoryLink.click();
    await page.locator(".vn-welcome").hover();
    await visible(".vn-welcome__category");
    assert.equal(
      await page.locator(".topic-post, .vn-row[aria-current]").count(),
      0
    );
    const title = page.locator(".vn-row .title").first();
    if (await title.count()) {
      const origin = new URL(page.url()).pathname;
      await title.click();
      await visible(".vn-row[aria-current]");
      assert.equal(
        new URL(await page.locator(".vn-controls a").getAttribute("href"), base)
          .pathname,
        origin
      );
    }
    console.log("Category landing and origin passed");
  }
  assert.deepEqual(errors, []);
  console.log(
    "Split, filter, topic change, focus, reduced motion, resize and return passed"
  );
}

// Optional: a test member with For you enabled and a non-empty feed. Opening
// a topic marks it read, but this never submits feedback or changes methods.
async function checkPersonalized(page, base) {
  page.setDefaultTimeout(8000);
  const feed = page.locator('.vn-feeds__links a[href$="/personalized"]');
  const native = page.locator("#navigation-bar .nav-item_personalized:visible");
  await page.goto(`${base}/latest`, { waitUntil: "domcontentloaded" });
  await feed.waitFor();
  assert.equal(await native.count(), 0);
  await feed.click();
  await page.locator(".vn-browser .personalized.active").waitFor();
  assert.equal(await native.count(), 0);
  const list = page.locator(".personalized-feed-list a.title");
  const rows = page.locator(".vn-row a.title");
  await rows.first().waitFor();
  assert.equal(await list.count(), 0);
  const picker = page.locator(".personalized-feed-method");
  if (await picker.count()) {
    assert.equal(await picker.isVisible(), false);
    await page.locator('.vn-feed-methods [aria-pressed="true"]').waitFor();
  }
  // Switching layouts on the same route reveals a previously hidden picker.
  await page
    .locator(".vn-browser__heading .vn-controls button:first-child")
    .click();
  await list.first().waitFor();
  if (await picker.count()) {
    const selected = picker.locator("label:has(input:checked)");
    assert.notEqual(
      await selected.evaluate((el) => getComputedStyle(el).backgroundColor),
      "rgba(0, 0, 0, 0)"
    );
  }
  await page.locator('.vn-controls button[aria-pressed="false"]').click();
  const options = page.locator(".vn-row .personalized-feed-options").first();
  await options.click();
  await page.locator(".personalized-feed-menu").waitFor();
  await page.keyboard.press("Escape");
  const ids = (links) =>
    links.evaluateAll((nodes) => nodes.map((node) => node.dataset.topicId));
  const ranked = await ids(rows);
  assert.ok(ranked.every(Boolean));
  // The native menu only mounts on the feed. Retained rows must still
  // record an open when moving directly from one recommendation to another.
  for (const id of ranked.slice(0, 2)) {
    const opened = page.waitForRequest(
      (request) =>
        request.url().endsWith("/personalized-feed/events") &&
        request
          .postDataJSON()
          ?.events?.some(
            (event) => event.kind === "opened" && String(event.topic_id) === id
          )
    );
    await page.locator(`.vn-row a.title[data-topic-id="${id}"]`).click();
    await opened;
    await page
      .locator(`.vn-row[aria-current] a.title[data-topic-id="${id}"]`)
      .waitFor();
  }
  assert.equal(await feed.getAttribute("aria-current"), "page");
  assert.deepEqual((await ids(rows)).slice(0, ranked.length), ranked);
  await page.locator('.vn-controls a[href$="/personalized"]').click();
  await list.first().waitFor();
  if (await picker.count()) {
    assert.ok((await picker.boundingBox()).height >= 32);
  }
  await page.locator('.vn-controls button[aria-pressed="false"]').click();
  await rows.first().waitFor();
  assert.equal(await list.count(), 0);
  console.log("Personalized feed navigation, ranking and return passed");
}

// Optional: use a test member with at least two new replies. Intercept the
// bulk action so the test never dismisses the member's actual feed.
async function checkNew(page, base) {
  page.setDefaultTimeout(8000);
  const requests = [];
  await page.route("**/topics/reset-new*", async (route) => {
    requests.push(route.request().postDataJSON());
    await route.fulfill({ json: { topic_ids: [] } });
  });
  await page.goto(`${base}/new?subset=replies`, {
    waitUntil: "domcontentloaded",
  });
  const dismiss = page.locator(".vn-dismiss .d-combo-button-button");
  await dismiss.waitFor();
  assert.equal(await page.locator(".dismiss-container-top:visible").count(), 0);

  // Simulate a site without New in top_menu in this browser only. Rebuild
  // the navigation on the next route so its cached items see the change.
  await page.goto(`${base}/latest`, { waitUntil: "domcontentloaded" });
  await page.locator(".vn-browser .vn-feeds").waitFor();
  await page.evaluate(async () => {
    const container = window.Discourse.__container__;
    container.lookup("service:site-settings").top_menu =
      "latest|hot|categories";
    try {
      await container.lookup("service:router").transitionTo("discovery.new", {
        queryParams: { subset: "replies" },
      });
    } catch (error) {
      // Discovery can replace the initial transition. Verify the final URL below.
      if (error.name !== "TransitionAborted") {
        throw error;
      }
    }
  });
  await page.waitForURL(`${base}/new?subset=replies`);
  await dismiss.waitFor();
  assert.equal(await page.locator(".vn-feeds .new").count(), 0);
  assert.equal(await page.locator(".dismiss-container-top:visible").count(), 0);
  const search = page.locator(".vn-search input");
  await search.fill("filter");
  await dismiss.waitFor({ state: "hidden" });
  assert.equal(await page.locator(".dismiss-container-top:visible").count(), 0);
  await search.fill("");
  await page.locator(".vn-row a.title").first().click();
  await page.locator(".vn-row[aria-current]").waitFor();
  await page.locator(".vn-dismiss .d-combo-button-menu").click();
  const action = page.locator(".dismiss-new-stop-tracking");
  await action.waitFor();
  await Promise.all([
    page.waitForResponse("**/topics/reset-new*"),
    action.click(),
  ]);
  assert.equal(requests.length, 1);
  assert.equal(requests[0].dismiss_posts, "true");
  assert.equal(requests[0].untrack, "true");
  assert.equal(requests[0].dismiss_topics, undefined);
  console.log("New sidebar dismissal and retained reply scope passed");
}

async function run() {
  assert(process.env.VARNISH_URL, "Set VARNISH_URL to the forum root");
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM_PATH,
  });
  try {
    const options = {
      viewport: { width: 1440, height: 900 },
      colorScheme: "dark",
      serviceWorkers: "block",
      ignoreHTTPSErrors: process.env.VARNISH_LOCAL_TLS === "1",
    };
    const base = process.env.VARNISH_URL.replace(/\/$/, "");
    await check(await browser.newPage(options), base);
    if (process.env.VARNISH_NEW_STATE) {
      const member = await browser.newPage({
        ...options,
        storageState: process.env.VARNISH_NEW_STATE,
      });
      await checkNew(member, base);
    }
    if (process.env.VARNISH_FEED_STATE) {
      const member = await browser.newPage({
        ...options,
        storageState: process.env.VARNISH_FEED_STATE,
      });
      await checkPersonalized(member, base);
    }
  } finally {
    await browser.close();
  }
}
run().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
