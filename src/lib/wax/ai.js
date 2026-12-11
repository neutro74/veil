// Veil WaX's assistant: Veil's AI (your model and keys from Veil's Settings) asked for code, not chat.
// Same backend as the rest of Veil: aiStream -> shroud-ai:chat -> server/ai.mjs (model and key server-side).
// Edits come back as plain code and are shown in the editor as a change to accept or reject.
import { complete, codeFrom } from '../aiquick.js';
import { settings } from '../state.svelte.js';
import { aiStream } from '../engines.js';
import { preload, contextText, refreshGameContext } from './context.js';
import { WAX_TOOLS, PLAN_TOOL, runWaxTool } from './tools.js';
import { collect } from './project.js';

const ROLE = 'You are built into Veil WaX, a Luau script editor and executor for Roblox (Roblox\'s API and Luau types, task library, modern Luau syntax such as compound assignment, `continue`, string interpolation and type annotations). You can run Luau in the live client, type-check it, read and decompile client scripts, and edit the user\'s multi-file project. Never use emoji.';

// What working executor code and good-looking Roblox UI need. Without it the model reached for server APIs,
// parented UI where it never showed, and drew every window as default black frames with blue text.
const CRAFT = `
Code that works in WaX:
- Scripts run on this player's client, like a LocalScript with executor extras. Server-only APIs (DataStoreService, ServerStorage, ServerScriptService contents, MessagingService, HttpService:RequestAsync) do not work; what you change locally is seen only by this player unless it goes through the game's own remotes.
- Put UI in gethui() (a ScreenGui under CoreGui): build your own Frame inside it, or a ScreenGui (ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Sibling) parented to gethui().Parent. Give the root a unique Name and destroy any existing one with that name first, so running the script again replaces it instead of stacking copies.
- Wait for what you use: Players.LocalPlayer, player.Character or player.CharacterAdded:Wait(), :WaitForChild(name, 10). Guard game-specific paths and remote calls with checks or pcall; games differ.
- Keep connections in a table and disconnect them when the UI is closed or the script re-runs (store them on getgenv()).
- Don't invent APIs. When unsure of a Roblox or WaX function, look it up (roblox_api_search, roblox_api_doc, wax_api_search). getcustomasset is unavailable; images must be rbxassetid:// ids.

UI that looks designed, not default:
- Pick a palette for the request and keep it in one Theme table at the top: background, surface, raised surface, stroke, primary text, secondary text, one accent (plus accent hover). Not every UI is black with blue text: choose an accent that suits the purpose (e.g. violet, emerald, amber, coral, cyan), use it sparingly (primary button, active tab, toggle on, focus), and keep surfaces neutral. A good dark base: background 16,16,20; surface 24,24,30; raised 34,34,42; stroke 255,255,255 at Transparency 0.9; text 236,236,241; secondary 150,150,162. Light themes when asked.
- Every element: BorderSizePixel = 0, BackgroundColor3 set from the theme, AutoButtonColor = false on buttons (style hover and press yourself). Round with UICorner (6-12 px, the window 12-14), outline panels with UIStroke (1 px, ApplyStrokeMode Border), pad with UIPadding (10-16 px).
- Lay out with UIListLayout / UIGridLayout (Padding 6-10, SortOrder LayoutOrder) and AutomaticSize for text-sized items rather than hand-placed offsets; one spacing scale (4, 8, 12, 16, 24). Size the window with a UISizeConstraint so it fits a 1366x768 screen; center it with AnchorPoint 0.5, 0.5.
- Type: Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium) (also Montserrat, Nunito, Roboto, RobotoMono for code); title 18-20 SemiBold, body 14, captions 12 in the secondary color; left-align lists; TextTruncate AtEnd where text can overflow. No all-caps walls.
- Motion with TweenService: TweenInfo.new(0.16-0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out) for hover, press and open/close (fade plus a slight size or position move). Toggles are pill switches whose knob slides; sliders drag with UserInputService (InputBegan/InputChanged/InputEnded); a title bar drags the window; include close and minimize, and a keybind to show/hide.
- Structure bigger UIs: a sidebar or tab row, sections with small secondary-color headings, consistent component builders (makeButton, makeToggle, makeSlider) instead of repeated inline code.
- After building or changing UI with a game running, run it and call inspect_gui with its name: it measures the UI in the game and lists text that doesn't fit, things off screen or cut off, overlaps, low contrast and tiny text. Fix every problem it reports and check again. Don't call UI done without this.
- Icons: Builder Icons, the font Roblox's own UI uses, is in the client: a TextLabel with FontFace = Font.new("rbxasset://LuaPackages/Packages/_Index/BuilderIcons/BuilderIcons/BuilderIcons.json") and Text = an icon name ("gear", "eye", "magnifying-glass", "x", "chevron-small-down", "person-running"...) draws that icon. Use it instead of letters or emoji for icons.`;

