import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DTooltip from "discourse/float-kit/components/d-tooltip";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

export class FeedMethods extends Component {
  @service router;

  // The plugin refreshes its current route after saving. When reading a
  // topic, return to the feed first, just like choosing another feed tab.
  @action
  async change(callback, method) {
    if (method && method === this.args.feed.recommendationMethod) {
      return;
    }
    if (this.router.currentRouteName !== "personalized") {
      await this.router.transitionTo("personalized");
    }
    return callback(method);
  }

  <template>
    {{#if (or @feed.canChooseMethod @feed.canTuneFeed)}}
      <div class="vn-feed-methods">
        {{#if @feed.canChooseMethod}}
          <div
            aria-label={{i18n "personalized_feed.method.label"}}
            class="vn-segments"
            role="group"
          >
            {{#each @feed.recommendationMethods as |method|}}
              <button
                aria-pressed={{if
                  (eq @feed.recommendationMethod method.value)
                  "true"
                  "false"
                }}
                disabled={{method.disabled}}
                type="button"
                {{on "click" (fn this.change @feed.selectMethod method.value)}}
              >{{method.label}}</button>
            {{/each}}
          </div>
          <DTooltip @content={{i18n "personalized_feed.method.description"}}>
            <:trigger>
              <button
                aria-label={{i18n "personalized_feed.method.about"}}
                type="button"
              >{{dIcon "circle-info"}}</button>
            </:trigger>
          </DTooltip>
        {{/if}}
        {{#if @feed.canTuneFeed}}
          <button
            aria-label={{i18n "personalized_feed.tune"}}
            title={{i18n "personalized_feed.tune"}}
            type="button"
            {{on "click" (fn this.change @feed.tuneFeed null)}}
          >{{dIcon "sliders"}}{{#unless @feed.canChooseMethod}}{{i18n
                "personalized_feed.tune_short"
              }}{{/unless}}</button>
        {{/if}}
      </div>
    {{/if}}
  </template>
}

export const FeedNotices = <template>
  {{#if @feed.personalizedFeedTracker.lastDismissed}}
    <div class="vn-feed-notice" role="status">
      {{i18n "personalized_feed.dismissed"}}
      <button type="button" {{on "click" @feed.undoDismiss}}>{{i18n
          "personalized_feed.undo"
        }}</button>
    </div>
  {{/if}}
  {{#if @feed.fallbackNotice}}
    <div class="vn-feed-notice" role="status">
      {{i18n @feed.fallbackNotice}}
      {{#if @feed.recommendationsReady}}
        <button type="button" {{on "click" @feed.showRecommendations}}>{{i18n
            "personalized_feed.fallback.show"
          }}</button>
      {{else if @feed.canRetryPreparation}}
        <button
          disabled={{@feed.retryingPreparation}}
          type="button"
          {{on "click" @feed.retryPreparation}}
        >{{i18n "personalized_feed.retry_preparation"}}</button>
      {{/if}}
    </div>
  {{/if}}
</template>;
