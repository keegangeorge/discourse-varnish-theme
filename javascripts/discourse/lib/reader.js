import { cached, tracked } from "@glimmer/tracking";
import { registerDestructor } from "@ember/destroyable";
import { action } from "@ember/object";
import { trackedMap } from "@ember/reactive/collections";
import { schedule } from "@ember/runloop";
import { settings } from "virtual:theme";
import getURL from "discourse/lib/get-url";
import KeyValueStore from "discourse/lib/key-value-store";
import TrackedMediaQuery from "discourse/lib/tracked-media-query";
import Category from "discourse/models/category";
import CategoryList from "discourse/models/category-list";

// These are the sort choices Varnish provides, not the set of allowed feeds.
export const BROWSER_ORDERS = [
  "default",
  "activity",
  "created",
  "posts",
  "views",
  "likes",
  "op_likes",
  "posters",
  "category",
];

export function supportsBrowserSort(list) {
  // A retained feed refreshed by the store skips the discovery route,
  // which normally copies the request params into listParams.
  return (
    (!list.params?.order || BROWSER_ORDERS.includes(list.params.order)) &&
    Object.keys(list.listParams ?? list.params ?? {}).every((key) =>
      ["period", "subset", "filter", "order", "ascending"].includes(key)
    )
  );
}

// One instance per Discourse app. Keep the current topic list in memory.
export default class Reader {
  @tracked mode;
  @tracked feedNavigation;
  @tracked sourceCategory;
  @tracked sourceTag;
  @tracked sourceNoSubcategories;
  @tracked sourceUrl = getURL("/latest");
  @tracked list;
  @tracked loading = false;
  @tracked failed = false;
  @tracked query = "";
  @tracked directoryLoaded = false;
  preferences = new KeyValueStore("varnish_");
  wide = new TrackedMediaQuery("(min-width: 68rem)");
  #generation = 0;
  #lastTopicId;
  #cancelLayout;
  #requestedCategories = false;
  #retryList;

  constructor(api) {
    this.mode =
      this.preferences.get("layout") ||
      (settings.split_by_default ? "split" : "focus");
    this.application = api.container.lookup("controller:application");
    this.router = api.container.lookup("service:router");
    this.store = api.container.lookup("service:store");
    this.sidebar = api.container.lookup("service:sidebar-state");
    this.siteSettings = api.container.lookup("service:site-settings");
    this.user = api.getCurrentUser();
    this.site = api.container.lookup("service:site");
    this.discovery = api.container.lookup("service:discovery");
    registerDestructor(this.router, () => this.wide.teardown());
    // Reuse the navigation models core built for the feed. Running plugin
    // initializers a second time can trigger duplicate count requests.
    api.registerValueTransformer("navigation-items", ({ value, context }) => {
      if (!this.site.mobileView) {
        schedule("afterRender", () => {
          this.feedNavigation = {
            category: context.category,
            tag: context.tag,
            items: value,
          };
        });
      }
      return value;
    });
    // Preserve the exact discovery list (category, tag, filters and pagination),
    // rather than reconstructing it from a URL or fetching it a second time.
    api.onPageChange(() => {
      const id = this.topic?.id;
      if (
        id &&
        id !== this.#lastTopicId &&
        this.mode === "split" &&
        this.wide.matches
      ) {
        schedule("afterRender", this, this.revealTopic);
      }
      this.#lastTopicId = id;
      const source = this.currentTopicList;
      if (source && this.list !== source) {
        this.#generation++;
        this.list = source;
        this.sourceCategory = this.discovery.category;
        this.sourceTag = this.discovery.tag;
        this.sourceNoSubcategories =
          this.router.currentRoute.attributes?.noSubcategories;
        this.sourceUrl = getURL(this.router.currentURL);
        this.query = "";
        this.loading = this.failed = false;
        this.#retryList = undefined;
      }
    });
  }

  get desktop() {
    return this.wide.matches && !this.site.mobileView;
  }

  // Keep core's requested panel (including forced admin panels). Only
  // separate a combined Chat sidebar while the full-page chat route is open.
  get chatRoute() {
    return this.router.currentRoute?.find((route) => route.name === "chat");
  }

  get panelLayout() {
    return this.desktop && this.user && !this.sidebar.showMainPanel;
  }

  // For you is a standalone route. Its model is the ranked TopicList itself,
  // not a discovery model.
  get currentTopicList() {
    return (
      this.onRoute("personalized")?.attributes ??
      this.discovery.currentTopicList
    );
  }