// Veil's AI settings (Settings > Assistant): the same effort and persona as the main assistant.
const persona = () => {
  const p = settings.ai.persona ?? {};
  return [p.name && `Call the user ${p.name}.`, p.about && `About the user: ${p.about}`, p.custom && `The user's instructions for you: ${p.custom}`]
    .filter(Boolean)
    .join(' ');
};
const role = () => ROLE + CRAFT + (persona() ? '\n' + persona() : '');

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
  // Inline completion stays small and fast: the role without the long craft notes.
  const system = `${ROLE}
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

// The agent's instructions: it works on the whole project, with the open file as the usual focus.
export function agentSystem({ name, code, selection, problems }) {
  return `${role()}
You are the agent in WaX's side panel. You work on the user's project: a multi-file Luau codebase in folders that runs in the live Roblox client. You can read, create, edit, move and delete project files, type-check them, run them in the game, read the game's instances and decompile its scripts, and look up the Roblox and WaX APIs.

How you work:
- A question gets a direct answer; use tools only when they help.
- For a task with several steps, call update_plan first (two to six short steps), then keep it current: one step "active" at a time, finished ones "done".
- Change code through the file tools, never by pasting whole files into your reply. Read a file (read_project_file) before editing it. Use edit_project_file for changes to an existing file and write_project_file for new files. For bigger features, split the code into modules in folders (for example lib/, ui/) and connect them with require("lib/name"): Run bundles a script with every project file it requires.
- After changing code, call typecheck_project and fix what it reports. It follows require() between project files, so calling a function another module doesn't have, or with the wrong arguments, shows up there. When a game is running and the code is meant to run, run it with run_project_file and check the output; fix errors and run again.
- Edits: copy the text to find exactly as read_project_file showed it, without the line numbers. The tool's reply shows the changed lines as they are now; you don't need to read the file again to check an edit.
- Long tasks: older steps are folded into a work log in the conversation. Trust it: don't re-read files you already changed unless you need lines you haven't seen, and pick up from the plan.
- The library comes with "Veil Menu" (folder Veil Menu, entry Veil Menu/main), Veil's own menu: a worked example of a multi-file project, its UI kit (ui/kit, ui/controls) and modules. Read it for patterns when useful; don't change it unless the user asks you to.
- To learn about the game, use game_info, game_tree, search_instances and read_instance before guessing names or paths.
- When you are done, reply with a short summary: what you changed (file names) and anything the user has to do. Don't repeat code the tools already wrote.
- Write modern Luau (task library, compound assignment, string interpolation, type annotations where they help). Never use emoji.

