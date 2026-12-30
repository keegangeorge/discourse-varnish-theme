import Component from "@glimmer/component";
import { cached } from "@glimmer/tracking";
import { action } from "@ember/object";
import { getOwner } from "@ember/owner";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { cancel, later, schedule } from "@ember/runloop";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import { modifier } from "ember-modifier";
import { themePrefix } from "virtual:theme";
import BulkSelectTopicsDropdown from "discourse/components/bulk-select-topics-dropdown";
import TopicLink from "discourse/components/topic-list/topic-link";
import TopicStatus from "discourse/components/topic-status";
import bodyClass from "discourse/helpers/body-class";
import BulkSelectHelper from "discourse/lib/bulk-select-helper";
import { resetCachedTopicList } from "discourse/lib/cached-topic-list";
import { filterTypeForMode } from "discourse/lib/filter-mode";
import { NotificationLevels } from "discourse/lib/notification-levels";
import { connectorsFor } from "discourse/lib/plugin-connectors";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import dCategoryBadge from "discourse/ui-kit/helpers/d-category-badge";
import dFormatDate from "discourse/ui-kit/helpers/d-format-date";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import BrowserSort from "./browser-sort.gjs";
import FeedNavigation from "./feed-navigation.gjs";
import NewFeedDismiss from "./new-feed-dismiss.gjs";
import PaneResizer from "./pane-resizer.gjs";
import { FeedMethods, FeedNotices } from "./personalized-feed.gjs";
import { TopicDetails } from "./reading-controls.gjs";

// Let the reader move to the next topic before closing the gap. Cancelling
// on teardown also covers switching feeds and replies arriving mid-delay.
const retireRead = modifier((list, [retired, rows]) => {
  const pending = retired && rows.filter((row) => row.readThrough);
  if (!pending?.length) {
    return;
  }

  const retire = (event) => {
    if (
      list.matches(":hover, :has(:focus-visible)") ||
      list.contains(event?.relatedTarget)
    ) {
      return;
    }

    // Close the gaps together. Keep the selected row in place when scrolled,
    // including on browsers without native scroll anchoring.
    const anchor =
      list.scrollTop > 0 && list.querySelector("[aria-current=page]");
    const top = anchor && anchor.getBoundingClientRect().top;
    for (const { item, readThrough } of pending) {
      retired.set(item.id, readThrough);
    }
    if (anchor) {
      schedule("afterRender", () => {
        if (anchor.isConnected) {
          list.scrollTop += anchor.getBoundingClientRect().top - top;
        }
      });
    }
  };
  const timer = later(() => {
    list.addEventListener("pointerleave", retire);
    list.addEventListener("focusout", retire);
    retire();
  }, 4000);
  return () => {
    cancel(timer);
    list.removeEventListener("pointerleave", retire);
    list.removeEventListener("focusout", retire);
  };
});

// The plugin menu observes its own row on /personalized. Once a topic opens,
// the menu unmounts but recommendations in the split list are still visible.
const observeRecommendation = modifier((element, [tracker, topic]) => {
  if (tracker && topic.personalized_snapshot) {
    return tracker.observe(element, topic);
  }
});

export default class TopicBrowser extends Component {
  @service currentUser;
  @service composer;
  @service router;
  @service session;
  @service site;
  @service topicTrackingState;

  // Mark Unread and Dismiss Read send one request, subject to
  // TopicsController::MAX_BULK_TOPIC_IDS. Modal actions batch their IDs.
  bulkLimit = 1000;

  get feed() {
    const { reader } = this.args;
    if (reader.browserList?.filter === "personalized") {
      return getOwner(this).lookup("controller:personalized");
    }
  }

  get filterType() {
    return filterTypeForMode(this.args.reader.browserList?.filter);
  }

  get canSort() {
    return ["latest", "new", "unread", "unseen", "hot", "top"].includes(
      this.filterType
    );
  }

  // Use a separate helper for the split list: core tears down its table when
  // a topic opens. Never carry selected topics over to a different list.
  @cached
  get bulk() {
    if (
      this.currentUser &&
      !this.site.isReadOnly &&
      this.canSort &&
      (this.currentUser.canManageTopic ||
        ["new", "unread"].includes(this.filterType))
    ) {
      return new BulkSelectHelper(this);
    }
  }

  get selecting() {
    return this.bulk?.bulkSelectEnabled;
  }

  get overLimit() {
    return this.bulk?.selected.length > this.bulkLimit;
  }

  get excludedActions() {
    const excluded = ["dismiss-new", "dismiss-unread"];
    if (this.overLimit) {
      excluded.push("defer");
    }
    return excluded;
  }

