import Component from "@glimmer/component";
import { cached } from "@glimmer/tracking";
import { action } from "@ember/object";
import { getOwner } from "@ember/owner";
import { trackedMap } from "@ember/reactive/collections";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { cancel, later, schedule } from "@ember/runloop";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import { modifier } from "ember-modifier";
import { themePrefix } from "virtual:theme";
import TopicLink from "discourse/components/topic-list/topic-link";
import TopicStatus from "discourse/components/topic-status";
import bodyClass from "discourse/helpers/body-class";
import hideApplicationSidebar from "discourse/helpers/hide-application-sidebar";
import { NotificationLevels } from "discourse/lib/notification-levels";
import { connectorsFor } from "discourse/lib/plugin-connectors";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import dCategoryBadge from "discourse/ui-kit/helpers/d-category-badge";
import dFormatDate from "discourse/ui-kit/helpers/d-format-date";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import FeedNavigation from "./feed-navigation.gjs";
import NewFeedDismiss from "./new-feed-dismiss.gjs";
import PaneResizer from "./pane-resizer.gjs";
import { FeedMethods, FeedNotices } from "./personalized-feed.gjs";
import Controls from "./reading-controls.gjs";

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
  @service site;
  @service topicTrackingState;

  get feed() {
    const { reader } = this.args;
    if (reader.browserList?.filter === "personalized") {
      return getOwner(this).lookup("controller:personalized");
    }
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

  // Never remove records from the discovery model. Core reuses it for the
  // regular table, pagination and back navigation.
  @cached
  get newFeed() {
    const { list } = this.args.reader;
    if (list?.filter?.split("/").at(-1) === "new") {
      return { retired: trackedMap() };
    }
  }

  @cached
  get rows() {
    const { reader } = this.args;
    const id = reader.topic?.id;
    if (this.newFeed) {
      // Discourse updates individual tracking records in place.
      this.topicTrackingState.get("messageCount");
    }
    return reader.visibleTopics.flatMap((item) => {
      const current = item.id === id;
      const read = this.newFeed && this.readThrough(item);
      const readThrough = !current && read;
      if (readThrough && this.newFeed.retired.get(item.id) === readThrough) {
        return [];
      }
      return [
        {
          item,
          current,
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
        {{#if (eq @reader.mode "focus")}}
          {{hideApplicationSidebar}}
          {{bodyClass "vn-focus"}}
        {{else if (eq @reader.mode "split")}}
          {{bodyClass "vn-split"}}
          {{#if @reader.showHome}}{{bodyClass "vn-home"}}{{/if}}
          <nav
            aria-label={{i18n (themePrefix "varnish.topics")}}
            class="vn-browser"
            data-new-feed={{if this.newFeed "true"}}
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
              <Controls @reader={{@reader}} />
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
            {{#unless this.emptyFeed}}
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
            {{/unless}}
            <div
              aria-busy={{@reader.loading}}
              class="vn-browser__rows"
              {{retireRead this.newFeed.retired this.rows}}
            >
              {{#if (and this.feed @reader.showHome this.feed.hasTopics)}}
                <FeedNotices @feed={{this.feed}} />
              {{/if}}
              {{#each this.rows key="item.id" as |row|}}
                <div
                  aria-current={{if row.current "page"}}
                  class="vn-row {{if this.feedReasons 'topic-list-item'}}"
                  {{observeRecommendation
                    (unless this.feedReasons this.feed.personalizedFeedTracker)
                    row.item
                  }}
                >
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
            {{#if
              (and
                this.currentUser
                this.newFeed
                this.rows.length
                (not @reader.query)
              )
            }}
              <NewFeedDismiss @reader={{@reader}} />
            {{/if}}
            <PaneResizer @pane="topics" @reader={{@reader}} />
          </nav>
        {{/if}}
      {{/if}}
    {{/if}}
  </template>
}
