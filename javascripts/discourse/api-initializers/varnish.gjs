import { registerDestructor } from "@ember/destroyable";
import { settings, themePrefix } from "virtual:theme";
import Sections from "discourse/components/sidebar/sections";
import SwitchPanelButtons from "discourse/components/sidebar/switch-panel-buttons";
import WelcomeBanner from "discourse/components/welcome-banner";
import bodyClass from "discourse/helpers/body-class";
import { hasGrandchildren } from "discourse/helpers/category-list-subcategories";
import { apiInitializer } from "discourse/lib/api";
import { MAX_UNOPTIMIZED_CATEGORIES } from "discourse/lib/constants";
import NavItem from "discourse/models/nav-item";
import DLoadMore from "discourse/ui-kit/d-load-more";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import dCategoryBadge from "discourse/ui-kit/helpers/d-category-badge";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import BrowsePane from "../components/browse-pane.gjs";
import ContextPane from "../components/context-pane.gjs";
import DiscoveryHeading from "../components/discovery-heading.gjs";
import FeedNavigation from "../components/feed-navigation.gjs";
import RailMarkers from "../components/rail-markers.gjs";
import Controls, { TopicDetails } from "../components/reading-controls.gjs";
import ReplyDock from "../components/reply-dock.gjs";
import TopicBrowser from "../components/topic-browser.gjs";
import followPointer, { trackControls } from "../lib/follow-pointer.js";
import Reader from "../lib/reader.js";

// Match CategoriesDisplay so paginated sites keep loading at the end of
// the visible links rather than above the welcome banner.
function canLoadMore(site, list) {
  return (
    list.loadMore &&
    (site.lazy_load_categories ||
      site.categories.length > MAX_UNOPTIMIZED_CATEGORIES)
  );
}

