import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { themePrefix } from "virtual:theme";
import { debounce } from "discourse/lib/decorators";
import getURL from "discourse/lib/get-url";
import Category from "discourse/models/category";
import dCategoryBadge from "discourse/ui-kit/helpers/d-category-badge";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import FeedNavigation from "./feed-navigation.gjs";
import PaneResizer from "./pane-resizer.gjs";

// Core keeps the full table, bulk actions and sorting. Don't put a second
// copy of that table in the browser, or load an unrelated feed on PMs.
export default class BrowsePane extends Component {
  @service discovery;

  @tracked query = "";
  @tracked matches;
  all = getURL("/categories");

  get categories() {
    if (this.matches) {
      return this.matches;
    }
    const term = this.query.trim().toLocaleLowerCase();
    return this.args.reader.categories
      .filter((c) =>
        term ? c.name.toLocaleLowerCase().includes(term) : !c.parent_category_id
      )
      .slice(0, 60);
  }

  @action
  filter(event) {
    this.query = event.target.value;
    this.matches = undefined;
    if (this.args.reader.site.lazy_load_categories) {
      this.searchDirectory();
    }
  }

  // The category index is paginated on lazy sites. Like the core picker,
  // search on demand rather than downloading every page on first visit.
  @debounce(250)
  async searchDirectory() {
    const term = this.query.trim();
    if (!term || this.isDestroying) {
      return;
    }

    const { reader } = this.args;
    try {
      const { categories } = await Category.asyncSearch(term, {
        includeAncestors: true,
        includeUncategorized: reader.siteSettings.allow_uncategorized_topics,
        limit: 60,
      });
      if (!this.isDestroying && term === this.query.trim()) {
        this.matches = reader.visibleCategories(categories);
      }
    } catch {
      // Keep filtering the categories already available locally.
    }
  }

  <template>
    <nav
      aria-label={{i18n (themePrefix "varnish.categories")}}
      class="vn-index"
    >
      <div class="vn-browser__heading">
        <a href={{this.all}}>{{i18n (themePrefix "varnish.categories")}}</a>
      </div>
      <FeedNavigation @reader={{@reader}} />
      <label class="vn-search">
        {{dIcon "magnifying-glass"}}
        <input
          aria-label={{i18n (themePrefix "varnish.find_category")}}
          placeholder={{i18n (themePrefix "varnish.find_category")}}
          type="search"
          value={{this.query}}
          {{on "input" this.filter}}
        />
      </label>
      <div class="vn-browser__rows">
        {{#each this.categories key="id" as |category|}}
          <a
            aria-current={{if
              (eq category.id this.discovery.category.id)
              "page"
            }}
            href={{category.url}}
          >{{dCategoryBadge category allowUncategorized=true}}</a>
        {{else}}
          <p>{{i18n (themePrefix "varnish.no_categories")}}</p>
        {{/each}}
        <a href={{this.all}}>{{i18n
            (themePrefix "varnish.all_categories")
          }}{{dIcon "arrow-right"}}</a>
      </div>
      <PaneResizer @pane="browse" @reader={{@reader}} />
    </nav>
  </template>
}
