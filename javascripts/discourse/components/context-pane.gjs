import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { registerDestructor } from "@ember/destroyable";
import { action } from "@ember/object";
import { getOwner } from "@ember/owner";
import { themePrefix } from "virtual:theme";
import bodyClass from "discourse/helpers/body-class";
import getURL from "discourse/lib/get-url";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import BoardsNav from "./boards-nav.gjs";

function label(key, options) {
  return i18n(themePrefix(`varnish_context.${key}`), options);
}

export default class ContextPane extends Component {
  @tracked width = window.innerWidth;
  @tracked override;

  constructor() {
    super(...arguments);
    const resize = () => (this.width = window.innerWidth);
    window.addEventListener("resize", resize);
    registerDestructor(this, () =>
      window.removeEventListener("resize", resize)
    );
  }

  get reader() {
    return this.args.reader;
  }

  get scope() {
    return this.reader.context;
  }

  get title() {
    return label(this.scope);
  }

  get collapseKey() {
    return `${this.scope}:${this.reader.boardRoute?.attributes?.board?.id || "index"}`;
  }

  get collapsed() {
    if (this.override?.key === this.collapseKey) {
      return this.override.collapsed;
    }
    // The board directory always starts open. Leave space for each column
    // plus the rail, switcher, gutters and board actions in the viewer.
    const model = this.reader.boardRoute?.attributes;
    return Boolean(
      model?.board &&
      this.width < Math.max(1280, 364 + (model.columns?.length || 0) * 266)
    );
  }

  get toggleLabel() {
    return label(this.collapsed ? "expand" : "collapse", { name: this.title });
  }

  get showBack() {
    return (
      this.reader.sourceUrl !== getURL("/latest") ||
      !["shortcuts", "community"].includes(this.scope)
    );
  }

  get search() {
    return (
      this.scope === "search" &&
      getOwner(this).lookup("controller:full-page-search")
    );
  }

  get types() {
    const icons = {
      topics_posts: "comments",
      categories_tags: "tags",
      users: "users",
    };
    return this.search.searchTypes.map(({ id, name }) => ({
      id,
      name,
      icon: icons[id] || "magnifying-glass",
    }));
  }

  get groups() {
    const { user, siteSettings: settings, router } = this.reader;
    const groups = [];
    const add = (title, links) => {
      const items = links.filter(Boolean);
      if (items.length) {
        groups.push({ title: title && label(title), items });
      }
    };
    const link = (key, icon, path, ...routes) => ({
      name: label(key),
      icon,
      href: getURL(path),
      active: Boolean(this.reader.onRoute(...routes)),
    });
    const personal = (key, icon, suffix) => ({
      name: label(key),
      icon,
      href: `${user.path}/${suffix}`,
    });
    const community = () => [
      settings.enable_user_directory &&
        (user || !settings.hide_user_profiles_from_public) &&
        link("directory", "users", "/u", "users"),
      settings.enable_group_directory &&
        link("groups", "user-group", "/g", "groups", "group"),
      settings.enable_badges &&
        link("badges", "certificate", "/badges", "badges", "badges.show"),
      link("about", "circle-info", "/about", "about"),
      settings.rename_faq_to_guidelines && !settings.faq_url
        ? link("guidelines", "book-open", "/guidelines", "guidelines")
        : link("faq", "book-open", "/faq", "faq", "guidelines"),
    ];
    const forum = () => [
      link("latest", "layer-group", "/latest"),
      link("categories", "list", "/categories"),
      settings.tagging_enabled && link("tags", "tags", "/tags"),
      link("search", "magnifying-glass", "/search"),
    ];
    const profile = () => [
      personal("account", "user", "summary"),
      personal("notifications", "bell", "notifications"),
      user.can_send_private_messages &&
        personal("messages", "envelope", "messages"),
      personal("bookmarks", "bookmark", "activity/bookmarks"),
      user.can_create_topic &&
        personal("drafts", "file-pen", "activity/drafts"),
      personal("preferences", "gear", "preferences"),
    ];
    switch (this.scope) {
      case "community":
        add(null, community());
        add("forum", forum());
        break;
      case "search": {
        const recent = user?.recent_searches || [];
        add(
          "recent_searches",
          recent
            .filter((term) => typeof term === "string" && term.trim())
            .slice(0, 6)
            .map((term) => ({
              name: term,
              href: getURL(`/search?q=${encodeURIComponent(term)}`),
              icon: "clock-rotate-left",
            }))
        );
        add("community", community());
        break;
      }
      case "messages":
        add(null, [
          personal("inbox", "inbox", "messages"),
          personal("new", "envelope", "messages/new"),
          personal("unread", "bell", "messages/unread"),
          personal("sent", "paper-plane", "messages/sent"),
          personal("archived", "box-archive", "messages/archive"),
        ]);
        break;
      case "review": {
        const controller = getOwner(this).lookup("controller:review.index");
        const icons = {
          pending: "clock",
          all: "layer-group",
          reviewed: "circle-check",
        };
        add(
          "queue",
          controller.statuses.map(({ id, name }) => ({
            name,
            icon: icons[id] || "flag",
            href: getURL(`/review?status=${id}`),
            active:
              router.currentRouteName === "review.index" &&
              (router.currentRoute.queryParams.status || "pending") === id,
          }))
        );
        add(null, [
          link("by_topic", "comments", "/review/topics", "review.topics"),
          user.admin &&
            link("settings", "gear", "/review/settings", "review.settings"),
        ]);
        break;
      }
      default:
        if (user) {
          add("personal", profile());
        }
        add("forum", forum());
        add("community", community());
    }
    return groups;
  }