const CategorySuggestions = <template>
  <div class="vn-suggestions" ...attributes>
    {{#each @categories key="id" as |category|}}
      <a
        class={{if category.isMuted "muted"}}
        href={{category.url}}
        title={{unless category.isMuted category.description_text}}
      >
        {{dCategoryBadge category hideParent=true}}
        {{#unless category.isMuted}}
          <span class="vn-suggestions__count">{{category.topic_count}}</span>
        {{/unless}}
      </a>
    {{/each}}
  </div>
</template>;

export default apiInitializer((api) => {
  // The new tag picker expects plain text but some sites supply cooked
  // descriptions. Read only the text of an inert fragment, never insert it.
  api.registerValueTransformer("d-select-extensions", ({ value: selects }) => {
    selects.forIdentifier("topic-edit-tags", (spec) => {
      spec.content((options) =>
        options.map((option) => {
          if (option.disabled || !/<[a-z]/i.test(option.description || "")) {
            return option;
          }
          const template = document.createElement("template");
          template.innerHTML = option.description;
          for (const lineBreak of template.content.querySelectorAll(
            "br, p + p"
          )) {
            lineBreak.before(" · ");
          }
          const description = template.content.textContent
            .replace(/\s+/g, " ")
            .trim();
          return option.with({ description: description || null });
        })
      );
    });
    return selects;
  });
  api.renderInOutlet(
    "before-user-card-content",
    <template>
      <span hidden {{followPointer card=true}}></span>
    </template>
  );
  api.renderInOutlet(
    "before-panel-body",
    <template>
      <span hidden {{followPointer panel=true}}></span>
    </template>
  );
  api.renderInOutlet("discovery-navigation-bar-above", DiscoveryHeading);
  // On direct visits to feeds outside top_menu, the mobile menu defaults to
  // its first entry. Add just the active feed, using core's permission checks.
  const site = api.container.lookup("service:site");
  const router = api.container.lookup("service:router");
  registerDestructor(router, trackControls());
  api.registerValueTransformer("navigation-items", ({ value, context }) => {
    const { filterType, category, tag } = context;
    if (
      !filterType ||
      !site.mobileView ||
      value.some((item) => item.active || item.filterType === filterType)
    ) {
      return value;
    }
    const current = NavItem.fromText(filterType, {
      category,
      tag,
      noSubcategories: router.currentRoute?.attributes?.noSubcategories,
      currentRouteQueryParams: router.currentRoute?.queryParams,
    });
    return current ? [...value, current] : value;
  });
  api.renderInOutlet(
    "topic-list-before-link",
    <template>
      {{#if @outletArgs.topic.creator}}
        <span class="vn-starter">{{dAvatar
            @outletArgs.topic.creator
            imageSize="medium"
          }}</span>
      {{/if}}
    </template>
  );
  api.renderInOutlet(
    "topic-list-before-category",
    <template>
      {{#if @outletArgs.topic.creator.username}}
        <span class="vn-byline">{{@outletArgs.topic.creator.username}}</span>
      {{/if}}
    </template>
  );
  api.renderInOutlet(
    "topic-list-before-reply-count",
    <template>
      <span aria-hidden="true" class="vn-stat-icon">{{dIcon
          "far-comment"
        }}</span>
    </template>
  );
  api.renderInOutlet(
    "topic-list-before-view-count",
    <template>
      <span aria-hidden="true" class="vn-stat-icon">{{dIcon "eye"}}</span>
    </template>
  );
  if (
    settings.full_page_chat &&
    api.getCurrentUser()?.can_chat &&
    api.container.lookup("service:site-settings").chat_enabled
  ) {
    // Chat owns this preference. Never override an explicit drawer choice.
    const chat = api.container.lookup("service:chat-state-manager");
    let checked = false;
    api.onPageChange(() => {
      if (!checked && site.desktopView) {
        checked = true;
        if (chat?.hasNoPreferredMode) {
          chat.prefersFullPage();
        }
      }
    });
  }
  if (settings.enable_split_view) {
    const reader = new Reader(api);
    api.renderInOutlet(
      "after-breadcrumbs",
      <template>
        {{#if (and reader.focused reader.showDirectory)}}
          <FeedNavigation @reader={{reader}} />
        {{/if}}
      </template>
    );
    api.renderInOutlet(
      "after-sidebar-sections",
      <template>
        {{#if reader.desktop}}<RailMarkers />{{/if}}
        {{#if reader.drawerPanels.length}}
          <SwitchPanelButtons @buttons={{reader.drawerPanels}} />
        {{/if}}
        {{#if (and reader.showLayout reader.layoutInRail)}}
          <Controls @rail={{true}} @reader={{reader}} />
        {{else if reader.showLayoutPreference}}
          <Controls @preference={{true}} @reader={{reader}} />
        {{/if}}
      </template>
    );
    const siteSettings = api.container.lookup("service:site-settings");
    api.registerValueTransformer("sidebar-panel", ({ value }) => {
      if (value !== "main" || !reader.user) {
        return value;
      }
      if (
        reader.onRoute("user") &&
        reader.desktop &&
        reader.sidebar.panels.some((panel) => panel.key === "user-nav")
      ) {
        return "user-nav";
      }
      if (
        reader.user.can_chat &&
        reader.chatRoute &&
        reader.desktop &&
        reader.sidebar.panels.some((panel) => panel.key === "chat")
      ) {
        return "chat";
      }
      return value;
    });
    // The native sidebar keeps its filter, shortcuts, footer and panel.
    // Fill the first column with the member's actual forum sections, minus
    // API sections already supplied by the active panel.
    api.renderInOutlet(
      "before-sidebar-sections",
      <template>
        {{#if reader.panelLayout}}
          {{bodyClass "vn-panel"}}
          {{#if
            (and
              (eq reader.sidebar.currentPanelKey "user-nav")
              (not siteSettings.sidebar_user_navigation)
            )
          }}
            {{bodyClass "user-nav-panel-active"}}
          {{/if}}
          <div
            aria-label={{i18n (themePrefix "varnish.forum_navigation")}}
            class="vn-rail-slot"
            role="group"
          >
            <Sections
              @collapsableSections={{true}}
              @currentUser={{reader.user}}
              @hideApiSections={{true}}
            />
          </div>
        {{/if}}
      </template>
    );
    // Claim a single native search banner in the reading pane. Other layouts
    // retain the site's configured location, visibility and search shortcuts.
    api.registerValueTransformer("welcome-banner-location", ({ value }) =>
      reader.showHome ? "varnish_reader" : value
    );
    api.registerValueTransformer(
      "welcome-banner-display-for-route",
      ({ value }) => reader.showHome || value
    );
    api.renderInOutlet(
      "discovery-list-area",
      <template>
        {{#if reader.showHome}}
          <section class="vn-welcome">
            {{#if @outletArgs.category}}
              <div class="vn-welcome__category">
                {{#unless @outletArgs.category.uploaded_logo.url}}
                  <h1>{{@outletArgs.category.name}}</h1>
                  {{#if @outletArgs.category.description_text}}
                    <p>{{@outletArgs.category.description_text}}</p>
                  {{/if}}
                {{/unless}}
              </div>
            {{/if}}
            {{#if siteSettings.enable_welcome_banner}}
              <WelcomeBanner @location="varnish_reader" />
            {{else if (not @outletArgs.category)}}
              <h1>{{siteSettings.title}}</h1>
            {{/if}}
            {{#let @outletArgs.model.subcategoryList as |children|}}
              {{#if
                (and
                  (eq @outletArgs.category.subcategory_list_style "boxes")
                  children.content.length
                  (not (hasGrandchildren children.content page="category"))
                )
              }}
                <CategorySuggestions
                  class="vn-subcategories"
                  @categories={{children.content}}
                />
                {{#if (canLoadMore site children)}}
                  <DLoadMore
                    @action={{children.loadMore}}
                    @enabled={{not children.fetchedLastPage}}
                    @isLoading={{children.isLoading}}
                  />
                {{/if}}
              {{else if reader.currentTopicList.topics.length}}
                {{#if
                  (and (not @outletArgs.category) reader.suggestions.length)
                }}
                  <CategorySuggestions @categories={{reader.suggestions}} />
                  <a
                    class="vn-all-categories"
                    href={{reader.categoriesUrl}}
                  >{{i18n (themePrefix "varnish.all_categories")}}</a>
                {{else}}
                  <p class="vn-welcome__hint">{{i18n
                      (themePrefix "varnish.choose_topic")
                    }}</p>
                {{/if}}
              {{/if}}
            {{/let}}
            {{#unless reader.currentTopicList.topics.length}}
              {{yield}}
            {{/unless}}
          </section>
        {{else}}
          {{yield}}
        {{/if}}
      </template>
    );
    // Keep a way to change layout with the sidebar closed or disabled.
    // Topic details stay with the discussion, not in the forum sidebar.
    api.renderInOutlet(
      "before-header-panel",
      <template>
        {{#if (and reader.showLayout (not reader.layoutInRail))}}
          <Controls @reader={{reader}} />
        {{/if}}
        {{#if (and reader.canFocus reader.topic)}}
          <TopicDetails @reader={{reader}} />
        {{/if}}
      </template>
    );
    api.renderInOutlet(
      "before-main-outlet",
      <template>
        {{#if reader.standalone}}
          {{bodyClass "vn-directory"}}
          {{#if reader.focused}}
            {{bodyClass "vn-focus"}}
          {{else if reader.showDirectory}}
            <BrowsePane @reader={{reader}} />
          {{else}}
            <ContextPane @reader={{reader}} />
          {{/if}}
        {{else}}
          <TopicBrowser @reader={{reader}} />
        {{/if}}
      </template>
    );
  }
  if (settings.floating_reply) {
    api.renderInOutlet("topic-area-bottom", ReplyDock);
  }
});
