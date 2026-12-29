import Component from "@glimmer/component";
import { cached } from "@glimmer/tracking";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { service } from "@ember/service";
import BreadCrumbs from "discourse/components/bread-crumbs";
import NavigationItem from "discourse/components/navigation-item";
import NewListHeaderControls from "discourse/components/topic-list/new-list-header-controls";
import { filterTypeForMode } from "discourse/lib/filter-mode";
import NavItem from "discourse/models/nav-item";
import PeriodChooser from "discourse/select-kit/components/period-chooser";

export default class FeedNavigation extends Component {
  @service currentUser;
  @service discovery;
  @service router;
  @service siteSettings;
  @service topicTrackingState;

  get category() {
    return this.discovery.onDiscoveryRoute
      ? this.discovery.category
      : this.args.reader.sourceCategory;
  }

  get tag() {
    return this.discovery.onDiscoveryRoute
      ? this.discovery.tag
      : this.args.reader.sourceTag;
  }

  get mode() {
    if (this.discovery.onDiscoveryRoute) {
      return (
        this.router.currentRoute.attributes?.filterType ||
        this.discovery.currentTopicList?.filter ||
        "categories"
      );
    }
    return this.args.reader.list?.filter || "latest";
  }

  get noSubcategories() {
    return this.discovery.onDiscoveryRoute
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
      currentRouteQueryParams: this.discovery.onDiscoveryRoute
        ? this.router.currentRoute.queryParams
        : {},
    };
    return Array.from(filters)
      .map((name) => NavItem.fromText(name, options))
      .filter(Boolean);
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
  changeSubset(subset) {
    this.router.replaceWith({ queryParams: { subset } });
  }

  @action
  changePeriod(period) {
    this.router.replaceWith({ queryParams: { period } });
  }

  <template>
    <div class="vn-feeds" {{didInsert @reader.ensureCategories}}>
      <BreadCrumbs
        @additionalTags={{this.router.currentRoute.attributes.additionalTags}}
        @categories={{@reader.categories}}
        @category={{this.category}}
        @noSubcategories={{this.noSubcategories}}
        @tag={{this.tag}}
      />
      {{#unless this.router.currentRoute.attributes.additionalTags}}
        <ul class="vn-feeds__links">
          {{#each this.items as |item|}}
            <NavigationItem
              @category={{this.category}}
              @content={{item}}
              @filterMode={{this.mode}}
            />
          {{/each}}
        </ul>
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
