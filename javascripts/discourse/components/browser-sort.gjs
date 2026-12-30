import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DMenu from "discourse/float-kit/components/d-menu";
import DDropdownMenu from "discourse/ui-kit/d-dropdown-menu";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

export default class BrowserSort extends Component {
  @service router;

  get order() {
    return this.args.reader.browserList.params?.order;
  }

  get ascending() {
    return this.args.reader.browserList.params?.ascending === "true";
  }

  get choices() {
    return ["default", "activity", "created", "posts", "views", "likes"].map(
      (key) => ({
        key,
        label:
          key === "posts"
            ? i18n("replies")
            : i18n(`category.sort_options.${key}`),
        active: key === (this.order || "default"),
      })
    );
  }

  @action
  async sort(key, close) {
    const { reader } = this.args;
    const order = key === "default" ? undefined : key;
    const ascending = order && this.order === order && !this.ascending;
    await close();
    if (reader.topic) {
      // On a discussion the URL belongs to the post, not the retained list.
      return reader.reloadList(order, ascending);
    }
    return this.router.replaceWith({
      queryParams: { order: order ?? null, ascending: ascending || null },
    });
  }

  <template>
    <DMenu
      @icon={{if this.ascending "arrow-up-wide-short" "arrow-down-wide-short"}}
      @identifier="vn-sort"
      @title={{i18n "search.sort_by"}}
      @triggerClass={{if this.order "btn-flat is-sorted" "btn-flat"}}
    >
      <:content as |menu|>
        <DDropdownMenu as |dropdown|>
          {{#each this.choices as |choice|}}
            <dropdown.item>
              <button
                aria-pressed={{if choice.active "true" "false"}}
                class="btn btn-transparent vn-sort-option"
                data-order={{choice.key}}
                type="button"
                {{on "click" (fn this.sort choice.key menu.close)}}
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
      </:content>
    </DMenu>
  </template>
}
