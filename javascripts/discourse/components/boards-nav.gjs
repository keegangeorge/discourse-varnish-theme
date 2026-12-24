import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import didUpdate from "@ember/render-modifiers/modifiers/did-update";
import { themePrefix } from "virtual:theme";
import { ajax } from "discourse/lib/ajax";
import getURL from "discourse/lib/get-url";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

// Store only numeric IDs, scoped to this site and member. Always resolve
// labels and URLs from the currently authorized Boards listing.
export default class BoardsNav extends Component {
  @tracked directory = [];
  @tracked loading = false;
  @tracked failed = false;
  @tracked query = "";
  @tracked pinned = this.readIds("pins");
  @tracked recent = this.readIds("recent");
  @tracked showArchive = false;

  #generation = 0;

  get reader() {
    return this.args.reader;
  }

  get model() {
    return this.reader.boardRoute.attributes;
  }

  get boards() {
    return Array.isArray(this.model) ? this.model : this.directory;
  }

  get isDirectory() {
    return Array.isArray(this.model);
  }

  get directoryUrl() {
    return getURL("/boards");
  }

  get groups() {
    const term = this.query.trim().toLocaleLowerCase();
    const groups = [];
    const items = new Map(this.boards.map((board) => [board.id, board]));
    const add = (label, boards) => {
      if (!boards.length) {
        return;
      }
      groups.push({
        key: label,
        archive: label === "archived",
        title: i18n(themePrefix(`varnish_context.${label}`)),
        items: boards.map((board) => {
          const name = board.unicode_name || board.name;
          const pinned = this.pinned.includes(board.id);
          items.delete(board.id);
          return {
            id: board.id,
            name,
            pinned,
            current: this.model?.board?.id === board.id,
            href: getURL(`/boards/${board.slug}/${board.id}`),
            icon: board.archived ? "box-archive" : "table-columns",
            pinLabel: i18n(
              themePrefix(
                pinned ? "varnish_context.unpin" : "varnish_context.pin"
              ),
              { name }
            ),
          };
        }),
      });
    };
    if (term) {
      add(
        "matches",
        this.boards.filter((b) =>
          (b.unicode_name || b.name).toLocaleLowerCase().includes(term)
        )
      );
    } else {
      add("pinned", this.pinned.map((id) => items.get(id)).filter(Boolean));
      add(
        "recent",
        this.recent
          .map((id) => items.get(id))
          .filter(Boolean)
          .slice(0, 5)
      );
      add(
        "open_boards",
        [...items.values()].filter((b) => !b.archived)
      );
      add(
        "archived",
        [...items.values()].filter((b) => b.archived)
      );
    }
    return groups;
  }

  @action
  toggleArchive() {
    this.showArchive = !this.showArchive;
  }

  key(kind) {
    return `boards:${getURL("/")}:${this.reader.user?.id || 0}:${kind}`;
  }

  readIds(kind) {
    const ids = this.reader.preferences.getObject(this.key(kind));
    return Array.isArray(ids) ? ids.filter(Number.isSafeInteger) : [];
  }

  save(kind, ids) {
    if (!this.reader.user) {
      return;
    }
    try {
      this.reader.preferences.setObject({ key: this.key(kind), value: ids });
    } catch {
      // Storage can be disabled or full. The current session still works.
    }
  }

  @action
  async refresh() {
    const generation = ++this.#generation;
    this.query = "";
    this.showArchive = false;
    this.failed = this.loading = false;
    const id = this.model?.board?.id;
    if (!id) {
      return;
    }
    this.recent = [id, ...this.recent.filter((item) => item !== id)].slice(
      0,
      12
    );
    this.save("recent", this.recent);
    this.directory = [];
    this.loading = true;
    try {
      const result = await ajax("/boards/api/boards.json");
      if (!this.isDestroying && generation === this.#generation) {
        this.directory = result.boards;
      }
    } catch {
      if (!this.isDestroying && generation === this.#generation) {
        this.failed = true;
      }
    } finally {
      if (!this.isDestroying && generation === this.#generation) {
        this.loading = false;
      }
    }
  }

  @action
  filter(event) {
    this.query = event.target.value;
  }

  @action
  pin(id) {
    this.pinned = this.pinned.includes(id)
      ? this.pinned.filter((item) => item !== id)
      : [...this.pinned, id];
    this.save("pins", this.pinned);
  }

  <template>
    <div
      class="vn-boards-nav"
      {{didInsert this.refresh}}
      {{didUpdate this.refresh this.model}}
    >
      {{#unless this.isDirectory}}
        <label class="vn-search">
          {{dIcon "magnifying-glass"}}
          <input
            aria-label={{i18n (themePrefix "varnish_context.find_board")}}
            placeholder={{i18n (themePrefix "varnish_context.find_board")}}
            type="search"
            value={{this.query}}
            {{on "input" this.filter}}
          />
        </label>
      {{/unless}}
      <div class="vn-context__scroll">
        <section>
          <a
            aria-current={{if this.isDirectory "page"}}
            class="vn-nav-link"
            href={{this.directoryUrl}}
          >{{dIcon "layer-group"}}{{i18n
              (themePrefix "varnish_context.board_directory")
            }}</a>
        </section>
        {{#if this.loading}}
          <p role="status">{{i18n "loading"}}</p>
        {{else if this.failed}}
          <p role="status">{{i18n
              (themePrefix "varnish_context.unavailable")
            }}</p>
          <button
            class="vn-nav-link"
            type="button"
            {{on "click" this.refresh}}
          >{{dIcon "rotate-right"}}{{i18n
              (themePrefix "varnish_context.retry")
            }}</button>
        {{else}}
          {{#each this.groups key="key" as |group|}}
            <section>
              {{#if group.archive}}
                <button
                  aria-expanded={{if this.showArchive "true" "false"}}
                  class="vn-nav-link"
                  type="button"
                  {{on "click" this.toggleArchive}}
                >{{dIcon "box-archive"}}{{group.title}}<small
                  >{{group.items.length}}</small>{{dIcon
                    (if this.showArchive "chevron-up" "chevron-down")
                  }}</button>
              {{else}}
                <h3>{{group.title}}</h3>
              {{/if}}
              {{#if (or (not group.archive) this.showArchive)}}
                {{#each group.items key="id" as |board|}}
                  <div class="vn-board-row">
                    <a
                      aria-current={{if board.current "page"}}
                      class="vn-nav-link"
                      href={{board.href}}
                    >{{dIcon board.icon}}<span>{{board.name}}</span></a>
                    {{#if @reader.user}}
                      <button
                        aria-label={{board.pinLabel}}
                        aria-pressed={{if board.pinned "true" "false"}}
                        class="vn-pin"
                        title={{board.pinLabel}}
                        type="button"
                        {{on "click" (fn this.pin board.id)}}
                      >{{dIcon "thumbtack"}}</button>
                    {{/if}}
                  </div>
                {{/each}}
              {{/if}}
            </section>
          {{else}}
            <p role="status">{{#if this.query}}{{i18n
                  (themePrefix "varnish_context.no_matches")
                }}{{else}}{{i18n
                  (themePrefix "varnish_context.no_boards")
                }}{{/if}}</p>
          {{/each}}
        {{/if}}
      </div>
    </div>
  </template>
}
