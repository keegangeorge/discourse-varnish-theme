// Adapted from Horizon's user color palette selector (see LICENSE-Horizon.txt).
import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import { themePrefix } from "virtual:theme";
import DMenu from "discourse/float-kit/components/d-menu";
import { reload } from "discourse/helpers/page-reloader";
import { ajax } from "discourse/lib/ajax";
import {
  listColorSchemes,
  updateColorSchemeCookie,
} from "discourse/lib/color-scheme-picker";
import { currentThemeId, listThemes } from "discourse/lib/theme-selector";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";

async function preloadScheme(id, themeId) {
  const { new_href: href } = await ajax(
    `/color-scheme-stylesheet/${id}/${themeId}.json`
  );
  if (!href) {
    throw new Error("Missing color scheme stylesheet");
  }

  const link = document.createElement("link");
  link.rel = "preload";
  link.as = "style";
  link.href = href;
  try {
    await new Promise((resolve, reject) => {
      link.onload = resolve;
      link.onerror = reject;
      document.head.appendChild(link);
    });
    return href;
  } finally {
    link.remove();
  }
}

export default class VarnishPaletteSelector extends Component {
  @service session;
  @service site;

  @tracked loading = false;
  @tracked selectedId;

  get palettes() {
    const themeId = currentThemeId();
    const currentTheme = listThemes(this.site)?.find((t) => t.id === themeId);
    const schemes = (
      listColorSchemes(this.site, { currentTheme }) ?? []
    ).filter((scheme) => scheme.theme_id === themeId);
    // Core bootstraps session IDs from cookies for guests and members alike.
    const lightId = this.selectedId ?? this.session.userColorSchemeId;
    const darkId = this.session.userDarkSchemeId;
    const activeLight =
      schemes.find((s) => s.id === lightId)?.id ??
      currentTheme?.color_scheme_id;
    const activeDark =
      schemes.find((s) => s.id === darkId)?.id ??
      currentTheme?.dark_color_scheme_id;
    const palettes = [];

    for (const scheme of schemes) {
      if (scheme.is_dark) {
        continue;
      }
      const dark = schemes.find(
        (s) =>
          s.is_dark &&
          s.name.toLowerCase() === `${scheme.name} dark`.toLowerCase()
      );
      const accent = scheme.colors.find((c) => c.name === "tertiary")?.hex;
      if (!dark || !/^(?:[a-f\d]{3}|[a-f\d]{6})$/i.test(accent)) {
        continue;
      }
      palettes.push({
        id: scheme.id,
        darkId: dark.id,
        themeId,
        name: scheme.name,
        style: trustHTML(`--varnish-swatch: #${accent}`),
        active: scheme.id === activeLight && dark.id === activeDark,
      });
    }
    return palettes;
  }

  @action
  async selectPalette(palette, menu) {
    menu.close();
    if (this.loading || palette.active) {
      return;
    }

    const { id, darkId, themeId } = palette;
    updateColorSchemeCookie(id);
    updateColorSchemeCookie(darkId, { dark: true });
    this.session.userColorSchemeId = id;
    this.session.userDarkSchemeId = darkId;
    this.selectedId = id;

    // Preserve core's media attributes for forced light, dark and auto modes.
    const light = document.querySelector("link.light-scheme");
    const dark = document.querySelector("link.dark-scheme");
    if (!light || !dark) {
      reload();
      return;
    }

    this.loading = true;
    try {
      const [lightHref, darkHref] = await Promise.all([
        preloadScheme(id, themeId),
        preloadScheme(darkId, themeId),
      ]);
      light.href = lightHref;
      dark.href = darkHref;
    } catch {
      reload();
    } finally {
      this.loading = false;
    }
  }

  <template>
    {{#if this.palettes.length}}
      <DMenu
        @ariaLabel={{i18n (themePrefix "varnish_palette.choose")}}
        @disabled={{this.loading}}
        @icon="paintbrush"
        @identifier="varnish-palette"
        @inline={{true}}
        @placement="top-start"
        @placementStrategy="fixed"
        @title={{i18n (themePrefix "varnish_palette.choose")}}
        @triggerClass="btn-flat sidebar-footer-actions-button"
      >
        <:content as |menu|>
          <div class="varnish-palette">
            {{#each this.palettes as |palette|}}
              <DButton
                class="btn-flat varnish-palette__choice"
                style={{palette.style}}
                @action={{fn this.selectPalette palette menu}}
                @ariaPressed={{palette.active}}
                @icon="circle"
                @translatedLabel={{palette.name}}
              />
            {{/each}}
          </div>
        </:content>
      </DMenu>
    {{/if}}
  </template>
}
