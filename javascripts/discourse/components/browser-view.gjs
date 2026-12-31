import Component from "@glimmer/component";
import { action } from "@ember/object";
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
        description: i18n(themePrefix("varnish.without_summaries")),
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

  get triggerLabel() {
    return i18n(themePrefix("varnish.previews"), {
      layout: this.options.find((option) => option.active).label,
    });
  }

  @action
  choose(value, close) {
    this.args.gists.setPreference(value);
    close();
  }

  <template>
    <DMenu
      @ariaLabel={{this.triggerLabel}}
      @autofocus={{true}}
      @identifier="vn-previews"
      @placement="bottom-end"
      @title={{this.triggerLabel}}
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
                <span>
                  {{option.label}}
                  <small>{{option.description}}</small>
                </span>
                {{#if option.active}}{{dIcon "check"}}{{/if}}
              </button>
            </dropdown.item>
          {{/each}}
        </DDropdownMenu>
      </:content>
    </DMenu>
  </template>
}

class SortOptions extends Component {
  @service router;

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
      class="vn-sort-menu"
      {{on "keydown" navigateMenu}}
      as |dropdown|
    >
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
    {{#if this.canSort}}
      <DMenu
        @autofocus={{true}}
        @disabled={{@reader.loading}}
        @identifier="vn-sort"
        @placement="bottom-end"
        @triggerClass="btn-flat vn-feed-trigger"
      >
        <:trigger>
          {{#if @reader.browserList.params.order}}
            {{dIcon
              (if
                (eq @reader.browserList.params.ascending "true")
                "arrow-up-wide-short"
                "arrow-down-wide-short"
              )
            }}
          {{/if}}
          <span>{{i18n (themePrefix "varnish.sort")}}</span>{{dIcon
            "angle-down"
          }}
        </:trigger>
        <:content as |menu|>
          <SortOptions @close={{menu.close}} @reader={{@reader}} />
        </:content>
      </DMenu>
    {{/if}}
  </template>
}
