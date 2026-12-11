<script>
  // Veil WaX's settings, shown in the panel in place of the editor.
  import { fade } from 'svelte/transition';
  import Switch from '../../ui/Switch.svelte';
  import Segmented from '../../ui/Segmented.svelte';
  import Slider from '../../ui/Slider.svelte';
  import { prefs, resetPrefs, keyLabel } from '../../../lib/wax/store.svelte.js';
  import { executorReady } from '../../../lib/wax/exec.js';
  import { ArrowLeft } from '@lucide/svelte';

  let { onclose } = $props();
  let recording = $state(false);

  function record(e) {
    if (!recording) return;
    e.preventDefault();
    e.stopPropagation();
    if (e.key === 'Escape') return void (recording = false);
    if (/^(Control|Shift|Alt|Meta)/.test(e.key) || !e.code) return;
    if (!e.ctrlKey && !e.altKey) return; // needs Ctrl or Alt, so it doesn't type into the game
    prefs.key = { ctrl: e.ctrlKey, shift: e.shiftKey, alt: e.altKey, code: e.code };
    recording = false;
  }
</script>

<svelte:window onkeydowncapture={record} />

<div class="settings" in:fade|global={{ duration: 180 }} out:fade|global={{ duration: 140 }}>
  <header>
    <button class="back" onclick={onclose} aria-label="Back"><ArrowLeft size={15} /></button>
    <b>Settings</b>
  </header>
  <div class="body">
    <section>
      <h3>Panel</h3>
      <div class="row"><span>Position</span><Segmented bind:value={prefs.dock} options={[{ value: 'left', label: 'Left' }, { value: 'right', label: 'Right' }, { value: 'float', label: 'Floating' }]} /></div>
      <div class="row"><span>Opacity</span><Slider bind:value={prefs.opacity} min={0.5} max={1} step={0.05} format={(v) => Math.round(v * 100) + '%'} /></div>
      <div class="row">
        <span>Shortcut<small>Opens and closes Veil WaX, also in a game</small></span>
        <button class="key" class:rec={recording} onclick={() => (recording = !recording)}>{recording ? 'Press keys…' : keyLabel()}</button>
      </div>
      <div class="row"><span>Script library</span><Switch bind:checked={prefs.library} /></div>
    </section>
    <section>
      <h3>Editor</h3>
      <div class="row"><span>Font size</span><Slider bind:value={prefs.fontSize} min={11} max={18} step={1} format={(v) => v + ' px'} /></div>
      <div class="row"><span>Indent with</span><Segmented bind:value={prefs.indent} options={[{ value: 'tabs', label: 'Tabs' }, { value: 'spaces', label: 'Spaces' }]} /></div>
      <div class="row"><span>Word wrap</span><Switch bind:checked={prefs.wrap} /></div>
      <div class="row"><span>Minimap</span><Switch bind:checked={prefs.minimap} /></div>
      <div class="row"><span>Format on save<small>Ctrl+S formats with StyLua</small></span><Switch bind:checked={prefs.formatOnSave} /></div>
    </section>
    <section>
      <h3>Checking</h3>
      <div class="row"><span>Strict type checking<small>Like --!strict at the top of every script. A script's own --!strict or --!nonstrict wins.</small></span><Switch bind:checked={prefs.strict} /></div>
      <div class="row"><span>Check before Run<small>Type-check the whole script and stop on errors before sending it to the game.</small></span><Switch bind:checked={prefs.checkBeforeRun} /></div>
    </section>
    <section>
      <h3>Assistant</h3>
      <div class="row"><span>Inline suggestions<small>Grey suggestions as you type; Tab takes one. Each pause asks your AI model.</small></span><Switch bind:checked={prefs.suggestions} /></div>
      <p class="note">The assistant uses the model and keys in Veil's Settings › Assistant. Ctrl+K asks for a change where the cursor is.</p>
    </section>
    <section>
      <h3>Diagnostics</h3>
      <div class="row"><span>Executor</span><b>{executorReady() ? 'connected' : 'not connected'}</b></div>
      <div class="row"><span>RemoteSpy</span><b>auto-start</b></div>
      <div class="row"><span>Hooks</span><b>native</b></div>
      <div class="row"><span>Drawing fonts</span><b>atlas</b></div>
      <div class="row"><span>Actors</span><b>single shared runtime</b></div>
    </section>
    <button class="reset" onclick={resetPrefs}>Reset settings</button>
  </div>
</div>

<style>
  .settings {
    position: absolute;
    inset: 0;
    display: flex;
    flex-direction: column;
    background: var(--bg);
    z-index: 5;
  }
  header {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 44px;
    padding: 0 12px 0 8px;
    flex: none;
    border-bottom: 1px solid var(--line);
  }
  header b {
    font-weight: 600;
  }
  .back {
    display: grid;
    place-items: center;
    width: 28px;
    height: 28px;
    border-radius: 8px;
    color: var(--muted);
  }
  .back:hover {
    background: var(--hover);
    color: var(--text);
  }
  .body {
    flex: 1;
    overflow-y: auto;
    /* A centred 620 px column; the padding keeps the scrollbar at the panel's edge. */
    padding: 6px max(20px, calc((100% - 620px) / 2)) 20px;
  }
  h3 {
    margin: 16px 0 4px;
    color: var(--faint);
    font-size: 11.5px;
    font-weight: 500;
  }
  .row b {
    font-weight: 500;
    color: var(--text);
    font-size: 12.5px;
  }
  .row {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 16px;
    min-height: 44px;
    font-size: 13px;
  }
  .row > span {
    display: grid;
    gap: 2px;
  }
  small {
    color: var(--faint);
    font-size: 12px;
  }
  .key {
    min-width: 110px;
    height: 30px;
    padding: 0 12px;
    border-radius: 8px;
    border: 1px solid var(--line);
    background: var(--surface2);
    color: var(--text);
    font-family: var(--mono);
    font-size: 12px;
  }
  .key.rec {
    border-color: var(--accent);
    color: var(--accent);
  }
  .row :global(.slider) {
    width: 180px;
  }
  .row :global(.slider .val) {
    min-width: 40px;
    white-space: nowrap;
    text-align: right;
    font-size: 12px;
    color: var(--muted);
  }
  .note {
    margin: 8px 0 0;
    color: var(--faint);
    font-size: 12px;
    line-height: 1.5;
  }
  .reset {
    margin-top: 20px;
    padding: 7px 14px;
    border-radius: 99px;
    border: 1px solid var(--line);
    color: var(--muted);
    font-size: 12.5px;
  }
  .reset:hover {
    color: var(--text);
    background: var(--hover);
  }
</style>
