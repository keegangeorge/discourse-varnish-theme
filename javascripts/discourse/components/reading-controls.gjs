import Component from "@glimmer/component";
import { themePrefix } from "virtual:theme";
import DMenu from "discourse/float-kit/components/d-menu";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

export default class ReadingControls extends Component {
  get firstTopic() {
    const { reader } = this.args;
    return reader.showDirectory && reader.currentTopicList?.topics?.[0];
  }

  get listSelected() {
    const { preference, reader } = this.args;
    return preference
      ? reader.mode === "list"
      : !reader.showHome && !reader.focused;
  }

  get layoutIcon() {
    const { reader } = this.args;
    if (reader.focused) {
      return "compress";
    }
    return reader.showHome || (reader.available && reader.mode === "split")
      ? "table-columns"
      : "list";
  }

  <template>
    <div class="vn-controls {{if @preference 'vn-layout-preference'}}">
      {{#if @preference}}
        <span>{{i18n (themePrefix "varnish.wide_layout")}}</span>
      {{else if @rail}}
        <span aria-hidden="true" class="vn-layout-icon">{{dIcon
            this.layoutIcon
          }}</span>
        <span class="vn-layout-label">{{i18n
            (themePrefix "varnish.layout_label")
          }}</span>
      {{/if}}
      <div
        aria-label={{if
          @preference
          (i18n (themePrefix "varnish.wide_layout"))
          (i18n (themePrefix "varnish.layout"))
        }}
        class="vn-segments"
        role="group"
      >
        {{#if
          (or @preference @reader.available @reader.landing this.firstTopic)
        }}
          {{#if (and (not @preference) @reader.available)}}
            <a
              href={{@reader.sourceUrl}}
              title={{i18n (themePrefix "varnish.list")}}
              {{on "click" (fn @reader.setMode "list")}}
            >{{dIcon "list"}}</a>
          {{else}}
            <button
              aria-pressed={{if this.listSelected "true" "false"}}
              title={{i18n (themePrefix "varnish.topics")}}
              type="button"
              {{on "click" (fn @reader.setMode "list")}}
            >{{dIcon "list"}}</button>
          {{/if}}
          {{#if (or @preference @reader.available @reader.landing)}}
            <button
              aria-pressed={{if (eq @reader.mode "split") "true" "false"}}
              title={{i18n (themePrefix "varnish.split")}}
              type="button"
              {{on "click" (fn @reader.setMode "split")}}
            >{{dIcon "table-columns"}}</button>
          {{else}}
            <a
              href={{this.firstTopic.lastUnreadUrl}}
              title={{i18n (themePrefix "varnish.open_split")}}
              {{on "click" (fn @reader.setMode "split")}}
            >{{dIcon "table-columns"}}</a>
          {{/if}}
        {{/if}}
        <button
          aria-label={{i18n (themePrefix "varnish.focus")}}
          aria-pressed={{if (eq @reader.mode "focus") "true" "false"}}
          title={{if
            @reader.focused
            (i18n (themePrefix "varnish.exit_focus"))
            (i18n (themePrefix "varnish.focus"))
          }}
          type="button"
          {{on
            "click"
            (if @preference (fn @reader.setMode "focus") @reader.toggleFocus)
          }}
        >{{dIcon (if @reader.focused "compress" "expand")}}</button>
      </div>
    </div>
  </template>
}

export class TopicDetails extends Component {
  get latestUrl() {
    const { topic } = this.args.reader;
    return topic.urlForPostNumber(topic.highest_post_number);
  }

  <template>
    <DMenu
      @icon="circle-info"
      @identifier="vn-details"
      @title={{i18n (themePrefix "varnish.details")}}
      @triggerClass="btn-flat"
    >
      <:content>
        <section class="vn-details">
          <h3>{{i18n (themePrefix "varnish.details")}}</h3>
          <dl>
            <dt>{{i18n (themePrefix "varnish.replies")}}</dt><dd
            >{{@reader.topic.replyCount}}</dd>
            <dt>{{i18n (themePrefix "varnish.views")}}</dt><dd
            >{{@reader.topic.views}}</dd>
            <dt>{{i18n (themePrefix "varnish.likes")}}</dt><dd
            >{{@reader.topic.like_count}}</dd>
          </dl>
          {{#if @reader.topic.details.participants.length}}
            <div
              aria-label={{i18n (themePrefix "varnish.people")}}
              class="vn-details__people"
            >
              {{#each @reader.topic.details.participants as |person|}}
                {{dAvatar person imageSize="small"}}
              {{/each}}
            </div>
          {{/if}}
          <a href={{this.latestUrl}}>{{dIcon "arrow-down"}}
            {{i18n (themePrefix "varnish.last")}}</a>
        </section>
      </:content>
    </DMenu>
  </template>
}