  @action
  toggle() {
    this.override = { key: this.collapseKey, collapsed: !this.collapsed };
  }

  <template>
    {{bodyClass "vn-context-layout"}}
    {{#if this.collapsed}}{{bodyClass "vn-context-closed"}}{{/if}}
    <nav aria-label={{this.title}} class="vn-context">
      <div class="vn-context__heading">
        {{#unless this.collapsed}}<h2>{{this.title}}</h2>{{/unless}}
        <button
          aria-expanded={{if this.collapsed "false" "true"}}
          aria-label={{this.toggleLabel}}
          class="vn-context__toggle"
          title={{this.toggleLabel}}
          type="button"
          {{on "click" this.toggle}}
        >
          {{dIcon (if this.collapsed "angles-right" "angles-left")}}
        </button>
      </div>
      {{#if @reader.boardRoute}}
        <BoardsNav @reader={{@reader}} />
      {{else if (not this.collapsed)}}
        <div class="vn-context__scroll">
          {{#if this.search}}
            <section>
              <h3>{{i18n (themePrefix "varnish_context.search_in")}}</h3>
              {{#each this.types as |type|}}
                <button
                  aria-pressed={{if
                    (eq this.search.activeSearchType type.id)
                    "true"
                    "false"
                  }}
                  class="vn-nav-link"
                  type="button"
                  {{on "click" (fn this.search.setSearchType type.id)}}
                >{{dIcon type.icon}}{{type.name}}</button>
              {{/each}}
            </section>
          {{/if}}
          {{#each this.groups as |group|}}
            <section>
              {{#if group.title}}<h3>{{group.title}}</h3>{{/if}}
              {{#each group.items as |item|}}
                <a
                  aria-current={{if item.active "page"}}
                  class="vn-nav-link"
                  href={{item.href}}
                >{{dIcon item.icon}}<span>{{item.name}}</span></a>
              {{/each}}
            </section>
          {{/each}}
          {{#if this.showBack}}
            <section>
              <a class="vn-nav-link" href={{@reader.sourceUrl}}>{{dIcon
                  "arrow-left"
                }}{{i18n (themePrefix "varnish_context.back")}}</a>
            </section>
          {{/if}}
        </div>
      {{/if}}
    </nav>
  </template>
}
