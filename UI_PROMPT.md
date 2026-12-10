# Build brief — Veil WaX panel additions (pure UI)

You are adding three panes to the existing **Veil WaX** panel in `/home/davidc/shroud` (Svelte 5 + Vite).

This is a **pure interface project**: layout, styling, components, transitions, mock data, and local persistence only. There is **no backend, no game integration, no injection, no networking at runtime, no credential handling, no process spawning, and no automation of any third-party application**. Anything that would normally affect something outside the UI must be a local mock (fake data, a disabled state, or a toast like "Not available in this prototype"). Do **not** add, import, call, or wire any game, executor, transport, or data-fetching code.

## Reference

The existing WaX panel is the authoritative visual reference. Read and match it exactly:
- `src/components/games/Wax.svelte` (the panel, tabs, layout, CSS conventions)
- `src/components/games/wax/` — `Editor.svelte`, `Chat.svelte`, `Library.svelte`, `Settings.svelte`, `Menu.svelte`, `Code.svelte`
- `src/lib/wax/store.svelte.js`, `src/lib/wax/ui.svelte.js`
- `src/app.css`

Match its dark tokens, 13px base, 8px grid, 1px borders, radius, spacing, typography, and `lucide-svelte` icons (16px). Dark only. Do not introduce a new design system or extra dependencies.

## Add three panes — mock data only

1. **Output console**
   - Lines from a local mock array (timestamped entries like `[12:04:01] [wax] ready`).
   - Scrollable, auto-scroll when near the bottom, Clear and Copy (clipboard) buttons, colour by level (red for errors, amber for warnings, dim otherwise), empty state ("Script output appears here").
   - Dock it in the panel: collapsible/resizable, without crowding the editor.

2. **Workspace / Explorer**
   - A collapsible tree rendered from a local mock (indented `Name [ClassName]` lines or an array of `{depth, name, className}`).
   - Depth control, Refresh, and selection. Refresh shows a toast ("Not available in this prototype").
   - Selecting an item shows a read-only code preview from a mock source string (reuse `Code.svelte`). Empty state ("Start a game to inspect its workspace" — shown as a mock state, not a real action).

3. **Files**
   - A list from a local mock (file names); selecting one shows a mock content string read-only (reuse `Code.svelte`).
   - Refresh/Open show the "Not available in this prototype" toast. Empty state.

Wire the panes into `Wax.svelte` with toggles/tabs consistent with the existing layout, usable over a full-screen game. All data lives in a mock module (e.g. `src/lib/wax/mock.js`); nothing may read from or affect a running game.

## Animation

Reuse the panel's existing transitions and tokens; standard UI 180–260ms, panels 320–420ms; nothing snaps. List items may stagger in lightly. Respect `prefers-reduced-motion` (opacity only).

## Notes

- A previous pass left `src/components/games/wax/{Output,Workspace,Files}.svelte` and their wiring as drafts. Review and rewrite/improve them so the result is cohesive and polished — the existing panel's taste is the bar.
- Only edit files under `src/`.

## Acceptance checklist

1. `npx vite build` exits 0.
2. Output, Workspace and Files render with mock data; empty/loading/selected states all present.
3. Any control that would act on a game is a mock/disabled state or a "Not available in this prototype" toast.
4. Zero network/game/executor calls added; no changes outside `src/`.
5. Report the files you changed and the build result.
