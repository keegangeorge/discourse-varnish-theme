import Component from "@glimmer/component";
import { cached, tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { service } from "@ember/service";
import { themePrefix } from "virtual:theme";
import BreadCrumbs from "discourse/components/bread-crumbs";
import NavigationItem from "discourse/components/navigation-item";
import NewListHeaderControls from "discourse/components/topic-list/new-list-header-controls";
import DMenu from "discourse/float-kit/components/d-menu";
import { filterTypeForMode } from "discourse/lib/filter-mode";
import getURL from "discourse/lib/get-url";
import NavItem, { ExtraNavItem } from "discourse/models/nav-item";
import PeriodChooser from "discourse/select-kit/components/period-chooser";
import DDropdownMenu from "discourse/ui-kit/d-dropdown-menu";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import dOnResize from "discourse/ui-kit/modifiers/d-on-resize";
import { i18n } from "discourse-i18n";

// Render each link once, whether it's a tab or a menu item. NavigationItem
// owns live counts, visibility rules and the URL for each filter.
const FeedLinks = <template>
  {{#each @items as |item|}}
    <NavigationItem
      @category={{@category}}
      @content={{item}}
      @filterMode={{@mode}}
    />
  {{/each}}
</template>;

const FeedGroup = <template>
  {{#if @compact}}
    <DMenu
      @autofocus={{true}}
      @identifier={{@identifier}}
      @placement="bottom-start"
      @triggerClass="btn-flat vn-feed-trigger {{if @selected 'is-selected'}}"
    >
      <:trigger>
        <span>{{or @selected.displayName @label}}</span>
        {{dIcon "angle-down"}}
      </:trigger>
      <:content as |menu|>
        <DDropdownMenu class="vn-feed-menu" {{on "click" menu.close}}>
          {{yield}}
        </DDropdownMenu>
      </:content>
    </DMenu>
  {{else}}
    <ul class={{@identifier}}>{{yield}}</ul>
  {{/if}}
</template>;

export default class FeedNavigation extends Component {
  @service currentUser;
  @service discovery;
  @service router;
  @service siteSettings;
  @service topicTrackingState;

  @tracked compact = false;

  get onFeed() {
    return (
      this.discovery.onDiscoveryRoute ||
      this.args.reader.onRoute("personalized")
    );
  }

  get category() {
    return this.onFeed
      ? this.discovery.category
      : this.args.reader.sourceCategory;
  }

  get tag() {
    return this.onFeed ? this.discovery.tag : this.args.reader.sourceTag;
  }

  get mode() {
    if (this.onFeed) {
      return (
        this.router.currentRoute.attributes?.filterType ||
        this.args.reader.currentTopicList?.filter ||
        "categories"
      );
    }
    return this.args.reader.list?.filter || "latest";
  }

  get noSubcategories() {
    return this.onFeed
      ? this.router.currentRoute.attributes?.noSubcategories
      : this.args.reader.sourceNoSubcategories;
  }

  // Use Discourse's links, visibility rules and live counts, including the
  // unified New view. Categories has its own picker, not a second feed tab.
  @cached
  get items() {
    const filterType = filterTypeForMode(this.mode);
    const filters = new Set([
      ...this.siteSettings.top_menu.split("|"),
      "hot",
      "top",
    ]);
    if (this.currentUser?.unified_new_enabled) {
      filters.delete("unread");
    } else {
      filters.add("unread");
    }
    filters.delete("categories");
    const options = {
      category: this.category,
      tag: this.tag,
      noSubcategories: this.noSubcategories,
      filterType,
      currentRouteQueryParams: this.onFeed
        ? this.router.currentRoute.queryParams
        : {},
    };
    const items = Array.from(filters)
      .map((name) => NavItem.fromText(name, options))
      .filter(Boolean);

    // For you is a plugin link, not a top_menu filter. Reuse its localized
    // registration and category/tag rules without initializing unrelated links.
    const feed = NavItem.extraNavItemDescriptors?.find(
      (item) => item.name === "personalized"
    );
    if (
      feed?.href &&
      (!feed.customFilter || feed.customFilter(options.category, options))
    ) {
      items.push(ExtraNavItem.create({ ...feed, href: getURL(feed.href) }));
    }
    return items;
  }

  @cached
  get extraItems() {
    const nav = this.args.reader.feedNavigation;
    if (
      !nav ||
      nav.category?.id !== this.category?.id ||
      nav.tag?.id !== this.tag?.id ||
      nav.tag?.slug !== this.tag?.slug
    ) {
      return [];
    }
    const names = new Set(this.items.map((item) => item.name));
    return nav.items.filter(
      (item) => item.name !== "categories" && !names.has(item.name)
    );
  }

  get activeMode() {
    // A plugin can force a query on Latest to be the active filter.
    return this.activeExtra ? null : this.mode;
  }

  get activeExtra() {
    return this.extraItems.find((item) => item.active);
  }

  get activeFeed() {
    const type = filterTypeForMode(this.activeMode);
    return this.items.find((item) => item.filterType === type);
  }

  get subsetCounts() {
    const state = this.topicTrackingState;
    state.get("messageCount");
    const options = {
      categoryId: this.category?.id,
      tagId: this.tag?.id,
      noSubcategories: this.noSubcategories,
    };
    return {
      topics: state.countNew(options),
      replies: state.countUnread(options),
    };
  }

  @action
  measure([entry]) {
    // The pane is resizable independently of the viewport.
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    this.compact = this.args.browser && entry.contentRect.width < 18 * rem;
  }

  @action
  changeSubset(subset) {
    this.router.replaceWith({ queryParams: { subset } });
  }

  @action
  changePeriod(period) {
    this.router.replaceWith({ queryParams: { period } });
  }

  <template>
    <div
      class="vn-feeds
        {{if @browser 'vn-feeds--browser'}}
        {{if this.compact 'is-compact'}}"
      {{didInsert @reader.ensureCategories}}
      {{dOnResize this.measure}}
    >
      {{#if (and @browser @reader.topic)}}
        <a
          aria-label={{i18n (themePrefix "varnish.list")}}
          class="vn-back"
          href={{@reader.sourceUrl}}
          title={{i18n (themePrefix "varnish.list")}}
        >{{dIcon "arrow-left"}}</a>
      {{/if}}
      <BreadCrumbs
        @additionalTags={{this.router.currentRoute.attributes.additionalTags}}
        @categories={{@reader.categories}}
        @category={{this.category}}
        @noSubcategories={{this.noSubcategories}}
        @tag={{this.tag}}
      />
      {{yield}}
      {{#unless this.router.currentRoute.attributes.additionalTags}}
        <FeedGroup
          @compact={{this.compact}}
          @identifier="vn-feeds__links"
          @label={{i18n (themePrefix "varnish.topics")}}
          @selected={{this.activeFeed}}
        >
          <FeedLinks
            @category={{this.category}}
            @items={{this.items}}
            @mode={{this.activeMode}}
          />
        </FeedGroup>
        {{#if this.extraItems.length}}
          <FeedGroup
            @compact={{this.compact}}
            @identifier="vn-feeds__extras"
            @label={{i18n (themePrefix "varnish.filters")}}
            @selected={{this.activeExtra}}
          >
            <FeedLinks
              @category={{this.category}}
              @items={{this.extraItems}}
              @mode={{this.mode}}
            />
          </FeedGroup>
        {{/if}}
      {{/unless}}
      {{#if
        (and @reader.showHome this.discovery.currentTopicList.topics.length)
      }}
        {{#if (and (eq this.mode "new") this.currentUser.unified_new_enabled)}}
          <div class="vn-feeds__subsets">
            <NewListHeaderControls
              @changeNewListSubset={{this.changeSubset}}
              @current={{this.discovery.currentTopicList.params.subset}}
              @newRepliesCount={{this.subsetCounts.replies}}
              @newTopicsCount={{this.subsetCounts.topics}}
            />
          </div>
        {{else if (eq this.mode "top")}}
          <PeriodChooser
            @action={{this.changePeriod}}
            @fullDay={{false}}
            @period={{this.discovery.currentTopicList.for_period}}
          />
        {{/if}}
      {{/if}}
    </div>
  </template>
}
