<script>
  // Discord's web app through the proxy, kept loaded once opened. Its title gives the unread count ("(3) Discord").
  // Veil's loader shows until Discord draws anything of its own (it has its own loading animation after that).
  import ProxyFrame from './ui/ProxyFrame.svelte';
  import AppLoader from './ui/AppLoader.svelte';
  import DiscordGlyph from './icons/DiscordGlyph.svelte';
  import { discord, closeDiscord } from '../lib/discord.svelte.js';
  import { ui } from '../lib/state.svelte.js';
  import { newTab } from '../lib/tabs.svelte.js';
  import { go } from '../lib/shards.js';
  import { RotateCw, ExternalLink } from '@lucide/svelte';

  let iframe = $state();
  $effect(() => {
    const id = setInterval(() => {
      let d;
      try {
        d = iframe?.contentDocument;
      } catch {
        return;
      }
      if (!d) return;
      const m = /^\((\d+)\)/.exec(d.title || '');
      discord.unread = m ? Number(m[1]) : 0;
      if (!discord.ready) {
        const mount = d.getElementById('app-mount');
        const drawn = mount?.firstElementChild && mount.getBoundingClientRect().height > 0;
        if (drawn || (d.readyState === 'complete' && d.body?.childElementCount && d.title)) discord.ready = true;
      }
    }, 400);
    return () => clearInterval(id);
  });
  function reload() {
    discord.ready = false;
    discord.reload++;
  }
</script>

<div class="df">
  <button class="stop" onclick={() => { closeDiscord(); ui.app = null; }} title="Close Discord and free its memory" aria-label="Close Discord">×</button>
  <ProxyFrame url="https://discord.com/app" bind:iframe title="Discord" reloadKey={discord.reload} allow="fullscreen; autoplay; microphone; camera; display-capture; clipboard-read; clipboard-write; screen-wake-lock" />
  {#if !discord.ready}
    {#key discord.reload}
      <AppLoader icon={DiscordGlyph} label="Discord" after={40000}>
        {#snippet slow()}
          <span>Discord is slow to answer.</span>
          <button onclick={reload}><RotateCw size={14} /> Try again</button>
          <button onclick={() => (newTab('https://discord.com/app'), go('browse'))}><ExternalLink size={14} /> Open in a tab</button>
        {/snippet}
      </AppLoader>
    {/key}
  {/if}
</div>

<style>
  .df {
    position: absolute;
    inset: 0;
    background: #1a1a1e;
  }
  .stop {
    position: absolute;
    top: 10px;
    right: 10px;
    z-index: 4;
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    border-radius: 50%;
    background: rgba(10, 10, 14, 0.65);
    color: #fff;
    font-size: 20px;
    line-height: 1;
    backdrop-filter: blur(10px);
    opacity: 0.35;
    transition: opacity 160ms, background 160ms;
  }
  .stop:hover {
    opacity: 1;
    background: rgba(10, 10, 14, 0.9);
  }
  .df :global(iframe) {
    background: #1a1a1e;
  }
</style>
