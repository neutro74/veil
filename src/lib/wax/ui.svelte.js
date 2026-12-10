// Veil WaX's own menus and notices. They draw inside the panel, so they also show over a game in full screen
// (Veil's menus and toasts are outside the game's full-screen element).
export const waxUi = $state({ menu: null, notice: null, panel: null });

let noticeTimer;
export function notice(text, { tone = '', ms = 3200 } = {}) {
  clearTimeout(noticeTimer);
  waxUi.notice = { text, tone, key: Math.random() };
  noticeTimer = setTimeout(() => (waxUi.notice = null), ms);
}

// items: { label, icon?, action?, danger?, hint?, checked?, items? } | { sep: true }
export function menu(e, items, { anchor, align = 'left' } = {}) {
  e?.preventDefault?.();
  e?.stopPropagation?.();
  const box = waxUi.panel?.getBoundingClientRect() ?? { left: 0, top: 0 };
  let x = e?.clientX ?? 0;
  let y = e?.clientY ?? 0;
  if (anchor) {
    const r = anchor.getBoundingClientRect();
    x = align === 'right' ? r.right : r.left;
    y = r.bottom + 4;
  }
  waxUi.menu = { x: x - box.left, y: y - box.top, align: anchor ? align : 'left', items: items.filter(Boolean), key: Math.random() };
}
export const closeMenu = () => (waxUi.menu = null);
