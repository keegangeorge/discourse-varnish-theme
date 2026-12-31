// Guest workflow on an installed theme, with an optional member feed check.
const assert = require("node:assert/strict");
const { chromium } = require("playwright");
const { color_schemes: schemes } = require("../about.json");

async function selectLayout(page, icon) {
  const picker = page.locator(".sidebar-container > .vn-controls");
  await picker.hover({ position: { x: 24, y: 24 } });
  // Record animation starts at the layout change, even if the browser
  // finishes the transition before Playwright gets control back.
  const recorder = await page
    .locator("#main-outlet-wrapper")
    .evaluateHandle((grid) => {
      const moves = new Set();
      const observer = new MutationObserver(() => {
        for (const animation of grid.getAnimations()) {
          if (
            animation.effect
              .getKeyframes()
              .some((frame) => frame.gridTemplateColumns)
          ) {
            moves.add(animation);
          }
        }
      });
      observer.observe(document.body, { attributeFilter: ["class"] });
      return { moves, observer };
    });
  await picker.locator(`:is(button, a):has(.d-icon-${icon})`).click();
  await page.mouse.move(600, 20);
  const count = await recorder.evaluate(async ({ moves, observer }) => {
    observer.disconnect();
    // A cancelled animation has a new, unresolved `finished` promise.
    const active = [...moves].filter((move) => move.playState !== "idle");
    await Promise.allSettled(active.map((move) => move.finished));
    return moves.size;
  });
  await recorder.dispose();
  return count;
}