  get canDismiss() {
    const { reader } = this.args;
    if (!this.currentUser || !this.rows.length) {
      return false;
    }
    if (this.selecting) {
      return (
        this.bulk.selected.length &&
        (this.filterType === "new" ||
          (this.filterType === "unread" && !this.overLimit))
      );
    }
    return reader.newFeed && !reader.query;
  }

  get emptyFeed() {
    return this.feed && !this.feed.hasTopics;
  }

  // Reuse just the plugin's menu and exposure observer, not every connector
  // built for the full table. The plugin owns feedback on its own route.
  @cached
  get feedReasons() {
    if (this.feed && this.args.reader.showHome) {
      return connectorsFor("topic-list-before-link").find(
        (connector) => connector.connectorName === "personalized-feed-reasons"
      )?.componentClass;
    }
  }

  @cached
  get gists() {
    const { reader } = this.args;
    const { siteSettings } = reader;
    // Match the AI connector. The server decides which gists to serialize.
    if (
      !siteSettings.discourse_ai_enabled ||
      !siteSettings.ai_summarization_enabled
    ) {
      return;
    }

    // On topic routes gists.showToggle checks related/suggested topics, not
    // the retained discovery list. Keep the picker stable during local search.
    const topics = reader.browserList?.topics;
    if (!topics?.some((topic) => topic.ai_topic_gist)) {
      return;
    }

    const owner = getOwner(this);
    if (!owner.lookup("service:topic-thumbnails")?.enabledForRoute) {
      return owner.lookup("service:gists");
    }
  }

  get expanded() {
    return this.gists?.currentPreference === "table-ai";
  }

  @cached
  get rows() {
    const { reader } = this.args;
    const id = reader.topic?.id;
    if (reader.newFeed) {
      // Discourse updates individual tracking records in place.
      this.topicTrackingState.get("messageCount");
    }
    const selected = this.selecting && new Set(this.bulk.selected);
    return reader.visibleTopics.flatMap((item) => {
      const current = item.id === id;
      const read = reader.newFeed && this.readThrough(item);
      const readThrough = !current && read;
      if (readThrough && reader.newFeed.retired.get(item.id) === readThrough) {
        return [];
      }
      return [
        {
          item,
          current,
          selected: selected && selected.has(item),
          readThrough,
          unread: read ? 0 : item.unread_posts,
          // Keep subcategory badges when viewing a parent category.
          author:
            reader.sourceCategory &&
            reader.sourceCategory.id === item.category?.id
              ? item.creator
              : null,
        },
      ];
    });
  }

  get canCreate() {
    return (
      !this.args.reader.showHome &&
      this.currentUser?.can_create_topic &&
      !this.site.isReadOnly
    );
  }

  @action
  selectAll() {
    this.bulk.clear();
    this.bulk.setTopics(this.rows.map((row) => row.item));
  }

  @action
  clearAll() {
    this.bulk.clear();
  }

  @action
  toggleRow(item, event) {
    const { bulk, rows } = this;
    const index = rows.findIndex((row) => row.item === item);
    const last = rows.findIndex(
      (row) => row.item.id === bulk.lastCheckedElementId
    );
    const from = event.shiftKey && last >= 0 ? last : index;
    const selected = new Set(bulk.selected);
    for (const row of rows.slice(
      Math.min(from, index),
      Math.max(from, index) + 1
    )) {
      if (event.target.checked) {
        selected.add(row.item);
      } else {
        selected.delete(row.item);
      }
    }
    bulk.setTopics([...selected]);
    bulk.lastCheckedElementId = item.id;
  }

  @action
  async refreshList() {
    resetCachedTopicList(this.session);
    const { reader } = this.args;
    if (reader.topic) {
      const { order, ascending } = reader.list.params || {};
      return reader.reloadList(order, ascending === "true");
    }
    return this.router.refresh();
  }

  readThrough(item) {
    const state = this.topicTrackingState.findState(item.id);
    const read = state?.last_read_post_number;
    if (!read) {
      return;
    }
    // Unified New also holds replies. Opening a tracked thread isn't enough
    // to clear it when there are still posts below the reading position.
    if (
      this.currentUser?.unified_new_enabled &&
      this.args.reader.list.params?.subset !== "topics" &&
      state.notification_level >= NotificationLevels.TRACKING &&
      read < (state.highest_post_number ?? item.highest_post_number)
    ) {
      return;
    }
    return read;
  }

  @action
  trackFeedClick(topic, event) {
    const tracker = this.feed?.personalizedFeedTracker;
    if (!tracker || (event.type === "auxclick" && event.button !== 1)) {
      return;
    }
    tracker.record(topic.id, topic.personalized_snapshot, "opened");
    tracker.flush();
  }

