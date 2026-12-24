import { modifier } from "ember-modifier";
import { i18n } from "discourse-i18n";

// With only_theme_color_schemes, core omits the default option from the
// available palettes but still passes its -1 value to the picker. Use the
// translated default name until the user chooses a specific palette. Never
// change the value, underlying model or saved preferences.
const defaultPaletteLabel = modifier((anchor) => {
  const field = anchor
    .closest("form")
    ?.querySelector('[data-setting-name="user-color-scheme"]');
  if (!field) {
    return;
  }
  const label = i18n("user.color_schemes.default_description");
  const update = () => {
    for (const header of field.querySelectorAll(
      '.color-palette-picker summary[data-value="-1"][data-name="-1"]'
    )) {
      const choice = header.querySelector('.selected-name[data-value="-1"]');
      const nameElement = choice?.querySelector(".name");
      const text = Array.from(nameElement?.childNodes || []).find(
        (node) =>
          node.nodeType === Node.TEXT_NODE && node.nodeValue.trim() === "-1"
      );
      if (!text) {
        continue;
      }
      text.nodeValue = label;
      choice.title = label;
      const name = header.getAttribute("aria-label");
      if (name?.includes("-1")) {
        header.setAttribute("aria-label", name.replace("-1", label));
      }
    }
  };
  update();
  const observer = new MutationObserver(update);
  observer.observe(field, {
    subtree: true,
    childList: true,
    attributeFilter: ["data-value"],
  });
  return () => observer.disconnect();
});

export default <template>
  <span hidden {{defaultPaletteLabel}}></span>
</template>
