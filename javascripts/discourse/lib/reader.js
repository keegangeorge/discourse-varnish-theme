import { cached, tracked } from "@glimmer/tracking";
import { registerDestructor } from "@ember/destroyable";
import { action } from "@ember/object";
import { schedule } from "@ember/runloop";
import { settings } from "virtual:theme";
import getURL from "discourse/lib/get-url";
import KeyValueStore from "discourse/lib/key-value-store";
import TrackedMediaQuery from "discourse/lib/tracked-media-query";
import Category from "discourse/models/category";
import CategoryList from "discourse/models/category-list";

// One instance per Discourse app. Keep the current topic list in memory.
export default class Reader {
  @tracked mode;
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
  #requestedCategories = false;

  constructor(api) {
    this.mode =
      this.preferences.get("layout") ||
      (settings.split_by_default ? "split" : "focus");
    this.router = api.container.lookup("service:router");
    this.store = api.container.lookup("service:store");
    this.sidebar = api.container.lookup("service:sidebar-state");
    this.siteSettings = api.container.lookup("service:site-settings");
    this.user = api.getCurrentUser();
    this.site = api.container.lookup("service:site");
    this.discovery = api.container.lookup("service:discovery");
    registerDestructor(this.router, () => this.wide.teardown());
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
      !(this.available && this.mode !== "list") &&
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
    // Leave custom sorting and plugin-specific filters on the native table.
    const filter = this.router.currentRoute.attributes?.filterType;
    return (
      ["latest", "new", "unread", "unseen", "hot", "top"].includes(filter) &&
      Object.keys(list.listParams || {}).every((key) =>
        ["period", "subset", "filter"].includes(key)
      )
    );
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
  setMode(mode) {
    this.mode = mode;
    this.preferences.set({ key: "layout", value: mode });
  }

  @action
  async load() {
    if (this.loading) {
      return;
    }
    const reloadFeed = this.failed && this.list?.filter === "personalized";
    const generation = ++this.#generation;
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
      } else if (this.list) {
        await this.list.loadMore();
      } else {
        const list = await this.store.findFiltered("topicList", {
          filter: "latest",
          params: {},
        });
        if (generation === this.#generation) {
          this.list = list;
        }
      }
    } catch {
      if (generation === this.#generation) {
        this.failed = true;
      }
    } finally {
      if (generation === this.#generation) {
        this.loading = false;
      }
    }
  }
}