  @action
  setLayout(layout) {
    this.gists.setPreference(layout);
  }

  @action
  start() {
    const { reader } = this.args;
    if (!reader.showHome && !reader.list && !reader.loading) {
      reader.load();
    }
  }

  @action
  filter(event) {
    this.args.reader.query = event.target.value;
  }

  @action
  create() {
    this.composer.openNewTopic();
  }

  @action
  loadMore() {
    this.args.reader.load();
  }

  <template>
    {{#if @reader.wide.matches}}
      {{#if (or @reader.showHome @reader.available)}}
        {{#if (eq @reader.mode "split")}}
          {{bodyClass "vn-split"}}
          {{#if @reader.showHome}}{{bodyClass "vn-home"}}{{/if}}
          <nav
            aria-label={{i18n (themePrefix "varnish.topics")}}
            class="vn-browser"
            data-new-feed={{if @reader.newFeed "true"}}
            data-selecting={{if this.selecting "true"}}
            {{didInsert this.start}}
          >
            <div class="vn-browser__heading">
              <a
                href={{@reader.sourceUrl}}
                title={{@reader.sourceCategory.name}}
              >{{or
                  @reader.sourceCategory.name
                  (i18n (themePrefix "varnish.topics"))
                }}</a>
              {{#if
                (and this.canSort (not this.selecting) (not @reader.loading))
              }}
                <BrowserSort @reader={{@reader}} />
              {{/if}}
              {{#if (and this.bulk (or this.selecting this.rows.length))}}
                <button
                  aria-pressed={{if this.selecting "true" "false"}}
                  class="vn-bulk-toggle {{if @reader.showHome 'bulk-select'}}"
                  title={{i18n "topics.bulk.toggle"}}
                  type="button"
                  {{on "click" this.bulk.toggleBulkSelect}}
                >{{dIcon "list-check"}}</button>
              {{/if}}
              {{#if @reader.topic}}<TopicDetails @reader={{@reader}} />{{/if}}
              {{#if this.canCreate}}
                <button
                  title={{i18n (themePrefix "varnish.new")}}
                  type="button"
                  {{on "click" this.create}}
                >{{dIcon "far-pen-to-square"}}</button>
              {{/if}}
            </div>
            <FeedNavigation @reader={{@reader}} />
            {{#if this.feed}}
              <FeedMethods @feed={{this.feed}} />
            {{/if}}
            {{#if this.gists}}
              <div class="vn-segments vn-gist-layout">
                <button
                  aria-pressed={{if this.expanded "false" "true"}}
                  type="button"
                  {{on "click" (fn this.setLayout "table")}}
                >{{i18n
                    "discourse_ai.summarization.topic_list_layout.button.compact"
                  }}</button>
                <button
                  aria-pressed={{if this.expanded "true" "false"}}
                  title={{i18n
                    "discourse_ai.summarization.topic_list_layout.button.expanded_description"
                  }}
                  type="button"
                  {{on "click" (fn this.setLayout "table-ai")}}
                ><span>{{dIcon "discourse-table-sparkles"}}
                    {{i18n
                      "discourse_ai.summarization.topic_list_layout.button.expanded"
                    }}</span></button>
              </div>
            {{/if}}
            {{#if this.selecting}}
              <div class="vn-selection">
                {{#if this.bulk.selected.length}}
                  <button
                    class="vn-clear"
                    type="button"
                    {{on "click" this.clearAll}}
                  >{{i18n "topics.bulk.clear_all"}}</button>
                {{else}}
                  <button
                    class="vn-select-all"
                    type="button"
                    {{on "click" this.selectAll}}
                  >{{i18n "topics.bulk.select_all"}}</button>
                {{/if}}
                <span role="status">{{i18n
                    "topics.bulk.selected_count"
                    count=this.bulk.selected.length
                  }}</span>
                {{#if
                  (and
                    this.currentUser.canManageTopic
                    this.bulk.selected.length
                    (not @reader.loading)
                  )
                }}
                  <BulkSelectTopicsDropdown
                    @afterBulkActionComplete={{this.refreshList}}
                    @bulkSelectHelper={{this.bulk}}
                    @excludedButtonIds={{this.excludedActions}}
                  />
                {{/if}}
                {{#if
                  (and
                    this.overLimit
                    (or
                      this.currentUser.canManageTopic
                      (eq this.filterType "unread")
                    )
                  )
                }}
                  <span role="status">{{i18n
                      (themePrefix "varnish.bulk_limit")
                      limit=this.bulkLimit
                    }}</span>
                {{/if}}
              </div>
            {{else if (not this.emptyFeed)}}
              <label class="vn-search">
                {{dIcon "magnifying-glass"}}
                <input
                  aria-label={{i18n (themePrefix "varnish.filter")}}
                  placeholder={{i18n (themePrefix "varnish.filter")}}
                  type="search"
                  value={{@reader.query}}
                  {{on "input" this.filter}}
                />
              </label>
            {{/if}}
            <div
              aria-busy={{@reader.loading}}
              class="vn-browser__rows"
              {{retireRead
                (unless this.selecting @reader.newFeed.retired)
                this.rows
              }}
            >
              {{#if (and this.feed @reader.showHome this.feed.hasTopics)}}
                <FeedNotices @feed={{this.feed}} />
              {{/if}}
              {{#each this.rows key="item.id" as |row|}}
                <div
                  aria-current={{if row.current "page"}}
                  class="vn-row
                    {{if this.selecting 'is-selectable'}}
                    {{if row.selected 'is-selected'}}
                    {{if this.feedReasons 'topic-list-item'}}"
                  {{observeRecommendation
                    (unless this.feedReasons this.feed.personalizedFeedTracker)
                    row.item
                  }}
                >
                  {{#if this.selecting}}
                    <label class="vn-row__check">
                      <input
                        aria-label={{row.item.title}}
                        checked={{row.selected}}
                        type="checkbox"
                        {{on "click" (fn this.toggleRow row.item)}}
                      />
                    </label>
                  {{/if}}
                  <div class="vn-row__meta">
                    {{#if row.author}}
                      <span class="vn-row__author">
                        {{dAvatar row.author imageSize="tiny"}}
                        {{row.author.username}}
                      </span>
                    {{else}}
                      <span>{{dCategoryBadge
                          row.item.category
                          hideParent=true
                          allowUncategorized=true
                        }}</span>
                    {{/if}}
                    <TopicStatus
                      @context="topic-list"
                      @disableActions={{true}}
                      @topic={{row.item}}
                    />
                    {{#if row.unread}}
                      <span
                        class="vn-row__count"
                        title={{i18n (themePrefix "varnish.unread")}}
                      >{{row.unread}}<span class="sr-only">
                          {{i18n (themePrefix "varnish.unread")}}</span></span>
                    {{/if}}
                    <span class="vn-row__replies">{{dIcon "far-comment"}}
                      {{row.item.replyCount}}<span class="sr-only">
                        {{i18n (themePrefix "varnish.replies")}}</span></span>
                    <span>{{dFormatDate row.item.bumpedAt format="tiny"}}</span>
                    {{#if this.feedReasons}}
                      <this.feedReasons @outletArgs={{hash topic=row.item}} />
                    {{/if}}
                  </div>
                  {{#if this.selecting}}
                    <span class="title">{{trustHTML row.item.fancyTitle}}</span>
                  {{else}}
                    <TopicLink
                      @topic={{row.item}}
                      {{on
                        "click"
                        (fn this.trackFeedClick row.item)
                        capture=true
                      }}
                      {{on
                        "auxclick"
                        (fn this.trackFeedClick row.item)
                        capture=true
                      }}
                    />
                  {{/if}}
                  {{#if this.expanded}}
                    {{#if row.item.ai_topic_gist}}
                      <div class="vn-row__gist">{{row.item.ai_topic_gist}}</div>
                    {{else if row.item.escapedExcerpt}}
                      <div class="vn-row__preview">{{trustHTML
                          row.item.escapedExcerpt
                        }}</div>
                    {{/if}}
                  {{/if}}
                </div>
              {{else}}
                {{#unless (or @reader.loading @reader.failed this.emptyFeed)}}<p
                  >{{i18n (themePrefix "varnish.empty")}}</p>{{/unless}}
              {{/each}}
              {{#if @reader.loading}}
                <p role="status">{{i18n (themePrefix "varnish.loading")}}</p>
              {{else if @reader.failed}}
                <button type="button" {{on "click" @reader.load}}>{{i18n
                    (themePrefix "varnish.error")
                  }}</button>
              {{else if @reader.list.canLoadMore}}
                <button type="button" {{on "click" this.loadMore}}>{{i18n
                    (themePrefix "varnish.more")
                  }}</button>
              {{/if}}
            </div>
            {{#if this.canDismiss}}
              <NewFeedDismiss
                @reader={{@reader}}
                @selected={{this.bulk.selected}}
                @unread={{eq this.filterType "unread"}}
              />
            {{/if}}
            <PaneResizer @pane="topics" @reader={{@reader}} />
          </nav>
        {{/if}}
      {{/if}}
    {{/if}}
  </template>
}
