# WaX Run (a18 seamless job loader)

`Run` sends the editor's compiled envelope to the in-client bootstrap; it executes in the
client's native WaX environment immediately, with no reload.

## Flow

1. The editor compiles the script (`luau.worker.js` → `blob.js`):
   `--WAX_CLIENT_NATIVE_JOB_SOURCEV1\n` + `[8-byte magic][op*227 bytecode][24-byte trailer]`.
2. `Veilblox.sendToGame` writes `J<id>:<hex>` to the engine TextBox.
3. The bootstrap (`tools/wax_bootstrap.lua`, injected at `DevConsole.Signal`) calls
   `loadstring(envelope)`; the a18 `loadstring` wrapper strips the 33-byte header (the frame
   fixup uses the a18 slots 104/108) and loads the bytecode.
4. The bootstrap sets the chunk's environment to the native WaX env (`__WaX_NATIVE_*` globals) and runs it in a task.
   It warns `WAXRUN true|false <result>`; script output arrives through the shared log ring.

The same bootstrap also serves the DEX explorer (`WX:` requests → `WAXR` replies), and exposes
the WaX API (`wax`, `getgenv`, `getrawmetatable`, files, HTTP, input, Drawing, …).

## Fallback

`POST /wax/run` (`scripts/wax/run-job.mjs`) remains as a reload-based backup: it combines the
source with the explorer bootstrap, compiles it with `luau-compile`, patches slot 674 of a
pristine `InExperience.rbxm`, updates the fsindex, and the UI reloads the game frame. It is not
the default path anymore.

## Engine

- `wax_a18_loader.wasm` (engine globals `__WaX_NATIVE_*`): the a18 stock engine + the Z4-style native loader (58 functions,
  17 globals, table slots 163541–163597, the loadstring envelope wrapper, VM hooks).
- The loadstring wrapper's pre-load frame slots are remapped to a18's 104/108; without that
  the 1-argument envelope compiles the header as source.
- `public/games/roblox/player/engine/a18wax` is a symlink to the private engine tree (the
  vendored public tree is gitignored); never commit the engine artifact.
