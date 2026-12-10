// Luau highlighting for the CodeMirror editor (Veil WaX): keywords, strings including [[long]] ones,
// comments, numbers, type annotations and the common Roblox globals.
import { StreamLanguage } from '@codemirror/language';

const KEYWORDS = new Set(['and', 'break', 'do', 'else', 'elseif', 'end', 'for', 'function', 'if', 'in', 'local', 'not', 'or', 'repeat', 'return', 'then', 'until', 'while', 'continue', 'export', 'type', 'typeof']);
const ATOMS = new Set(['true', 'false', 'nil', 'self']);
const BUILTINS = new Set(['game', 'workspace', 'script', 'Enum', 'Instance', 'Vector2', 'Vector3', 'CFrame', 'Color3', 'UDim', 'UDim2', 'TweenInfo', 'Ray', 'task', 'math', 'string', 'table', 'os', 'coroutine', 'utf8', 'bit32', 'buffer', 'debug', 'print', 'warn', 'error', 'assert', 'pairs', 'ipairs', 'next', 'select', 'tostring', 'tonumber', 'pcall', 'xpcall', 'require', 'setmetatable', 'getmetatable', 'rawget', 'rawset', 'rawequal', 'unpack', 'tick', 'time', 'wait', 'spawn', 'delay']);

function longBracket(stream) {
  const m = stream.match(/^\[(=*)\[/);
  return m ? m[1].length : -1;
}

function readLong(level, style) {
  const close = ']' + '='.repeat(level) + ']';
  return (stream, state) => {
    while (!stream.eol()) {
      if (stream.match(close)) {
        state.inner = null;
        return style;
      }
      stream.next();
    }
    return style;
  };
}

export const luau = () =>
  StreamLanguage.define({
    name: 'luau',
    startState: () => ({ inner: null, afterColon: false }),
    token(stream, state) {
      if (state.inner) return state.inner(stream, state);
      if (stream.eatSpace()) return null;
      if (stream.match('--')) {
        const lvl = longBracket(stream);
        if (lvl >= 0) return (state.inner = readLong(lvl, 'comment'))(stream, state);
        stream.skipToEnd();
        return 'comment';
      }
      const lvl = stream.peek() === '[' ? longBracket(stream) : -1;
      if (lvl >= 0) return (state.inner = readLong(lvl, 'string'))(stream, state);
      const ch = stream.peek();
      if (ch === '"' || ch === "'" || ch === '`') {
        stream.next();
        let esc = false;
        while (!stream.eol()) {
          const c = stream.next();
          if (c === ch && !esc) break;
          esc = !esc && c === '\\';
        }
        return 'string';
      }
      if (stream.match(/^0x[\da-f_]+/i) || stream.match(/^0b[01_]+/i) || stream.match(/^(\d[\d_]*\.?[\d_]*|\.\d[\d_]*)(e[+-]?\d+)?/i)) return 'number';
      if (stream.match(/^[A-Za-z_]\w*/)) {
        const w = stream.current();
        const wasColon = state.afterColon;
        state.afterColon = false;
        if (KEYWORDS.has(w)) return 'keyword';
        if (ATOMS.has(w)) return 'atom';
        if (wasColon) return 'typeName';
        if (BUILTINS.has(w)) return 'variableName.standard';
        if (stream.match(/^\s*\(/, false) || stream.match(/^\s*"/, false)) return 'variableName.function';
        return 'variableName';
      }
      if (stream.match('::')) return (state.afterColon = true), 'operator';
      if (stream.match(/^(->|\.\.\.|\.\.|==|~=|<=|>=|\+=|-=|\*=|\/=|\/\/)/)) return 'operator';
      const c = stream.next();
      if (c === ':') {
        state.afterColon = stream.match(/^\s*[A-Za-z_{(]/, false) && !stream.match(/^\w+\s*\(/, false);
        return 'punctuation';
      }
      return /[+\-*/%^#=<>]/.test(c) ? 'operator' : 'punctuation';
    },
    languageData: { commentTokens: { line: '--', block: { open: '--[[', close: ']]' } }, indentOnInput: /^\s*(end|else|elseif|until)$/ },
  });
