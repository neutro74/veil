// The panel's transitions, cut down to a fade when the system or Veil's Appearance setting asks for less motion.
import { fade, fly, slide } from 'svelte/transition';
import { cubicOut } from 'svelte/easing';

export function reduced() {
  const m = document.documentElement.dataset.motion;
  return m === 'reduced' || m === 'none' || matchMedia('(prefers-reduced-motion: reduce)').matches;
}

const calm = (node, { delay = 0, duration = 200 } = {}) => fade(node, { delay: 0, duration: Math.min(duration, 160) });

export const flyIn = (node, p = {}) => (reduced() ? calm(node, p) : fly(node, { easing: cubicOut, ...p }));
export const slideIn = (node, p = {}) => (reduced() ? calm(node, p) : slide(node, { easing: cubicOut, ...p }));

// Opens or closes an element inside a row by animating its width, so its neighbours slide along instead of jumping.
export function grow(node, { duration = 200, delay = 0 } = {}) {
  if (reduced()) return calm(node, { duration });
  const cs = getComputedStyle(node);
  const n = (p) => parseFloat(cs[p]) || 0;
  const [w, pl, pr, ml, mr, bl, br] = ['width', 'paddingLeft', 'paddingRight', 'marginLeft', 'marginRight', 'borderLeftWidth', 'borderRightWidth'].map(n);
  const gap = node.parentElement ? parseFloat(getComputedStyle(node.parentElement).columnGap) || 0 : 0;
  return {
    delay,
    duration,
    easing: cubicOut,
    css: (t, u) =>
      `overflow:hidden;white-space:nowrap;flex-shrink:0;min-width:0;opacity:${t};width:${t * w}px;` +
      `padding-left:${t * pl}px;padding-right:${t * pr}px;border-left-width:${t * bl}px;border-right-width:${t * br}px;` +
      `margin-left:${t * ml}px;margin-right:${t * mr - u * gap}px;`,
  };
}

// Menus unroll from the edge they hang from: 'top', 'bottom', 'left' or 'right'. `from` may be a function of
// the node, read once it's in the page.
export function unroll(node, { from = 'top', duration = 200 } = {}) {
  return () => {
    if (reduced()) return calm(node, { duration });
    const edge = (node.dataset.edge ??= typeof from === 'function' ? from(node) : from);
    const pad = 48; // room for the shadow
    const clip = (u, t) => {
      const cut = `calc(${u * 100}% - ${t * pad}px)`;
      const i = { top: -pad, right: -pad, bottom: -pad, left: -pad };
      const side = { top: 'bottom', bottom: 'top', left: 'right', right: 'left' }[edge];
      return `inset(${side === 'top' ? cut : i.top + 'px'} ${side === 'right' ? cut : i.right + 'px'} ${side === 'bottom' ? cut : i.bottom + 'px'} ${side === 'left' ? cut : i.left + 'px'})`;
    };
    const axis = edge === 'top' || edge === 'bottom' ? 'Y' : 'X';
    const sign = edge === 'top' || edge === 'left' ? -1 : 1;
    return {
      duration,
      easing: cubicOut,
      css: (t, u) => `clip-path:${clip(u, t)};transform:translate${axis}(${sign * 6 * u}px);opacity:${Math.min(1, t * 1.6)};${t < 1 ? 'pointer-events:none;' : ''}`,
    };
  };
}

// A side column (library, agent, inspector) coming in: a fade and a short slide from its side, transform and
// opacity only, so nothing is laid out again per frame. Columns leave at once rather than squeezing the editor.
export function columnIn(node, { x = 12, duration = 200, delay = 0 } = {}) {
  if (reduced()) return calm(node, { duration });
  return { delay, duration, easing: cubicOut, css: (t) => `opacity:${t};transform:translateX(${(1 - t) * x}px)` };
}

// A side column (library, agent, inspector) opening or closing: its width grows from nothing while it fades and
// slides in from its side, so the editor beside it moves over smoothly instead of jumping. Both ways.
export function column(node, { x = 16, duration = 280, delay = 0 } = {}) {
  if (reduced()) return calm(node, { duration });
  const w = node.getBoundingClientRect().width;
  const ease = (t) => 1 - Math.pow(1 - t, 4); // Veil's --ease, near enough
  return {
    delay,
    duration,
    easing: ease,
    css: (t, u) => `overflow:hidden;flex-shrink:0;min-width:0;width:${t * w}px;opacity:${Math.min(1, t * 1.4)};transform:translateX(${u * x}px)`,
  };
}