  // Browse filters forum lists, not arbitrary plugin or utility pages.
  get showDirectory() {
    return Boolean(
      this.topic ||
      this.router.currentRoute?.find((route) =>
        ["discovery", "tag", "tags", "personalized"].includes(route.name)
      )
    );
  }

  get standalone() {
    return (
      this.desktop &&
      this.sidebar.showMainPanel &&
      !this.sidebar.sidebarHidden &&
      !this.showHome &&
      !(this.available && this.mode === "split") &&
      !this.chatRoute &&
      this.router.currentRoute &&
      !this.router.currentRoute.find((route) =>
        [
          "login",
          "email-login",
          "signup",
          "forgot-password",
          "second-factor-auth",
          "user-api-key-new",
          "user-api-key-result",
          "user-api-key-activate",
          "user-api-key-otp",
          "associate-account",
          "login-preferences",
          "invites",
          "wizard",
          "password-reset",
          "activate-account",
          "account-created",
        ].includes(route.name)
      )
    );
  }

  // Only replace optional panes. Keep dedicated navigation for Chat,
  // profiles, private messages, boards and moderation tools.
  get canFocus() {
    return (
      this.standalone &&
      !this.sidebar.isForcingSidebar &&
      (this.showDirectory || ["search", "community"].includes(this.context))
    );
  }

  // The narrow desktop drawer renders sections and a footer but omits the
  // switch buttons from the regular sidebar. Respect core's panel visibility.
  get drawerPanels() {
    if (
      !this.site.narrowDesktopView ||
      this.site.mobileView ||
      !this.user ||
      !this.sidebar.displaySwitchPanelButtons ||
      this.sidebar.isForcingSidebar
    ) {
      return [];
    }
    return this.sidebar.panels.filter(
      (panel) => panel !== this.sidebar.currentPanel && !panel.hidden
    );
  }

  get showLayoutPreference() {
    return (
      !this.wide.matches &&
      !this.site.mobileView &&
      this.sidebar.showMainPanel &&
      !this.sidebar.isForcingSidebar &&
      !this.chatRoute
    );
  }

  get showLayout() {
    return (
      this.desktop &&
      (this.showHome ||
        (this.available && this.mode === "split") ||
        this.canFocus)
    );
  }

  get layoutInRail() {
    return this.application.sidebarEnabled && this.application.showSidebar;
  }

  get focused() {
    return this.mode === "focus" && this.canFocus;
  }

  get landing() {
    const list = this.currentTopicList;
    if (
      !this.wide.matches ||
      this.site.mobileView ||
      !this.sidebar.showMainPanel ||
      this.sidebar.isForcingSidebar ||
      !list?.topics ||
      this.discovery.tag
    ) {
      return false;
    }
    if (this.onRoute("personalized")) {
      return this.user?.can_use_personalized_feed;
    }
    const filter = this.router.currentRoute.attributes?.filterType;
    if (!["latest", "new", "unread", "unseen", "hot", "top"].includes(filter)) {
      return false;
    }
    if (supportsBrowserSort(list)) {
      return true;
    }

    // A plugin can expose a filtered version of a normal discovery list.
    // Only accept its actual destination, not arbitrary query combinations
    // or a stale link retained from a different category.
    const nav = this.feedNavigation;
    if (!nav || nav.tag || nav.category?.id !== this.discovery.category?.id) {
      return false;
    }
    const current = new URL(
      getURL(this.router.currentURL),
      window.location.origin
    );
    current.searchParams.sort();
    return nav.items.some((item) => {
      if (!item.href || item.active === false) {
        return false;
      }
      const target = URL.parse(item.href, window.location.origin);
      if (
        !target ||
        target.origin !== current.origin ||
        target.pathname !== current.pathname ||
        !target.search
      ) {
        return false;
      }
      target.searchParams.sort();
      return target.search === current.search;
    });
  }

  @cached
  get categories() {
    // The cached categoriesList can still refer to the bootstrap subset
    // after core appends models in place. Sort the hydrated records instead.
    let categories = this.site.categoriesList;
    if (this.directoryLoaded) {
      categories = this.siteSettings.fixed_category_positions
        ? this.site.categories
        : Category.sortCategories(this.site.categoriesByCount);
    }
    return this.visibleCategories(categories);
  }

