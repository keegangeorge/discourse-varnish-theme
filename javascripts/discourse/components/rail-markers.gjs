import { modifier } from "ember-modifier";
import { iconElement } from "discourse/lib/icon-library";

const SECTION_ICONS = new Map([
  ["categories", "folder"],
  ["tags", "tags"],
  ["chat-channels", "hashtag"],
  ["chat-dms", "comments"],
  ["live-rooms", "microphone-lines"],
  ["live-rooms-chat", "microphone-lines"],
]);

function summary(section) {
  const name = section.dataset.sectionName;
  const icon = SECTION_ICONS.get(name);
  const list = section.querySelector(":scope > .sidebar-section-content");
  if (!list?.childElementCount) {
    return { icon: icon || "layer-group" };
  }

  if (icon === "microphone-lines") {
    // Participants and listener summaries are rows too, but aren't rooms.
    const count = list.querySelectorAll(
      ':scope > [data-list-item-name^="live-room-"]'
    ).length;
    if (count > 1) {
      return { icon, count };
    }
  } else if (
    !icon &&
    list.childElementCount > 1 &&
    list.querySelectorAll(
      ":scope > li > .sidebar-section-link > .sidebar-section-link-prefix > .d-icon-link"
    ).length === list.childElementCount &&
    !list.querySelector(
      ".prefix-badge, .sidebar-section-link-suffix, .sidebar-section-link-content-badge"
    )
  ) {
    return { icon: "link", count: list.childElementCount };
  }
}

function decorate(section) {
  const previous = section.querySelector(":scope > .vn-rail-marker");
  const next = summary(section);
  if (!next) {
    previous?.remove();
    return;
  }
  const { icon, count } = next;
  if (
    previous?.dataset.icon === icon &&
    previous.dataset.count === count?.toString()
  ) {
    return;
  }
  const marker = document.createElement("span");
  if (previous?.hasAttribute("data-revealed")) {
    marker.toggleAttribute("data-revealed", true);
  }
  marker.className = "vn-rail-marker";
  marker.setAttribute("aria-hidden", "true");
  marker.dataset.icon = icon;
  if (count) {
    marker.dataset.count = count;
  }
  marker.append(iconElement(icon));
  previous?.remove();
  section.append(marker);
}

// Core unmounts the rows of folded sections. Decorate only the forum rail,
// without replacing any native link, keyboard target or saved section state.
const railMarkers = modifier((anchor) => {
  const container = anchor.closest(".sidebar-container");
  if (!container) {
    return;
  }
  const update = () => {
    const rail = container.querySelector(":scope > .vn-rail-slot") || container;
    for (const section of rail.querySelectorAll(
      ".sidebar-section-wrapper:has(> .sidebar-section-header-wrapper)"
    )) {
      decorate(section);
    }
  };
  update();
  const observer = new MutationObserver((changes) => {
    // Ignore transient hover classes on links and rows.
    if (
      changes.some(
        ({ attributeName, target }) =>
          attributeName !== "class" || target.matches(".prefix-icon")
      )
    ) {
      update();
    }
  });
  observer.observe(container, {
    childList: true,
    subtree: true,
    attributeFilter: ["data-section-name", "data-list-item-name", "class"],
  });
  // Revealing a group above the pointer would move the intended target.
  // Open it once the pointer moves up to it, then keep it open for this visit.
  const reveal = (event) => {
    const pending = container.querySelectorAll(
      ".vn-rail-marker[data-count]:not([data-revealed])"
    );
    const visible = Array.from(pending).filter(
      (marker) =>
        event.clientY <= marker.parentElement.getBoundingClientRect().bottom
    );
    for (const marker of visible) {
      marker.toggleAttribute("data-revealed", true);
    }
  };
  const reset = () => {
    for (const marker of container.querySelectorAll(
      ".vn-rail-marker[data-revealed]"
    )) {
      marker.removeAttribute("data-revealed");
    }
  };
  container.addEventListener("pointerover", reveal);
  container.addEventListener("pointerleave", reset);
  return () => {
    container.removeEventListener("pointerover", reveal);
    container.removeEventListener("pointerleave", reset);
    observer.disconnect();
    container
      .querySelectorAll(".vn-rail-marker")
      .forEach((marker) => marker.remove());
  };
});

export default <template>
  <span hidden {{railMarkers}}></span>
</template>
