import Component from "@glimmer/component";
import { service } from "@ember/service";
import { themePrefix } from "virtual:theme";
import DMenu from "discourse/float-kit/components/d-menu";
import dAvatar from "discourse/ui-kit/helpers/d-avatar";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

export default class ReadingControls extends Component {
  @service discovery;

  get firstTopic() {
    return this.discovery.currentTopicList?.topics?.[0];
  }

  get latestUrl() {
    const { topic } = this.args.reader;
    return topic.urlForPostNumber(topic.highest_post_number);
  }

  <template>
    {{#if (or @reader.available @reader.landing this.firstTopic)}}
      <div class="vn-controls">
        <div
          aria-label={{i18n (themePrefix "varnish.layout")}}
          class="vn-segments"
          role="group"
        >
          {{#if @reader.available}}
            <a
              href={{@reader.sourceUrl}}
              title={{i18n (themePrefix "varnish.list")}}
              {{on "click" (fn @reader.setMode "list")}}
            >{{dIcon "list"}}</a>
          {{else}}
            <button
              aria-pressed={{if @reader.showHome "false" "true"}}
              title={{i18n (themePrefix "varnish.topics")}}
              type="button"
              {{on "click" (fn @reader.setMode "list")}}
            >{{dIcon "list"}}</button>
          {{/if}}
          {{#if (or @reader.available @reader.landing)}}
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
          {{#if @reader.available}}
            <button
              aria-pressed={{if (eq @reader.mode "focus") "true" "false"}}
              title={{i18n (themePrefix "varnish.focus")}}
              type="button"
              {{on "click" (fn @reader.setMode "focus")}}
            >{{dIcon "expand"}}</button>
          {{else if (and this.firstTopic (not @reader.showHome))}}
            <a
              href={{this.firstTopic.lastUnreadUrl}}
              title={{i18n (themePrefix "varnish.open_focus")}}
              {{on "click" (fn @reader.setMode "focus")}}
            >{{dIcon "expand"}}</a>
          {{/if}}
        </div>
        {{#if @reader.topic}}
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
        {{/if}}
      </div>
    {{/if}}
  </template>
}
