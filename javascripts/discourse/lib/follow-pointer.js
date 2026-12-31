import { modifier } from "ember-modifier";

// Search icons and clear buttons belong to the same painted field. Track
// their wrapper so moving between them never restarts the gradient.
const FIELD_WRAPPERS = [
  ".vn-search",
  ".search-input",
  ".sidebar-search__input-container",
  ".admin-search__input-group",
  ".command-center__input-group",
  ".ai-bot-conversations__input-wrapper",
  ".filter-input-container",
  ".select-kit-filter",
  ".d-select__filter",
  ".d-multi-select__search-container",
  ".form-kit__control-password-wrapper",
].join(",");
const HOVER_SURFACES = [
  ".command-center-modal .command-center__item",
  "#list-area .topic-list .topic-list-item:not(.vn-row)",
  ".ai-bot-docked-composer .d-editor-textarea-wrapper",
  ".full-page-chat .chat-composer__inner-container",
].join(",");
const TEXT_FIELDS =
  'textarea, input:is(:not([type]), [type="text"], [type="search"], [type="url"], [type="email"], [type="tel"], [type="number"], [type="password"])';

function track(element, { selector, controls, vertical }) {
  const motion = window.matchMedia(
    "(hover: hover) and (pointer: fine) and (prefers-reduced-motion: no-preference)"
  );
  let frame;

  function move(event) {
    if (!motion.matches || event.pointerType === "touch") {
      return;
    }
    const surface = selector
      ? event.target.closest(selector)
      : event.currentTarget;
    if (!surface) {
      return;
    }
    cancelAnimationFrame(frame);
    frame = requestAnimationFrame(() => {
      const { left, top, width, height } = surface.getBoundingClientRect();
      const percent = (ratio) => `${Math.max(0, Math.min(1, ratio)) * 100}%`;
      surface.style.setProperty(
        "--vn-glow-x",
        percent((event.clientX - left) / width)
      );
      if (vertical) {
        surface.style.setProperty(
          "--vn-glow-y",
          percent((event.clientY - top) / height)
        );
      }
    });
  }

  // Fields and list rows come and go. Bind on first entry rather
  // than watching the document on every pointer move or scanning on render.
  function enter(event) {
    if (!motion.matches || event.pointerType === "touch") {
      return;
    }
    const surface = event.target.closest(HOVER_SURFACES);
    if (surface) {
      surface.addEventListener("pointermove", move);
      return;
    }
    const wrapper = event.target.closest(FIELD_WRAPPERS);
    const input = event.target.matches(TEXT_FIELDS)
      ? event.target
      : wrapper?.querySelector(TEXT_FIELDS);
    if (
      !input ||
      input.matches(":disabled, [readonly]") ||
      input.closest(
        ".vn-dock, .d-editor, .chat-composer, [aria-disabled='true']"
      )
    ) {
      return;
    }
    const field = wrapper || input;
    if (
      !field.hasAttribute("data-vn-input-glow") &&
      getComputedStyle(field).backgroundImage === "none"
    ) {
      field.setAttribute("data-vn-input-glow", "");
      field.addEventListener("pointermove", move);
    }
  }

  // Keep the last in-bounds position on exit, including a pending frame.
  function reset() {
    cancelAnimationFrame(frame);
    const targets = controls
      ? `[data-vn-input-glow], ${HOVER_SURFACES}`
      : selector;
    const surfaces = targets ? element.querySelectorAll(targets) : [element];
    for (const surface of surfaces) {
      surface.style.removeProperty("--vn-glow-x");
      surface.style.removeProperty("--vn-glow-y");
      if (controls) {
        surface.removeAttribute("data-vn-input-glow");
        surface.removeEventListener("pointermove", move);
      }
    }
  }
  const type = controls ? "pointerover" : "pointermove";
  const listener = controls ? enter : move;
  element.addEventListener(type, listener);
  motion.addEventListener("change", reset);
  return () => {
    reset();
    element.removeEventListener(type, listener);
    motion.removeEventListener("change", reset);
  };
}

export function trackControls() {
  return track(document, { controls: true, vertical: true });
}

export default modifier((anchor, _args, { card, rows, panel }) => {
  if (panel) {
    const list = anchor.closest(".quick-access-panel");
    if (list) {
      return track(list, { selector: "li > a", vertical: true });
    }
    return;
  }
  const element = card ? anchor.closest(".user-card") : anchor;
  if (element) {
    return track(element, {
      selector: rows && ".vn-row",
      vertical: card || rows,
    });
  }
});