  @cached
  get suggestions() {
    return this.categories
      .filter(
        (category) =>
          !category.parent_category_id &&
          !category.isUncategorizedCategory &&
          !category.isMuted &&
          category.topic_count > 0
      )
      .slice(0, 6);
  }

  get categoriesUrl() {
    return getURL("/categories");
  }

  get showHome() {
    return this.mode === "split" && this.landing;
  }

  // Prefer the live model during a feed refresh. On a discussion, keep the
  // exact list the reader opened it from.
  get browserList() {
    return this.currentTopicList ?? this.list;
  }

  // Focus unmounts the topic browser. Retain retired rows for the lifetime
  // of the source list without removing topics from core's discovery model.
  @cached
  get newFeed() {
    if (this.list?.filter?.split("/").at(-1) === "new") {
      return { retired: trackedMap() };
    }
  }

  @cached
  get visibleTopics() {
    const term = this.query.trim().toLocaleLowerCase();
    const topics = this.browserList?.topics ?? [];
    return topics.filter(
      (item) =>
        !term ||
        [item.title, item.category?.name].some((text) =>
          text?.toLocaleLowerCase().includes(term)
        )
    );
  }

  get boardRoute() {
    return this.onRoute(
      "boards",
      "boardsBoard",
      "boardsBoardConfigure",
      "boardsBoardCard"
    );
  }

  get context() {
    if (this.boardRoute) {
      return "boards";
    }
    if (this.onRoute("full-page-search")) {
      return "search";
    }
    if (this.user && this.onRoute("review")) {
      return "review";
    }
    if (
      this.user &&
      this.onRoute("topic")?.attributes?.archetype === "private_message"
    ) {
      return "messages";
    }
    if (
      this.onRoute(
        "users",
        "badges",
        "badges.show",
        "groups",
        "group",
        "about",
        "guidelines",
        "faq",
        "tos",
        "privacy",
        "leaderboards"
      )
    ) {
      return "community";
    }
    return "shortcuts";
  }

  get topic() {
    const model = this.router.currentRoute?.find(
      (r) => r.name === "topic"
    )?.attributes;
    if (
      model?.archetype === "regular" &&
      !model.errorLoading &&
      !model.is_nested_view
    ) {
      return model;
    }
  }

  get available() {
    return (
      this.topic &&
      !this.site.mobileView &&
      this.sidebar.showMainPanel &&
      !this.sidebar.isForcingSidebar
    );
  }

  visibleCategories(categories) {
    const hidden = new Set(this.user?.indirectly_muted_category_ids);
    return categories.filter(
      (category) =>
        !hidden.has(category.id) &&
        (this.siteSettings.allow_uncategorized_topics ||
          !category.isUncategorizedCategory)
    );
  }

  // Lazy sites bootstrap only sidebar and visible topic categories. Load the
  // first page of /categories once, not on each feed.
  @action
  async ensureCategories() {
    if (!this.site.lazy_load_categories || this.#requestedCategories) {
      return;
    }
    this.#requestedCategories = true;
    try {
      if (!this.onRoute("discovery.categories")) {
        await CategoryList.list(this.store);
      }
      this.directoryLoaded = true;
    } catch {
      // Keep the preloaded choices and retry the next time a pane mounts.
      this.#requestedCategories = false;
    }
  }

  // Match parent routes as well: preferences and messages reset the route
  // namespace but still use the profile navigation and permissions.
  onRoute(...names) {
    return this.router.currentRoute?.find((route) =>
      names.includes(route.name)
    );
  }

