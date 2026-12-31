import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { schedule } from "@ember/runloop";
import { service } from "@ember/service";
import { themePrefix } from "virtual:theme";
import DMenu from "discourse/float-kit/components/d-menu";
import DDropdownMenu from "discourse/ui-kit/d-dropdown-menu";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import { navigateMenu } from "../lib/navigate-menu.js";
import { BROWSER_ORDERS, supportsBrowserSort } from "../lib/reader.js";

// The preview preference belongs to Discourse AI. Keep the picker available
// on topic routes using the source list, even when suggested topics lack gists.
export class PreviewMenu extends Component {
  get options() {
    const base = "discourse_ai.summarization.topic_list_layout.button";
    return [
      {
        value: "table",
        icon: "discourse-table",
        label: i18n(`${base}.compact`),
        active: !this.args.expanded,
      },
      {
        value: "table-ai",
        icon: "discourse-table-sparkles",
        label: i18n(`${base}.expanded`),
        description: i18n(`${base}.expanded_description`),
        active: this.args.expanded,
      },
    ];
  }

  @action
  choose(value, close) {
    this.args.gists.setPreference(value);
    close();
  }

  <template>
    <DMenu
      @ariaLabel={{i18n (themePrefix "varnish.previews")}}
      @autofocus={{true}}
      @identifier="vn-previews"
      @placement="bottom-end"
      @title={{i18n (themePrefix "varnish.previews")}}
      @triggerClass="btn-flat vn-gist-layout"
    >
      <:trigger>
        {{dIcon (if @expanded "discourse-table-sparkles" "discourse-table")}}
        {{dIcon "angle-down"}}
      </:trigger>
      <:content as |menu|>
        <DDropdownMenu
          class="vn-preview-menu"
          {{on "keydown" navigateMenu}}
          as |dropdown|
        >
          {{#each this.options as |option|}}
            <dropdown.item>
              <button
                aria-pressed={{if option.active "true" "false"}}
                class="btn btn-transparent"
                type="button"
                {{on "click" (fn this.choose option.value menu.close)}}
              >
                {{dIcon option.icon}}
                <span>{{option.label}}{{#if option.description}}<small
                    >{{option.description}}</small>{{/if}}</span>
                {{#if option.active}}{{dIcon "check"}}{{/if}}
              </button>
            </dropdown.item>
          {{/each}}
        </DDropdownMenu>
      </:content>
    </DMenu>
  </template>
}

// This component is mounted inside the popover so the subpage resets on close.
class ViewOptions extends Component {
  @service router;

  @tracked sorting = false;

  get order() {
    return this.args.reader.browserList.params?.order;
  }

  get ascending() {
    return this.args.reader.browserList.params?.ascending === "true";
  }

  get choices() {
    return BROWSER_ORDERS.map((key) => ({
      key,
      label:
        key === "posts"
          ? i18n("replies")
          : i18n(`category.sort_options.${key}`),
      active: key === (this.order || "default"),
    }));
  }

  get currentSort() {
    return this.choices.find((choice) => choice.active)?.label;
  }

  @action
  switchPage(sorting, event) {
    const menu = event.currentTarget.closest(".dropdown-menu");
    this.sorting = sorting;
    schedule("afterRender", () => {
      menu
        .querySelector(
          sorting ? ".vn-sort-option[aria-pressed=true]" : ".vn-sort-trigger"
        )
        ?.focus();
    });
  }

  @action
  selectTopics() {
    this.args.close();
    this.args.bulk.toggleBulkSelect();
  }

  @action
  async sort(key) {
    const { reader } = this.args;
    const order = key === "default" ? undefined : key;
    const ascending = order && this.order === order && !this.ascending;
    await this.args.close();
    if (reader.topic) {
      // On a discussion the URL belongs to the post, not the retained list.
      return reader.reloadList(order, ascending);
    }
    return this.router.replaceWith({
      queryParams: { order: order ?? null, ascending: ascending || null },
    });
  }

  <template>
    <DDropdownMenu
      class="vn-view-menu"
      {{on "keydown" navigateMenu}}
      as |dropdown|
    >
      {{#if (or this.sorting (not @bulk))}}
        {{#if @bulk}}
          <dropdown.item>
            <button
              class="btn btn-transparent vn-sort-back"
              type="button"
              {{on "click" (fn this.switchPage false)}}
            >
              {{dIcon "arrow-left"}}{{i18n (themePrefix "varnish.view")}}
            </button>
          </dropdown.item>
        {{/if}}
        {{#each this.choices as |choice|}}
          <dropdown.item>
            <button
              aria-pressed={{if choice.active "true" "false"}}
              class="btn btn-transparent vn-sort-option"
              data-order={{choice.key}}
              type="button"
              {{on "click" (fn this.sort choice.key)}}
            >
              {{choice.label}}
              {{#if choice.active}}
                {{#if this.order}}
                  {{dIcon (if this.ascending "arrow-up" "arrow-down")}}
                  <span class="sr-only">{{i18n
                      (if
                        this.ascending
                        "category.sort_ascending"
                        "category.sort_descending"
                      )
                    }}</span>
                {{else}}
                  {{dIcon "check"}}
                {{/if}}
              {{/if}}
            </button>
          </dropdown.item>
        {{/each}}
      {{else}}
        {{#if @canSort}}
          <dropdown.item>
            <button
              class="btn btn-transparent vn-sort-trigger"
              type="button"
              {{on "click" (fn this.switchPage true)}}
            >
              {{dIcon
                (if
                  this.ascending "arrow-up-wide-short" "arrow-down-wide-short"
                )
              }}
              {{i18n "search.sort_by"}}
              <span>{{this.currentSort}}</span>
              {{dIcon "angle-right"}}
            </button>
          </dropdown.item>
        {{/if}}
        <dropdown.item>
          <button
            class="btn btn-transparent vn-bulk-toggle"
            type="button"
            {{on "click" this.selectTopics}}
          >
            {{dIcon "list-check"}}{{i18n (themePrefix "varnish.select_topics")}}
          </button>
        </dropdown.item>
      {{/if}}
    </DDropdownMenu>
  </template>
}

export default class BrowserView extends Component {
  // Changing a query-based plugin feed's order can unset its active filter.
  // Leave the native order intact instead of showing a misleading Default.
  get canSort() {
    return supportsBrowserSort(this.args.reader.browserList);
  }

  <template>
    {{#if (or @bulk this.canSort)}}
      <DMenu
        @autofocus={{true}}
        @disabled={{@reader.loading}}
        @identifier="vn-view"
        @placement="bottom-end"
        @triggerClass="btn-flat vn-feed-trigger"
      >
        <:trigger>
          {{#if (and this.canSort @reader.browserList.params.order)}}
            {{dIcon
              (if
                (eq @reader.browserList.params.ascending "true")
                "arrow-up-wide-short"
                "arrow-down-wide-short"
              )
            }}
          {{/if}}
          <span>{{i18n (themePrefix "varnish.view")}}</span>{{dIcon
            "angle-down"
          }}
        </:trigger>
        <:content as |menu|>
          <ViewOptions
            @bulk={{@bulk}}
            @canSort={{this.canSort}}
            @close={{menu.close}}
            @reader={{@reader}}
          />
        </:content>
      </DMenu>
    {{/if}}
  </template>
}
