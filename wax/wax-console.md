# WaX Console

The dock under the editor is a two-channel console.

## Tabs

| tab | data | command bar |
|---|---|---|
| **WaX Console** | the panel's messages, the executor's `wax.log`/`WAXOUT`, script errors | Luau in the **WaX native environment** (`__WaX_NATIVE_*`, the WaX API, `game`) |
| **Roblox Console** | the game's engine/DataModel output (the same FLog feed as the in-game developer console) | Luau in the **game console environment** (the module env with the WaX API hidden, like the in-game command bar) |

Both command bars keep a per-tab history (`↑`/`↓`), echo the line in the console, and print the
chunk's return value (or the error). `help`, `clear`, `sample` are handled locally; `echo` is
WaX-only. Luau output: `print` is game output (Roblox tab); `wax.log` is WaX output (WaX tab).

## Transport

- Run buttons send `J<id>:<envelope>`.
- Queries send `Q<id>:<envelope>` (WaX env) or `L<id>:<envelope>` (Roblox env).
- Results come back as `WAXQ <id> <ok> <i> <n> <chunk>` lines (600-char chunks) through the log
  ring; the host reassembles by id, so trees and long reads are not clipped by the engine's
  per-line limit. `WAXR` remains the explorer channel; `WAXHTTP` the host fetch bridge.
- The command bars and the assistant use the same query transport (`waxRequest`).

## AI context

The WaX assistant gets the Luau language/stdlib primer, the Roblox API, the WaX API docs, and a
live DataModel summary (place id, players, services + two levels, refreshed before each chat). Its
tools can search both doc sets and read the game: `game_tree`, `read_instance`, `read_game_file`,
`search_instances`, `game_info`, `list_game_files`. Client scripts ship compiled bytecode, so
`Source` is usually empty; the tool says so rather than inventing it.

The editor also has WaX API hover docs and completions, parsed from `public/wax/wax-api.md`.
