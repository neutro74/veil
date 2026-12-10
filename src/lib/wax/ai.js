// Veil WaX's assistant: Veil's AI (your model and keys from Veil's Settings) asked for code, not chat.
// Same backend as the rest of Veil: aiStream -> shroud-ai:chat -> server/ai.mjs (model and key server-side).
// Edits come back as plain code and are shown in the editor as a change to accept or reject.
import { complete, codeFrom } from '../aiquick.js';
import { settings } from '../state.svelte.js';
import { aiStream } from '../engines.js';
import { preload, contextText, refreshGameContext } from './context.js';
import { WAX_TOOLS, runWaxTool } from './tools.js';

const ROLE = 'You are built into Veil WaX, a Luau script editor and executor for Roblox (Roblox\'s API and Luau types, task library, modern Luau syntax such as compound assignment, `continue`, string interpolation and type annotations). You can run Luau in the live client, type-check it, read and decompile client scripts, and edit the user\'s multi-file project. Never use emoji.';

// Veil's AI settings (Settings > Assistant): the same effort and persona as the main assistant.
const persona = () => {
  const p = settings.ai.persona ?? {};
  return [p.name && `Call the user ${p.name}.`, p.about && `About the user: ${p.about}`, p.custom && `The user's instructions for you: ${p.custom}`]
    .filter(Boolean)
    .join(' ');
};
const role = () => ROLE + (persona() ? ' ' + persona() : '');

const problemsText = (problems = []) =>
  problems.length ? '\n\nThe type checker reports:\n' + problems.slice(0, 30).map((p) => `- line ${p.line}: ${p.message}`).join('\n') : '';

// Replaces code[from, to) (the whole script when there is no selection) following the instruction.
export async function edit({ code, from = 0, to = code.length, instruction, problems, name }, onText, signal) {
  await preload();
  const whole = from === 0 && to === code.length;
  const system = `${role()}
Rewrite code as asked. Reply with ONLY the replacement code in one \`\`\`lua block: no explanation before or after.${whole ? ' Return the complete script.' : ' Return only the replacement for the selected part; it is put back exactly where the selection was, so keep its indentation.'}${contextText()}`;
  const context = whole
    ? `Script "${name}":\n\`\`\`lua\n${code}\n\`\`\``
    : `Script "${name}", with the selection marked <<<SELECTION>>> … <<<END>>>:\n\`\`\`lua\n${code.slice(0, from)}<<<SELECTION>>>${code.slice(from, to)}<<<END>>>${code.slice(to)}\n\`\`\``;
  const answer = await complete({ system, effort: 'low', messages: [{ role: 'user', content: `${context}${problemsText(problems)}\n\nInstruction: ${instruction}` }] }, onText, signal);
  let out = codeFrom(answer, 'lua');
  if (!whole && !code.slice(from, to).endsWith('\n')) out = out.replace(/\n$/, '');
  if (whole && !out.endsWith('\n')) out += '\n';
  return out;
}

// What probably comes next at the cursor, as text to insert (may be empty).
export async function suggest({ before, after }, signal) {
  await preload();
  const system = `${role()}
You complete code at the cursor, like an editor's inline suggestion. Reply with ONLY the text to insert at <CURSOR> (at most about 8 lines), in one \`\`\`lua block. If nothing useful fits, reply with an empty block.${contextText()}`;
  const answer = await complete({ system, effort: 'low', messages: [{ role: 'user', content: `\`\`\`lua\n${before.slice(-3000)}<CURSOR>${after.slice(0, 1200)}\n\`\`\`` }] }, () => {}, signal);
  const m = /```[\w+-]*\n?([\s\S]*?)```/.exec(answer);
  return (m ? m[1] : answer).replace(/\n$/, '');
}

// A whole new script from a description, with a short name for it.
export async function write(description, onText, signal) {
  await preload();
  const system = `${role()}
Write the script described. Reply with a first line "Name: <two to four words>", then the complete script in one \`\`\`lua block, nothing else.${contextText()}`;
  const answer = await complete({ system, effort: settings.ai.effort, messages: [{ role: 'user', content: description }] }, onText, signal);
  const name = /^\s*Name:\s*(.+)$/m.exec(answer)?.[1]?.trim().replace(/[`"*]/g, '').slice(0, 60) || 'New script';
  const code = codeFrom(answer, 'lua');
  return { name, code: code.endsWith('\n') ? code : code + '\n' };
}

// The chat beside the editor: knows the open script, its problems and the selection.
export function chatSystem({ name, code, selection, problems }) {
  return `${role()}
You are the assistant in the editor: answer questions about the open script, explain Roblox APIs, and write or change code. Be brief and concrete. When you change the open script, give the COMPLETE updated script in one \`\`\`lua block (the user applies it as a reviewed change); for a small standalone snippet, a short block is fine.

Open script "${name}":
\`\`\`lua
${code}
\`\`\`${selection ? `\n\nSelected:\n\`\`\`lua\n${selection}\n\`\`\`` : ''}${problemsText(problems)}${contextText()}`;
}

// The chat beside the editor, with tools: it can read Roblox's docs, WaX's docs, and the running game
// (layout, scripts, files) before answering. Streams the answer text; resolves with the final text.
export async function chat({ name, code, selection, problems, history = [], question }, onText = () => {}, signal) {
  await preload();
  await refreshGameContext();
  const messages = [{ role: 'system', content: chatSystem({ name, code, selection, problems }) }, ...history, { role: 'user', content: question }];
  let text = '';
  for (let round = 0; round < 6; round++) {
    const stream = await aiStream({ effort: settings.ai.effort, messages, tools: WAX_TOOLS }, signal);
    const reader = stream.pipeThrough(new TextDecoderStream()).getReader();
    signal.addEventListener('abort', () => reader.cancel().catch(() => {}), { once: true });
    let buf = '';
    let answer = '';
    const calls = [];
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      buf += value;
      let nl;
      while ((nl = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, nl).trim();
        buf = buf.slice(nl + 1);
        if (!line) continue;
        let m;
        try {
          m = JSON.parse(line);
        } catch {
          continue;
        }
        if (m.c) {
          answer += m.c;
          text += m.c;
          onText(text);
        }
        if (m.t) for (const f of m.t) {
          const c = (calls[f.i] ??= { id: '', name: '', args: '' });
          if (f.id) c.id = f.id;
          if (f.n) c.name += f.n;
          if (f.a) c.args += f.a;
        }
        if (m.e) throw new Error(m.e);
      }
    }
    if (signal.aborted) break;
    const real = calls.filter(Boolean);
    if (!real.length) {
      messages.push({ role: 'assistant', content: answer });
      break;
    }
    messages.push({ role: 'assistant', content: answer, tool_calls: real.map((c) => ({ id: c.id, type: 'function', function: { name: c.name, arguments: c.args || '{}' } })) });
    for (const c of real) {
      let args = {};
      try {
        args = JSON.parse(c.args || '{}');
      } catch {}
      const result = await runWaxTool(c.name, args);
      messages.push({ role: 'tool', tool_call_id: c.id, content: String(result).slice(0, 60000) });
    }
  }
  return text;
}