The open file is "${name}":
\`\`\`lua
${code}
\`\`\`${selection ? `\n\nSelected in the editor:\n\`\`\`lua\n${selection}\n\`\`\`` : ''}${problemsText(problems)}${contextText()}`;
}

// What each tool is doing, in words, for the step list under the answer.
const STEP = {
  roblox_api_search: (a) => `Searching Roblox's docs for "${a.query}"`,
  roblox_api_doc: (a) => `Reading the docs for ${a.symbol}`,
  wax_api_search: (a) => `Searching the WaX docs for "${a.query}"`,
  game_tree: (a) => `Reading the game's layout${a.path && a.path !== 'game' ? ` under ${a.path}` : ''}`,
  read_game_file: (a) => `Reading ${a.path}`,
  read_instance: (a) => `Reading ${a.path}`,
  inspect_gui: (a) => (a.name ? `Measuring the ${a.name} UI` : 'Listing the UIs on screen'),
  search_instances: (a) => `Searching the game for ${[a.query && `"${a.query}"`, a.class].filter(Boolean).join(' ') || 'instances'}`,
  game_info: () => 'Reading the game info',
  list_game_files: (a) => `Listing ${a.path || 'the services'}`,
  search_scripts: (a) => `Searching scripts for "${a.query}"`,
  get_script_bytecode: (a) => `Reading the bytecode of ${a.path}`,
  decompile_script: (a) => `Decompiling ${a.path}`,
  disassemble_script: (a) => `Disassembling ${a.path}`,
  diagnose_script: (a) => `Checking ${a.path}`,
  remote_spy: (a) => `RemoteSpy: ${a.action}`,
  decompile_bytecode: () => 'Decompiling bytecode',
  run_luau: () => 'Running a snippet in the game',
  typecheck_luau: () => 'Type-checking',
  typecheck_project: () => 'Type-checking the project',
  run_project_file: (a) => `Running ${a.path} in the game`,
  list_project_files: () => 'Listing the project',
  read_project_file: (a) => `Reading ${a.path}`,
  write_project_file: (a) => `Writing ${a.path}`,
  edit_project_file: (a) => `Editing ${a.path}`,
  delete_project_file: (a) => `Deleting ${a.path}`,
  move_project_file: (a) => `Moving ${a.path} to ${a.to}`,
  open_project_file: (a) => `Opening ${a.path}`,
};
const stepLabel = (name, args) => {
  try {
    return (STEP[name] || (() => name.replace(/_/g, ' ')))(args);
  } catch {
    return name;
  }
};
const failed = (r) => /^(Failed|No game is running|Not found|not found|Unknown tool|Type checker unavailable|compile error|load error|No project file|error: )/.test(r);

