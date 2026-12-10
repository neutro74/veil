// The bridge from the WaX panel to the running player: Veilblox installs a sender that compiles a query,
// runs it in the client and resolves with the script's return value. Until a game is running it is unset,
// so game tools answer plainly instead of throwing.
let sender = null;
export const setExecutor = (fn) => (sender = fn);
export const executorReady = () => !!sender;

// Runs Lua in the client's executor environment and resolves with its return value (string).
export async function waxRequest(lua, timeout = 10000, mode = 'wax') {
  if (!sender) throw new Error('no game is running');
  return sender({ type: 'query', lua, timeout, mode });
}

// Runs a compiled envelope (hex) in the client; resolves when it has been handed to the game.
export async function runScript(hex) {
  if (!sender) throw new Error('no game is running');
  return sender({ type: 'run', hex });
}

// Runs source through the reload fallback: the host patches the served InExperience.rbxm and
// reloads the player, so the script runs in the client's RobloxScript context on the next join.
export async function runSource(source) {
  if (!sender) throw new Error('no game is running');
  return sender({ type: 'runSource', source });
}
