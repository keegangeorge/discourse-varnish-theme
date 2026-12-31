import { modifier } from "ember-modifier";

// Track only the mounted surface, not the document. The dock follows its
// top edge; the user card has room for the glow to move vertically too.
export default modifier((anchor, _args, { card = false }) => {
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
    cancelAnimationFrame(frame);
    frame = requestAnimationFrame(() => {
      const { left, top, width, height } = element.getBoundingClientRect();
      const percent = (ratio) => `${Math.max(0, Math.min(1, ratio)) * 100}%`;
      element.style.setProperty(
        "--vn-glow-x",
        percent((event.clientX - left) / width)
      );
      if (card) {
        element.style.setProperty(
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
    element.style.removeProperty("--vn-glow-x");
    element.style.removeProperty("--vn-glow-y");
  }
  element.addEventListener("pointermove", move);
  motion.addEventListener("change", reset);
  return () => {
    reset();
    element.removeEventListener("pointermove", move);
    motion.removeEventListener("change", reset);
  };
});
