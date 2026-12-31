import { modifier } from "ember-modifier";

// Delegate across the topic list so loading more rows doesn't add listeners.
// Cards and rows track both axes; the dock follows its top edge.
export default modifier((anchor, _args, { card = false, rows = false }) => {
  const element = card ? anchor.closest(".user-card") : anchor;
  if (!element) {
    return;
  }

  const motion = window.matchMedia(
    "(hover: hover) and (pointer: fine) and (prefers-reduced-motion: no-preference)"
  );
  let frame;
  function move(event) {
    if (!motion.matches || event.pointerType === "touch") {
      return;
    }
    const surface = rows ? event.target.closest(".vn-row") : element;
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
      if (card || rows) {
        surface.style.setProperty(
          "--vn-glow-y",
          percent((event.clientY - top) / height)
        );
      }
    });
  }
  // Keep the last in-bounds position on exit, including a pending frame.
  // Reset only when the motion preference changes or the surface unmounts.
  function reset() {
    cancelAnimationFrame(frame);
    const surfaces = rows ? element.querySelectorAll(".vn-row") : [element];
    for (const surface of surfaces) {
      surface.style.removeProperty("--vn-glow-x");
      surface.style.removeProperty("--vn-glow-y");
    }
  }
  element.addEventListener("pointermove", move);
  motion.addEventListener("change", reset);
  return () => {
    reset();
    element.removeEventListener("pointermove", move);
    motion.removeEventListener("change", reset);
  };
});
