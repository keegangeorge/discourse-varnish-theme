# Varnish for Discourse

A standalone Discourse theme with a split topic reader, a distraction-free focus mode and seven light/dark accent pairs. No server plugin, external font service or demo data required.

![Varnish in action: switching topics, opening focus mode, changing colors, replying inline and reading on mobile](https://raw.githubusercontent.com/keegangeorge/discourse-varnish-theme/media/varnish-preview.webp)

[Download the 45-second tour](https://raw.githubusercontent.com/keegangeorge/discourse-varnish-theme/media/varnish-tour.mp4) (MP4, 1080p, 60 fps, 12.5 MB)

## Install

1. In **Admin → Appearance → Themes & components**, install a theme from a Git repository. Paste `https://github.com/keegangeorge/discourse-varnish-theme` and preview the theme before enabling it. If you built the ZIP locally, you can upload it instead.
2. Use Discourse's sidebar navigation for the collapsible rail and palette menu. In **Admin → Appearance → Color palettes**, open the `…` menu on each Varnish palette and choose **Allow users to select**. Include both the light and Dark entries for every accent you offer (14 entries for all seven). Skip entries already marked **User selectable**. Discourse ignores saved non-default palettes on reload if they're not user selectable.
3. Optional: set `interface_color_selector` to `sidebar_footer` to show Discourse's Light / Dark / Auto control alongside the palette. This is a site setting, separate from the accent.

Indigo is the default. Blue, Green, Orange, Pink, Purple and Graphite are also included. Like Horizon, Varnish pairs a palette with its ` Dark` counterpart and uses Discourse's color-scheme cookies and stylesheet endpoint. The choice is local to the browser. Keep the paired names together if editing them.

## Reading

- On screens at least 68rem wide, Home (when set to Latest), Latest, New, Unread, Unseen, Hot and Top open with the topic browser beside Discourse’s welcome and search banner. Up to six nonempty top-level categories appear below search. No topic is selected or marked read. The banner respects search permissions; turning off `enable_welcome_banner` leaves a simple heading instead. Select a topic to open the actual discussion at Discourse's normal reading position. Only the discussion animates when you change topics.
- The middle pane holds the native category and tag pickers and feed links, including Hot, New counts, unified New subsets and the Top period chooser when available. Hover over or tab into the sidebar to find **Layout** just above the palette. The collapsed sidebar shows the current layout icon. If you hide the sidebar, the layout buttons move to the header. The list button restores the standard table, including sorting and bulk actions. The full forum table, tag listings and custom discovery queries have a filterable category directory alongside them. On sites that load categories on demand, Varnish loads the first page once. Searching the sidebar also finds categories on later pages. **All categories** opens the full index. Choices are remembered in this browser.
- Choose **Focus mode** to keep just the icon sidebar. The sidebar expands over the page on hover or keyboard focus. On a feed, Focus shows the full table without opening a topic. Inside a discussion it centers the posts and timeline. Focus also works on category and tag pages, search and community pages like Badges. Use the inward arrows to return to your previous layout.
- Drag the divider beside **Browse** or **Topics** to resize that column. Each keeps its own width in this browser. You can also focus the divider and use the arrow keys. Double-click or press Enter to reset.
- In **New**, the current discussion stays in place while you read. Once you move on, a read topic drops out after four seconds. The list waits if your pointer or keyboard focus is still on the rows.
- If Discourse AI supplies topic summaries, choose **Expanded** above the topic filter to see them in split view. **Compact** hides them. Both views use the same preference as the regular topic list. Varnish doesn't generate summaries.
- Category pages use the category’s own topic list on the left and its name, description and search on the right. Category tabs, notifications and New Topic still belong to Discourse. Rows show authors instead of repeating the category; subcategories keep their badges. Select the category name above the list to return to the category.
- Direct links to a discussion start from Latest. The topic browser filter matches titles and category names in loaded rows only; use **Load more topics** for additional rows or Discourse search for site-wide results.
- Suggested topics at the end of a discussion use a compact reading list with bylines, category links and inline reply and view counts. Hover over or tab into the narrow rail to expand the sidebar. The details popover shows counts, participants and a jump to the latest reply.
- The native `DockedComposer` at the bottom of regular discussions shows the signed-in member’s avatar in the post gutter and expands on focus. Its text drafts are stored in the browser per user and topic, not synced across devices. Send hands the text and upload markdown to Discourse's composer service for validation and posting. A conflicting server draft is left alone. Post-specific replies and edits still use the full composer. Mobile, private messages and nested topics keep their native reading layout.
- If Chat is enabled and the member has not chosen a layout, desktop Chat starts in full-page mode. Use the diagonal arrows in Chat to return to the drawer. This uses Chat's own saved browser preference, which also applies outside this theme.
- Motion follows the browser's reduced-motion preference. The supplied Geist and Geist Mono files are served by Discourse.

## Contextual navigation

With the desktop reader enabled and Discourse sidebar navigation, the middle pane changes with the page. Below 68rem, Discourse handles navigation. In a narrow desktop window, **Wide-screen layout** saves your choice for when you widen the window. The slide-in menu includes the same panel switches as the desktop sidebar. The forum icon rail is separate from the chevrons that collapse and reopen a contextual pane.

- **Boards** (optional plugin): the directory keeps its own search and filters. Inside a board, use **Find a board** to switch without leaving the viewer. Pin a board with the thumbtack on hover or keyboard focus. Open **Archived** to reveal remaining archived boards. Each board appears once, with pinned and recently opened boards first. Pins and history store only IDs in this browser for the signed-in member. Names and links come from the current authorized listing. The switcher starts collapsed when there isn't room for the columns.
- **Profiles, activity, inbox and preferences** use Discourse's own profile navigation for signed-in members. Inside a private conversation the pane links to message folders. Admin and full-page Chat keep their native panels.
- **Search** offers result types and recent searches when available. **Review** links to queue filters and review by topic. **Community** connects the member and group directories, badges, About and guidelines.
- **Shortcuts** is the fallback for pages without a dedicated panel. It groups personal, forum and community links. Guests don't see personal shortcuts. **Back to topics** returns to the last list in this session; Latest is the default on direct visits. Sign-in, account setup and wizard pages stay out of this layout.

## Mobile and tablet

Varnish follows Discourse’s mobile mode. The normal phone navigation, composer and topic progress controls stay available; there is no desktop reader or extra rail on phones. The mobile feed menu includes the current authorized filter even when it is not in `top_menu`. Dismiss sits with the list controls instead of floating over the topics. On small tablets and landscape phones, Discourse may switch to its desktop markup; Varnish leaves both layouts responsive.

Palette and highlight tints follow the active theme colors. For Discourse builds that display the default palette ID as `-1`, a modifier scoped to Interface preferences translates the picker’s display label. It does not change the saved value. The Varnish wordmarks and compact icon are sample-site uploads, not part of this theme; your own site logos are preserved.

## Theme settings

| Setting | Default | Effect |
| --- | --- | --- |
| `enable_split_view` | on | Enable the desktop reader, contextual navigation and layout controls. |
| `split_by_default` | on | Start in split rather than focus mode until the reader chooses a layout. |
| `floating_reply` | on | Offer the docked topic reply editor on wide screens. |
| `full_page_chat` | on | Prefer full-page Chat on desktop until the reader chooses a mode. |
| `use_geist` | on | Use bundled fonts instead of the site's fonts. |

## Development

Targets recent Discourse with the grid main outlet, Glimmer theme API, DockedComposer and sidebar panel transformer. The initializers register components with `api.renderInOutlet`. The reader uses core discovery, topic lists, TopicLink, sidebar state and composer services. It uses the `discovery-list-area` wrapper outlet on supported feeds and category topic lists and yields the standard list elsewhere. Check for conflicts if another component replaces the same wrapper. It does not override core templates or add endpoints. If core changes service APIs or outlet markup, retest the reader and palette menu.

From a source checkout with Node 24:

```sh
npm install
npm run lint
npx playwright install chromium
VARNISH_URL=https://your-test-forum.example npm run smoke
VARNISH_URL=https://your-test-forum.example npm run smoke:mobile
```

The mobile smoke test opens public lists, a topic, About and Search at three phone widths in both color modes. It checks for page overflow and desktop panel leaks, and exercises the Top menu. The desktop guest smoke test expects the theme active by default, a visible sidebar, all seven palette pairs selectable with automatic light/dark mode, and at least two ordinary public topics in Latest. It checks palette changes, reloads, layouts, filtering, topic navigation, reduced motion and resizing. It does not submit posts. For a member check, open a category, pick a topic, type into the dock, switch topics, and check that the text comes back only on the original discussion. Verify that post-specific Reply opens the standard composer and that the list control returns to the original category.

To package from a source checkout:

```sh
zip -r discourse-varnish-theme.zip about.json settings.yml assets common javascripts locales scss README.md LICENSE-Horizon.txt
```

## Credits

The palette selector adapts Discourse Horizon's selector (MIT, `LICENSE-Horizon.txt`). Geist and Geist Mono are supplied under the SIL Open Font License (`assets/OFL.txt`).
