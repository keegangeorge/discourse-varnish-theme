import { modifier } from "ember-modifier";
import { themePrefix } from "virtual:theme";
import { i18n } from "discourse-i18n";

// Keep the grid and the floating composer on the same width. The saved
// preference is never overwritten just because the window got smaller.
const resizePane = modifier((handle, [preferences, pane]) => {
  const key = `${pane}_width`;
  const property = `--vn-${pane}-width`;
  const column = handle.parentElement;
  const style = document.body.style;
  const direction = getComputedStyle(column).direction === "rtl" ? -1 : 1;
  let width = preferences.getInt(key);
  let drag;
  let min;
  let max;

  function apply() {
    if (width) {
      const pixels = Math.round(Math.min(max, Math.max(min, width)));
      style.setProperty(property, `${pixels}px`);
      handle.setAttribute("aria-valuenow", pixels);
    } else {
      style.removeProperty(property);
      handle.setAttribute("aria-valuenow", column.offsetWidth);
    }
  }

  function measure() {
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    min = Math.round((pane === "browse" ? 16.5 : 17.5) * rem);
    // Reserve space for the icon rail, gutters and main content.
    max = Math.max(
      min,
      Math.floor(
        Math.min(
          (pane === "browse" ? 24 : 30) * rem,
          document.documentElement.clientWidth - 49 * rem
        )
      )
    );
    handle.setAttribute("aria-valuemin", min);
    handle.setAttribute("aria-valuemax", max);
    apply();
  }

  function save() {
    width = column.offsetWidth;
    preferences.set({ key, value: width });
  }

  function reset() {
    preferences.remove(key);
    width = 0;
    apply();
  }

  function down(event) {
    if (event.button !== 0 || !event.isPrimary) {
      return;
    }
    // Prevent WebKit from handing a long drag to native selection.
    event.preventDefault();
    handle.setPointerCapture(event.pointerId);
    drag = {
      id: event.pointerId,
      x: event.clientX,
      start: column.offsetWidth,
      saved: width,
    };
  }

  function move(event) {
    if (drag?.id === event.pointerId) {
      width = Math.max(1, drag.start + direction * (event.clientX - drag.x));
      apply();
    }
  }

  function end(event) {
    if (drag?.id !== event.pointerId) {
      return;
    }
    if (event.type === "pointerup" && event.clientX !== drag.x) {
      // WebKit can coalesce the last pointermove into the release.
      move(event);
      save();
    } else {
      width = drag.saved;
      apply();
    }
    drag = null;
  }

  function keydown(event) {
    if (event.key === "Enter") {
      reset();
      return;
    }
    const step = direction * (event.shiftKey ? 32 : 8);
    const next = {
      ArrowLeft: column.offsetWidth - step,
      ArrowRight: column.offsetWidth + step,
      Home: min,
      End: max,
    }[event.key];
    if (typeof next === "number") {
      event.preventDefault();
      width = next;
      apply();
      save();
    }
  }

  const events = {
    pointerdown: down,
    pointermove: move,
    pointerup: end,
    lostpointercapture: end,
    dblclick: reset,
    keydown,
  };
  for (const [type, listener] of Object.entries(events)) {
    handle.addEventListener(type, listener);
  }
  measure();
  const observer = new ResizeObserver(measure);
  observer.observe(document.documentElement);
  return () => {
    observer.disconnect();
    for (const [type, listener] of Object.entries(events)) {
      handle.removeEventListener(type, listener);
    }
    style.removeProperty(property);
  };
});

export default <template>
  <div
    aria-label={{i18n (themePrefix "varnish.resize")}}
    aria-orientation="vertical"
    class="vn-resizer"
    role="separator"
    tabindex="0"
    title={{i18n (themePrefix "varnish.resize_hint")}}
    {{resizePane @reader.preferences @pane}}
  ></div>
</template>
