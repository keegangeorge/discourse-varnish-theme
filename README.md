# Varnish for Discourse

Varnish keeps the topic list open beside the discussion you're reading. You can go through a few topics without going back to Latest each time or opening a bunch of tabs.

![Varnish in split view, Focus mode and on mobile](https://raw.githubusercontent.com/keegangeorge/discourse-varnish-theme/media/varnish-preview.webp)

[Download the tour (MP4)](https://raw.githubusercontent.com/keegangeorge/discourse-varnish-theme/media/varnish-tour.mp4)

## Install

Varnish is a full theme for recent versions of Discourse. No plugin required.

In **Admin → Appearance → Themes & components**, choose **Install → From a Git repository** and paste:

```text
https://github.com/keegangeorge/discourse-varnish-theme
```

A few things to check when you preview it:

1. Set the `navigation_menu` site setting to `sidebar` for the layout and color controls.
2. Varnish comes with seven accent colors. In **Appearance → Color palettes**, open the `…` menu and choose **Allow users to select** on both the light and dark palettes for each accent you want to offer. Otherwise the color can reset when you reload the page.
3. Optional: set `interface_color_selector` to `sidebar_footer` to show Light, Dark and Auto in the sidebar.

## Using Varnish

On wider screens (about 1088px and up), hover over the sidebar or tab into it. You'll find **Layout** and the color picker near the bottom.

- **Split view** lets you sort and filter topics while you read. The filter only checks loaded topics, so use search to look through the whole site.
- **List view** shows the regular topic table with a category browser alongside it.
- **Focus mode** gives the discussion more room. On Latest, you get the full topic list with just the sidebar icons.

Drag the divider to resize the list or double-click to reset it. Your browser remembers the width, layout and accent color.

You can type a reply at the bottom of a topic. Drafts in that box stay in your browser. Replying to a specific post still opens the full composer.

On phones, Varnish keeps Discourse's mobile navigation and composer.

## Theme settings

All five are on by default.

| Setting | What it does |
| --- | --- |
| `enable_split_view` | Enables the desktop layouts and side panels. |
| `split_by_default` | Starts in split view instead of Focus mode until a reader picks a layout. |
| `floating_reply` | Shows the reply box on regular desktop topics. |
| `full_page_chat` | Opens Chat full screen on desktop unless the reader has chosen otherwise. |
| `use_geist` | Uses the bundled Geist fonts instead of your site's fonts. |

## Development

[Discourse's theme CI](https://github.com/discourse/.github/blob/v1/.github/workflows/discourse-theme.yml) runs lint, locale checks and browser tests on pull requests. To lint locally with Node 24:

```sh
pnpm install --frozen-lockfile
pnpm lint
```

The extra Playwright checks below run outside CI and don't submit posts. Use a test site with Varnish as the default theme, sidebar navigation, the welcome banner, automatic light/dark mode and all 14 palettes selectable. Guests need access to at least two regular topics in Latest.

```sh
pnpm exec playwright install chromium
export VARNISH_URL=https://your-test-forum.example
pnpm smoke
pnpm smoke:mobile
```

## Credits

The palette picker is adapted from Discourse's Horizon theme ([MIT](LICENSE-Horizon.txt)). Varnish bundles Geist and Geist Mono ([OFL](assets/OFL.txt)).
