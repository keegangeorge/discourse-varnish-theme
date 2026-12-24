import Component from "@glimmer/component";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { service } from "@ember/service";
import { themePrefix } from "virtual:theme";
import TopicLink from "discourse/components/topic-list/topic-link";
import TopicStatus from "discourse/components/topic-status";
import bodyClass from "discourse/helpers/body-class";
import hideApplicationSidebar from "discourse/helpers/hide-application-sidebar";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import dCategoryBadge from "discourse/ui-kit/helpers/d-category-badge";
import dFormatDate from "discourse/ui-kit/helpers/d-format-date";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import FeedNavigation from "./feed-navigation.gjs";
import Controls from "./reading-controls.gjs";

export default class TopicBrowser extends Component {
  @service currentUser;
  @service composer;
  @service site;

  get rows() {
    const { reader } = this.args;
    const id = reader.topic?.id;
    return reader.visibleTopics.map((item) => ({
      item,
      current: item.id === id,
      // Keep subcategory badges when viewing a parent category.
      author:
        reader.sourceCategory && reader.sourceCategory.id === item.category?.id
          ? item.creator
          : null,
    }));
  }

  get canCreate() {
    return (
      !this.args.reader.showHome &&
      this.currentUser?.can_create_topic &&
      !this.site.isReadOnly
    );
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
            <div aria-busy={{@reader.loading}} class="vn-browser__rows">
              {{#each this.rows key="item.id" as |row|}}
                <div aria-current={{if row.current "page"}} class="vn-row">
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
                    {{#if row.item.unread_posts}}
                      <span
                        class="vn-row__count"
                        title={{i18n (themePrefix "varnish.unread")}}
                      >{{row.item.unread_posts}}<span class="sr-only">
                          {{i18n (themePrefix "varnish.unread")}}</span></span>
                    {{/if}}
                    <span class="vn-row__replies">{{dIcon "far-comment"}}
                      {{row.item.replyCount}}<span class="sr-only">
                        {{i18n (themePrefix "varnish.replies")}}</span></span>
                    <span>{{dFormatDate row.item.bumpedAt format="tiny"}}</span>
                  </div>
                  <TopicLink @topic={{row.item}} />
                </div>
              {{else}}
                {{#unless @reader.loading}}{{#unless @reader.failed}}<p>{{i18n
                        (themePrefix "varnish.empty")
                      }}</p>{{/unless}}{{/unless}}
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
          </nav>
        {{/if}}
      {{/if}}
    {{/if}}
  </template>
}
