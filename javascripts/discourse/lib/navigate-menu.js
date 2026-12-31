// Retain native Tab, Escape and modified-click behavior for menu links.
export function navigateMenu(event) {
  if (
    event.defaultPrevented ||
    event.metaKey ||
    event.altKey ||
    event.ctrlKey ||
    event.shiftKey ||
    !["ArrowDown", "ArrowUp", "Home", "End"].includes(event.key)
  ) {
    return;
  }
  const choices = Array.from(
    event.currentTarget.querySelectorAll("a[href], button:enabled")
  ).filter((el) => el.getClientRects().length);
  if (!choices.length) {
    return;
  }
  const index = choices.indexOf(event.target.closest("a, button"));
  const next = {
    ArrowDown: index + 1,
    ArrowUp: index - 1,
    Home: 0,
    End: choices.length - 1,
  };
  event.preventDefault();
  choices[(next[event.key] + choices.length) % choices.length].focus();
}