// The agent: streams into `turn`, a reactive object the panel renders —
//   turn.parts: [{ text } | { step: { tool, label, state: 'run'|'ok'|'bad', detail?, result? } }] in order,
//   turn.plan: [{ title, status }] (from update_plan), turn.changes: file changes (lib/wax/project.js) to review.
// onUpdate() is called after each change so the panel can keep the newest part in view.
export async function agent({ name, code, selection, problems, history = [], question }, turn, signal, onUpdate = () => {}) {
  await preload();
  await refreshGameContext();
  turn.parts ??= [];
  turn.changes ??= [];
  collect(turn.changes);
  const head = [{ role: 'system', content: agentSystem({ name, code, selection, problems }) }, ...history];
  const ask = { role: 'user', content: question };
  // Each round: { assistant, tools: [tool messages], log: one line per call for the work log }.
  const rounds = [];
  const condensed = []; // log lines of rounds folded out of the conversation
  const tools = [...WAX_TOOLS, PLAN_TOOL];
  const say = (t) => {
    const last = turn.parts.at(-1);
    if (last && 'text' in last) last.text += t;
    else turn.parts.push({ text: t });
    onUpdate();
  };
  // What the model sees: older rounds fold into a work log (the server takes at most 200 messages, and old file
  // reads only crowd the context), recent ones stay whole; reasoning goes back only for the newest rounds.
  const conversation = () => {
    while (rounds.length > 1 && (rounds.length > KEEP_ROUNDS || messageCount() > MAX_MESSAGES)) condensed.push(...rounds.shift().log);
    const out = [...head];
    out.push(condensed.length ? { role: 'user', content: `${question}\n\n${workLog(condensed, turn)}` } : ask);
    rounds.forEach((r, i) => {
      const age = rounds.length - 1 - i;
      out.push({ ...r.assistant, reasoning_content: age < KEEP_REASONING ? r.assistant.reasoning_content : '' });
      for (const t of r.tools) out.push(age < KEEP_FULL_RESULTS || t.content.length <= 1500 ? t : { ...t, content: t.content.slice(0, 1500) + `\n… (trimmed from ${t.content.length} characters; read it again if you need the rest)` });
    });
    return out;
  };
  const messageCount = () => head.length + 1 + rounds.reduce((n, r) => n + 1 + r.tools.length, 0);
  try {
    for (let round = 0; round < ROUNDS; round++) {
      const stream = await aiStream({ effort: settings.ai.effort, messages: conversation(), tools }, signal);
      const reader = stream.pipeThrough(new TextDecoderStream()).getReader();
      signal.addEventListener('abort', () => reader.cancel().catch(() => {}), { once: true });
      let buf = '';
      let answer = '';
      let reasoning = '';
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
          if (m.r) reasoning += m.r;
          if (m.c) {
            answer += m.c;
            say(m.c);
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
      if (signal.aborted) return;
      const real = calls.filter(Boolean);
      if (!real.length) return;
      const current = {
        // DeepSeek's thinking mode needs a tool-calling turn's reasoning back, or it loses the thread between rounds.
        assistant: { role: 'assistant', content: answer, reasoning_content: reasoning, tool_calls: real.map((c) => ({ id: c.id, type: 'function', function: { name: c.name, arguments: c.args || '{}' } })) },
        tools: [],
        log: [],
      };
      rounds.push(current);
      for (const c of real) {
        if (signal.aborted) return;
        let args = {};
        try {
          args = JSON.parse(c.args || '{}');
        } catch {}
        if (c.name === 'update_plan') {
          turn.plan = (Array.isArray(args.steps) ? args.steps : []).map((x) => ({ title: String(x.title ?? ''), status: ['pending', 'active', 'done'].includes(x.status) ? x.status : 'pending' }));
          onUpdate();
          current.tools.push({ role: 'tool', tool_call_id: c.id, content: 'Plan updated.' });
          continue;
        }
        turn.parts.push({ step: { tool: c.name, label: stepLabel(c.name, args), state: 'run' } });
        const step = turn.parts.at(-1).step;
        onUpdate();
        let result;
        try {
          result = String(await runWaxTool(c.name, args));
        } catch (e) {
          result = 'Failed: ' + (e?.message || e);
        }
        step.state = failed(result) ? 'bad' : 'ok';
        step.detail = step.state === 'bad' ? result.split('\n')[0].slice(0, 200) : summary(c.name, result);
        step.result = result.length > 4000 ? result.slice(0, 4000) + '\n…' : result;
        onUpdate();
        current.tools.push({ role: 'tool', tool_call_id: c.id, content: result.slice(0, 60000) });
        const line = `- ${step.label}: ${step.state === 'bad' ? 'FAILED ' + step.detail : step.detail || result.split('\n')[0].slice(0, 160)}`;
        current.log.push(line);
        (turn.log ??= []).push(line);
      }
    }
    turn.cutoff = true;
    say(`\n\n_Paused after ${ROUNDS} rounds of tool use. Say "continue" and I'll pick up from the work log._`);
  } finally {
    collect(null);
  }
}

// How much of a long run the model sees in full (see conversation() in agent()).
const ROUNDS = 150;
const KEEP_ROUNDS = 24;
const KEEP_FULL_RESULTS = 6;
const KEEP_REASONING = 8;
const MAX_MESSAGES = 170;

// The steps folded out of the conversation (and, from Chat.svelte, an earlier turn's steps), with the plan and the files changed so far: enough to carry on
// without reading everything again.
export function workLog(lines, turn) {
  const plan = turn.plan?.length ? `\nPlan:\n${turn.plan.map((s) => `- [${s.status}] ${s.title}`).join('\n')}` : '';
  const files = turn.changes?.length ? `\nFiles changed so far: ${[...new Set(turn.changes.map((c) => `${c.kind} ${c.path}`))].join(', ')}` : '';
  const recent = lines.slice(-80);
  return `[Work log: you already did these steps in this task (older ones condensed). Don't redo them; files you changed are saved as you left them.${plan}${files}\nSteps:\n${lines.length > recent.length ? `- (${lines.length - recent.length} earlier steps)\n` : ''}${recent.join('\n')}]`;
}

// A few words about a successful result, shown beside the step.
function summary(tool, r) {
  if (tool === 'typecheck_project' || tool === 'typecheck_luau') return /^No problems/.test(r) ? 'no problems' : `${r.split('\n').filter((l) => /^\s*line \d+/.test(l)).length} problem(s)`;
  if (tool === 'run_project_file' || tool === 'run_luau') return /(^|\n)error: /.test(r) ? 'error' : r === '(no output)' ? 'no output' : `${r.split('\n').length} line(s) of output`;
  if (/^(Wrote|Created|Edited|Deleted|Moved|Opened) /.test(r)) return '';
  return '';
}