  // Animate the new post stream once per topic, not on post-number changes,
  // infinite scroll or live replies. Keep the rail and timeline stationary.
  revealTopic() {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      return;
    }
    const stream = document.querySelector(".vn-split #topic .posts-wrapper");
    stream?.animate(
      [
        {
          opacity: 0.42,
          transform: `translateX(${document.dir === "rtl" ? -14 : 14}px)`,
        },
        { opacity: 1, transform: "none" },
      ],
      { duration: 275, easing: "cubic-bezier(.2,.8,.18,1)" }
    );
  }

  @action
  toggleFocus() {
    if (this.mode === "focus") {
      this.setMode(this.preferences.get("beforeFocus") || "split");
    } else {
      this.setMode("focus");
    }
  }

  // Read the current geometry before cancelling an interrupted switch. The
  // next animation starts where the previous one actually was on screen.
  animateLayout(grid, from) {
    this.#cancelLayout?.();
    const to = getComputedStyle(grid).gridTemplateColumns;
    if (!this.desktop || from.columns === to) {
      return;
    }

    const timing = { duration: 360, easing: "cubic-bezier(.22,.78,.2,1)" };
    const pane = grid.querySelector(".vn-browser, .vn-index, .vn-context");
    const content = grid.querySelector("#main-outlet");
    const shift = Math.max(16, from.width - content.offsetWidth);
    const move = grid.animate(
      { gridTemplateColumns: [from.columns, to] },
      timing
    );

    // Slide in at the final width so the pane's text never rewraps mid-slide.
    const slide = pane?.animate(
      {
        width: ["var(--vn-width)", "var(--vn-width)"],
        opacity: [0, 1],
        transform: [
          `translateX(${document.dir === "rtl" ? shift : -shift}px)`,
          "none",
        ],
      },
      timing
    );

    // Fade between the welcome screen and table, not on a live discussion.
    const fade =
      from.home !== this.showHome
        ? content.animate(
            { opacity: [0.55, 1] },
            { duration: 240, easing: "ease-out" }
          )
        : null;

    // Captured pixel widths are invalid as soon as the viewport changes.
    const cancel = () => {
      move.onfinish = null;
      move.cancel();
      slide?.cancel();
      fade?.cancel();
      window.removeEventListener("resize", cancel);
      this.#cancelLayout = null;
    };
    this.#cancelLayout = cancel;
    window.addEventListener("resize", cancel);
    move.onfinish = cancel;
  }

  @action
  setMode(mode) {
    if (mode === this.mode) {
      return;
    }
    if (
      this.showLayout &&
      !window.matchMedia("(prefers-reduced-motion: reduce)").matches
    ) {
      const grid = document.querySelector("#main-outlet-wrapper");
      const content = grid?.querySelector("#main-outlet");
      if (content) {
        schedule("afterRender", this, this.animateLayout, grid, {
          columns: getComputedStyle(grid).gridTemplateColumns,
          width: content.offsetWidth,
          home: this.showHome,
        });
      }
    }
    if (mode === "focus") {
      this.preferences.set({ key: "beforeFocus", value: this.mode });
    }
    this.mode = mode;
    this.preferences.set({ key: "layout", value: mode });
  }

  // Fetch the first page in the new order without navigating away from a post.
  // Keep the source link in sync so returning to the full list uses that order.
  reloadList(order, ascending) {
    const params = { ...this.list.params };
    const url = new URL(this.sourceUrl, window.location.origin);
    for (const [key, value] of Object.entries({
      order,
      ascending: ascending && "true",
    })) {
      if (value) {
        params[key] = value;
        url.searchParams.set(key, value);
      } else {
        delete params[key];
        url.searchParams.delete(key);
      }
    }
    // Match the order Ember uses when it serializes query parameters.
    url.searchParams.sort();
    return this.#load(
      { filter: this.list.filter, params },
      url.pathname + url.search
    );
  }

  @action
  load() {
    return this.#load(this.#retryList?.request, this.#retryList?.sourceUrl);
  }

  async #load(request, sourceUrl) {
    // A first-page refresh supersedes pagination. The generation check below
    // keeps the older request from clearing the replacement's loading state.
    if (this.loading && !request) {
      return;
    }
    const reloadFeed = this.failed && this.list?.filter === "personalized";
    const generation = ++this.#generation;
    this.#retryList = undefined;
    this.loading = true;
    this.failed = false;
    try {
      // A personalized page URL is tied to a short-lived ranking snapshot.
      // Retry from the route so preferences and topics refresh together.
      if (reloadFeed) {
        if (this.onRoute("personalized")) {
          await this.router.refresh();
        } else {
          await this.router.transitionTo("personalized");
        }
      } else if (this.list && !request) {
        await this.list.loadMore();
      } else {
        const list = await this.store.findFiltered(
          "topicList",
          request ?? {
            filter: "latest",
            params: {},
          }
        );
        if (generation === this.#generation) {
          this.list = list;
          if (sourceUrl) {
            this.sourceUrl = sourceUrl;
          }
        }
      }
    } catch {
      if (generation === this.#generation) {
        this.failed = true;
        this.#retryList = { request, sourceUrl };
      }
    } finally {
      if (generation === this.#generation) {
        this.loading = false;
      }
    }
  }
}