async function checkRowGlow(page) {
  const row = page
    .locator(
      "#list-area .topic-list-item:not(.bulk-selected, .highlighted, .selected, .deleted)"
    )
    .first();
  await row.scrollIntoViewIfNeeded();
  const widths = () =>
    row.evaluate((el) => [...el.cells].map((cell) => cell.offsetWidth));
  const before = await widths();
  await row.hover({ position: { x: 25, y: 18 } });
  await page.waitForFunction(() => {
    const el = document.querySelector("#list-area .topic-list-item:hover");
    return (
      el?.style.getPropertyValue("--vn-glow-x") &&
      getComputedStyle(el).backgroundImage.includes("radial-gradient")
    );
  });
  assert.deepEqual(await widths(), before, "Row glow changed column widths");
  await page.mouse.move(600, 20);
}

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
    await visible(".vn-feeds .category-breadcrumb__category-selector");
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
  const feeds = page.locator(".vn-feeds__links-trigger");
  const firstRow = page.locator(".vn-row").first();
  await firstRow.waitFor();
  const tags = page
    .locator(".vn-feeds :is(.tag-drop-header, .breadcrumb-tag-trigger)")
    .first();
  if (await tags.isVisible()) {
    const caret = tags.locator(".angle-icon, .d-select__caret");
    const closed = await caret.boundingBox();
    await tags.click();
    await page
      .locator(".tag-drop.is-expanded, .breadcrumb-tag-trigger.-expanded")
      .first()
      .waitFor();
    assert.deepEqual(
      await caret.boundingBox(),
      closed,
      "Opening Tags moved the caret"
    );
    await page.keyboard.press("Escape");
    await page
      .locator(".tag-drop.is-expanded, .breadcrumb-tag-trigger.-expanded")
      .first()
      .waitFor({ state: "hidden" });
    assert.deepEqual(
      await caret.boundingBox(),
      closed,
      "Closing Tags moved the caret"
    );
  }
  const rowTop = (await firstRow.boundingBox()).y;
  await feeds.hover();
  assert.equal(
    (await firstRow.boundingBox()).y,
    rowTop,
    "Hover moved the list"
  );
  await feeds.click();
  await visible(".vn-feed-menu .latest a.active");
  assert.equal(await page.locator(".vn-feed-menu .personalized").count(), 0);
  const hot = page.locator('.vn-feed-menu a[href$="/hot"]');
  if (await hot.count()) {
    const surface = () =>
      hot.evaluate((el) => getComputedStyle(el).backgroundColor);
    const idle = await surface();
    await hot.hover();
    assert.notEqual(await surface(), idle, "Feed choices need a hover state");
    await hot.click();
    await page.waitForURL(`${base}/hot`);
    await feeds.click();
    await visible('.vn-feed-menu a.active[href$="/hot"]');
    await assertFeeds();
    await page.locator('.vn-feed-menu a[href$="/latest"]').click();
    await page.waitForURL(`${base}/latest`);
    await feeds.click();
    await visible('.vn-feed-menu a.active[href$="/latest"]');
    console.log("Feed navigation and desktop geometry passed");
  }
  await page.keyboard.press("Escape");
  await page.locator(".vn-feed-menu").waitFor({ state: "hidden" });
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
  // A filter on the container prevents the inline palette from blurring
  // the links behind it. The sidebar backing must be its own layer.
  assert.equal(
    await rail.evaluate((el) => getComputedStyle(el).backdropFilter),
    "none"
  );
  assert.notEqual(
    await rail.evaluate(
      (el) => getComputedStyle(el, "::before").backgroundColor
    ),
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
  const settledWidth = () =>
    rail.evaluate(async (el) => {
      await Promise.all(
        el.getAnimations().map((animation) => animation.finished)
      );
      return el.offsetWidth;
    });
  // More is rendered outside the rail. Move to the far side and let the
  // collapse transition finish before checking the original click target.
  const more = rail.locator(".sidebar-more-section-trigger").first();
  if (await more.isVisible()) {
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
  const sidebarToggle = page.locator(".header-sidebar-toggle button");
  await sidebarToggle.click();
  await visible(".d-header .vn-controls");
  await sidebarToggle.click();
  await visible(".sidebar-container .vn-layout-icon .d-icon-table-columns");
  assert.equal(await page.locator(".vn-controls").count(), 1);
  await page.locator(".vn-controls button").first().focus();
  await page.keyboard.press("Tab");
  await visible(".vn-controls button:focus-visible");
  assert((await settledWidth()) > collapsed.width + 40);
  await page.keyboard.press("Shift+Tab");
  const exitFocus = page.locator(".vn-controls button:has(.d-icon-compress)");
  const feedUrl = page.url();
  assert.equal(await selectLayout(page, "expand"), 1);
  await visible("body.vn-focus #list-area .topic-list-item");
  await checkRowGlow(page);
  const firstCell = page.locator("#list-area .topic-list-item > td").first();
  assert(
    await firstCell.evaluate((cell) => {
      const avatar = cell.querySelector(".vn-starter .avatar");
      const row = cell.getBoundingClientRect();
      const icon = avatar?.getBoundingClientRect();
      return (
        parseFloat(getComputedStyle(cell).borderStartStartRadius) > 0 &&
        (!icon ||
          !icon.width ||
          (icon.left >= row.left && icon.right <= row.right))
      );
    }),
    "The main topic list keeps starter avatars inside rounded rows"
  );
  await visible(".vn-focus .navigation-container .vn-feeds__links-trigger");
  if (await page.locator("#navigation-bar .nav-item_categories").count()) {
    await feeds.click();
    await visible('.vn-feed-menu a[href$="/categories"]');
    await page.keyboard.press("Escape");
    await page.locator(".vn-feed-menu").waitFor({ state: "hidden" });
  }
  assert.equal(
    await page.locator("#navigation-bar .nav-item_latest:visible").count(),
    0
  );
  assert.equal(page.url(), feedUrl);
  assert.equal(
    await page.locator(".vn-browser, .vn-index, .topic-post").count(),
    0
  );
  assert.equal(await exitFocus.getAttribute("aria-pressed"), "true");
  const content = page.locator("#main-outlet");
  const frame = await content.boundingBox();
  await visible(".vn-layout-icon .d-icon-compress");
  assert.equal(await settledWidth(), Math.round(collapsed.width));
  const gutter = frame.x - (collapsed.x + collapsed.width);
  assert(gutter > 0, "Keep the rail divider clear of the Focus frame");
  await rail.hover();
  await page.waitForFunction(
    (width) =>
      document.querySelector(".sidebar-container").offsetWidth > width + 40,
    collapsed.width
  );
  assert.equal((await content.boundingBox()).x, frame.x);
  await selectLayout(page, "compress");
  await visible(".vn-welcome");
  assert.equal(page.url(), feedUrl);
  console.log("Focus opens the full feed in place with an overlay rail");

  await selectLayout(page, "list");
  await visible(".topic-list-item");
  await assertFeeds();
  await checkRowGlow(page);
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

  await selectLayout(page, "table-columns");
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
  await filter.hover();
  await page.waitForFunction(() => {
    const field = document.querySelector(".vn-search");
    return (
      field.style.getPropertyValue("--vn-glow-x") &&
      getComputedStyle(field).backgroundImage.includes("radial-gradient")
    );
  });
  const glow = () =>
    filter.evaluate((el) =>
      el.closest(".vn-search").style.getPropertyValue("--vn-glow-x")
    );
  const last = await glow();
  await page.mouse.move(600, 20);
  assert.equal(await glow(), last, "Leaving the filter moved its glow");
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
  const readingUrl = page.url();
  await selectLayout(page, "expand");
  await visible("body.vn-focus .sidebar-container");
  assert.equal(page.url(), readingUrl);
  await page.reload({ waitUntil: "domcontentloaded" });
  await visible("body.vn-focus .topic-post");
  await exitFocus.waitFor();
  await page.emulateMedia({ reducedMotion: "reduce" });
  assert.equal(await selectLayout(page, "table-columns"), 0);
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
  await selectLayout(page, "list");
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
  await selectLayout(page, "expand");
  await visible("body.vn-focus .sidebar-container");
  assert.equal(await page.locator(".vn-context").count(), 0);
  await page.setViewportSize({ width: 820, height: 900 });
  await page.locator("body.vn-focus").waitFor({ state: "detached" });
  await page.setViewportSize({ width: 1440, height: 900 });
  await selectLayout(page, "compress");
  await visible(".vn-context");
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
  // Narrow desktop uses the slide-in menu. Save the layout for later
  // without navigating, opening a topic, or trying to squeeze in a pane.
  await page.setViewportSize({ width: 740, height: 898 });
  await page.locator(".header-sidebar-toggle button.narrow-desktop").click();
  const drawer = page.locator(".hamburger-panel .sidebar-hamburger-dropdown");
  assert.equal(
    await drawer.locator(".sidebar__panel-switch-button").count(),
    0
  );
  const choices = drawer.locator(".vn-layout-preference button");
  await choices.first().waitFor();
  assert.equal(await choices.count(), 3);
  const links = drawer.locator(".sidebar-section-link:visible");
  if ((await links.count()) > 1) {
    assert(
      (await links.nth(1).boundingBox()).y >
        (await links.first().boundingBox()).y
    );
  }
  await drawer.locator("button:has(.d-icon-expand)").click();
  assert.equal(
    await page.locator(".vn-browser, .topic-post, .vn-focus").count(),
    0
  );
  await page.setViewportSize({ width: 1440, height: 900 });
  await visible("body.vn-focus .topic-list-item");
  await selectLayout(page, "list");
  await visible(".vn-index");
  console.log("Narrow desktop drawer and wide-screen layout preference passed");
  // Follow a public category from the sidebar, if the site has one.
  const categoryLink = page
    .locator('.sidebar-container a[href*="/c/"]')
    .first();
  if (await categoryLink.count()) {
    await selectLayout(page, "table-columns");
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
  const feed = page.locator('.vn-feed-menu a[href$="/personalized"]');
  const native = page.locator("#navigation-bar .nav-item_personalized:visible");
  await page.goto(`${base}/latest`, { waitUntil: "domcontentloaded" });
  const feeds = page.locator(".vn-feeds__links-trigger");
  await feeds.click();
  await feed.waitFor();
  assert.equal(await native.count(), 0);
  await feed.click();
  await page.waitForURL(`${base}/personalized`);
  await feeds.click();
  await page.locator(".vn-feed-menu .personalized.active").waitFor();
  await page.keyboard.press("Escape");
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
  await selectLayout(page, "list");
  await list.first().waitFor();
  if (await picker.count()) {
    const selected = picker.locator("label:has(input:checked)");
    assert.notEqual(
      await selected.evaluate((el) => getComputedStyle(el).backgroundColor),
      "rgba(0, 0, 0, 0)"
    );
  }
  await selectLayout(page, "table-columns");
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
  await feeds.click();
  await feed.waitFor();
  assert.equal(await feed.getAttribute("aria-current"), "page");
  await page.keyboard.press("Escape");
  assert.deepEqual((await ids(rows)).slice(0, ranked.length), ranked);
  await selectLayout(page, "list");
  await list.first().waitFor();
  if (await picker.count()) {
    assert.ok((await picker.boundingBox()).height >= 32);
  }
  await selectLayout(page, "table-columns");
  await rows.first().waitFor();
  assert.equal(await list.count(), 0);
  console.log("Personalized feed navigation, ranking and return passed");
}

async function openSort(page, canSelect) {
  await page.locator(".vn-sort-trigger").click();
  await page.locator(".vn-sort-option").first().waitFor();
  assert.equal(await page.locator(".vn-sort-menu .vn-bulk-toggle").count(), 0);
  assert.equal(
    await page.locator(".vn-feeds .vn-bulk-toggle").count(),
    canSelect ? 1 : 0
  );
}

async function startSelection(page) {
  await page.locator(".vn-feeds .vn-bulk-toggle").click();
}

async function checkBrowser(page, base, staff = false) {
  page.setDefaultTimeout(8000);
  await page.goto(`${base}/latest`, { waitUntil: "domcontentloaded" });
  const sort = async (column) => {
    await openSort(page, staff);
    await page.locator(`.vn-sort-option[data-order="${column}"]`).click();
  };
  await page.locator(".vn-row a.title").first().waitFor();
  await sort("posts");
  await page.waitForURL((url) => url.searchParams.get("order") === "posts");
  await sort("posts");
  await page.waitForURL((url) => url.searchParams.get("ascending") === "true");
  await sort("posters");
  await page.waitForURL((url) => url.searchParams.get("order") === "posters");
  await openSort(page, staff);
  await page
    .locator('.vn-sort-option[data-order="posters"][aria-pressed="true"]')
    .waitFor();
  await page.locator('.vn-sort-option[data-order="default"]').click();
  await page.waitForURL(`${base}/latest`);
  if (staff) {
    await page.keyboard.press("Shift+KeyB");
    await page.locator(".vn-select-done").waitFor();
    await page.keyboard.press("Shift+KeyB");
    await page.locator(".vn-select-done").waitFor({ state: "hidden" });
    // Exercise the real menu but never execute a moderation action.
    await startSelection(page);
    const checks = page.locator(".vn-row__check input");
    await checks.first().click();
    await checks.nth(2).click({ modifiers: ["Shift"] });
    assert.equal(await page.locator(".vn-row input:checked").count(), 3);
    const actions = page.locator(
      ".vn-selection .bulk-select-topics-dropdown-trigger"
    );
    const first = page.locator(".vn-row").first();
    const bounds = async () => [
      await actions.boundingBox(),
      await first.boundingBox(),
    ];
    const idle = await bounds();
    await actions.hover();
    assert.deepEqual(
      await bounds(),
      idle,
      "Hovering bulk actions moved the list"
    );
    await actions.click();
    await page.locator(".dropdown-menu .update-notifications").click();
    await page.locator(".d-modal .notification-level-radio").first().waitFor();
    await page.keyboard.press("Escape");
    await page.locator(".d-modal").waitFor({ state: "hidden" });
    await page.locator(".vn-clear").click();
    await page.locator(".vn-select-all").click();
    assert.equal(
      await page.locator(".vn-row input:checked").count(),
      await checks.count()
    );
    await page.locator(".vn-bulk-toggle").click();
  }
  await page.locator(".vn-row a.title").first().click();
  await page.locator(".vn-row[aria-current]").waitFor();
  assert.equal(await page.locator(".vn-browser button.bulk-select").count(), 0);
  const topic = await page
    .locator(".vn-row[aria-current] .title")
    .getAttribute("data-topic-id");
  const row = page
    .locator(".post-stream > .post--regular .post__row:has(> .post__body)")
    .first();
  await row.waitFor();
  const avatar = row.locator(".topic-avatar img.avatar").first();
  await avatar.scrollIntoViewIfNeeded();
  const bounds = () =>
    row.evaluate((el) => {
      const post = el.closest(".topic-post");
      return [
        el,
        el.querySelector(".topic-avatar"),
        el.querySelector(".post__body"),
        el.querySelector(".post-controls"),
        post.nextElementSibling,
      ]
        .filter(Boolean)
        .map((node) => {
          const { x, y, width, height } = node.getBoundingClientRect();
          return [x, y, width, height];
        });
    });
  const resting = await bounds();
  await avatar.hover();
  assert.deepEqual(
    await bounds(),
    resting,
    "Hover moved the post or its neighbor"
  );
  await page.mouse.move(600, 20);
  assert.deepEqual(
    await bounds(),
    resting,
    "Leaving the post moved the stream"
  );
  if (staff) {
    await avatar.click();
    const card = page.locator(".user-card .card-content");
    await card.waitFor();
    await card.hover();
    await page.waitForFunction(() => {
      const { style } = document.querySelector(".user-card");
      return ["--vn-glow-x", "--vn-glow-y"].every((name) =>
        style.getPropertyValue(name)
      );
    });
    const position = () =>
      card.evaluate((el) => {
        const { style } = el.closest(".user-card");
        return [
          style.getPropertyValue("--vn-glow-x"),
          style.getPropertyValue("--vn-glow-y"),
        ];
      });
    const lastPosition = await position();
    await page.mouse.move(1, 1);
    assert.deepEqual(
      await position(),
      lastPosition,
      "Leaving the card reset its glow"
    );
    await page.emulateMedia({ reducedMotion: "reduce" });
    await page.waitForFunction(() => {
      const { style } = document.querySelector(".user-card");
      return (
        !style.getPropertyValue("--vn-glow-x") &&
        !style.getPropertyValue("--vn-glow-y")
      );
    });
    await page.keyboard.press("Escape");
    await card.waitFor({ state: "hidden" });
    await page.emulateMedia({ reducedMotion: "no-preference" });
  }
  await sort("created");
  await page.locator('.vn-back[href*="order=created"]').waitFor();
  assert.ok(new URL(page.url()).pathname.split("/").includes(topic));
  console.log(
    `Split list sorting and ${staff ? "bulk selection" : "guest permissions"} passed`
  );
}

// Optional: use a test member with new replies. Intercept the
// bulk action so the test never dismisses the member's actual feed.
async function checkNew(page, base) {
  page.setDefaultTimeout(8000);
  const requests = [];
  // Keep the unread fixture available for repeated runs.
  await page.route("**/topics/timings*", (route) =>
    route.fulfill({ json: {} })
  );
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

  // Simulate finishing a topic in a second tab, without marking that
  // topic read on the server. Returning from Focus must not resurrect it.
  await page.mouse.move(720, 400);
  const retiredId = await page
    .locator(".vn-row a.title")
    .first()
    .evaluate((link) => {
      const tracking = window.Discourse.__container__.lookup(
        "service:topic-tracking-state"
      );
      const id = Number(link.dataset.topicId);
      tracking.updateSeen(id, tracking.findState(id).highest_post_number);
      return id;
    });
  const retired = page.locator(`.vn-row a.title[data-topic-id="${retiredId}"]`);
  await retired.waitFor({ state: "detached" });
  await selectLayout(page, "expand");
  await selectLayout(page, "compress");
  await page.locator(".vn-browser[data-new-feed]").waitFor();
  assert.equal(await retired.count(), 0);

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
  await page.locator(".vn-feeds__links-trigger").click();
  await page.locator(".vn-feed-menu").waitFor();
  assert.equal(await page.locator(".vn-feed-menu .new").count(), 0);
  await page.keyboard.press("Escape");
  assert.equal(await page.locator(".dismiss-container-top:visible").count(), 0);
  const search = page.locator(".vn-search input");
  await search.fill("filter");
  await dismiss.waitFor({ state: "hidden" });
  assert.equal(await page.locator(".dismiss-container-top:visible").count(), 0);
  await search.fill("");
  await page.locator(".vn-row a.title").first().click();
  await page.locator(".vn-row[aria-current]").waitFor();
  // The retained list URL gains a sort key after the subset. Returning to
  // discovery can reorder those parameters and redirect the transition.
  await openSort(page, true);
  await page.locator('.vn-sort-option[data-order="created"]').click();
  await page.locator('.vn-back[href*="order=created"]').waitFor();
  const selectedId = await page
    .locator(".vn-row a.title")
    .first()
    .getAttribute("data-topic-id");
  await startSelection(page);
  await page.locator(".vn-row__check input").first().click();
  await page.locator(".vn-dismiss .d-combo-button-menu").click();
  const action = page.locator(".dismiss-new-stop-tracking");
  await action.waitFor();
  await Promise.all([
    page.waitForResponse("**/topics/reset-new*"),
    action.click(),
  ]);
  assert.equal(requests.length, 1);
  assert.equal(requests[0]["topic_ids[]"], selectedId);
  assert.equal(requests[0].dismiss_posts, "true");
  assert.equal(requests[0].untrack, "true");
  assert.equal(requests[0].dismiss_topics, undefined);
  console.log("New sidebar dismissal and retained reply scope passed");
}

// Optional: a test member with Chat in a separate sidebar panel.
async function checkChat(page, base) {
  await page.goto(`${base}/latest`, { waitUntil: "domcontentloaded" });
  const toggle = page.locator(".header-sidebar-toggle button");
  const drawer = page.locator(".hamburger-panel .menu-panel");
  await toggle.click();
  await drawer
    .locator('.sidebar__panel-switch-button[data-key="chat"]')
    .click();
  await page.waitForURL(`${base}/chat/**`);
  if (!(await drawer.isVisible())) {
    await toggle.click();
  }
  await drawer
    .locator('.sidebar__panel-switch-button[data-key="main"]')
    .click();
  await page.waitForURL(`${base}/latest`);
  console.log("Narrow desktop Chat and Forum switches passed");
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
      reducedMotion: "no-preference",
      serviceWorkers: "block",
      ignoreHTTPSErrors: process.env.VARNISH_LOCAL_TLS === "1",
    };
    const base = process.env.VARNISH_URL.replace(/\/$/, "");
    await check(await browser.newPage(options), base);
    const guest = await browser.newPage(options);
    await checkBrowser(guest, base);
    await guest.close();
    if (process.env.VARNISH_STAFF_STATE) {
      const staff = await browser.newPage({
        ...options,
        storageState: process.env.VARNISH_STAFF_STATE,
      });
      await checkBrowser(staff, base, true);
      await staff.close();
    }
    if (process.env.VARNISH_CHAT_STATE) {
      const member = await browser.newPage({
        ...options,
        viewport: { width: 740, height: 898 },
        storageState: process.env.VARNISH_CHAT_STATE,
      });
      await checkChat(member, base);
    }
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
