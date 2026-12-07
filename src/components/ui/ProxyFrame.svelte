<script>
  // A page through the proxy outside the browser's tabs (a game in the Games Shard, say).
  import { onMount, onDestroy } from 'svelte';
  import { settings } from '../../lib/state.svelte.js';
  import { prepare, attach } from '../../lib/engines.js';

  let { url, onload = null, reloadKey = 0, iframe = $bindable(), title = 'Game', allow = 'fullscreen; autoplay; gamepad; pointer-lock; clipboard-write' } = $props();
  let handle = null;
  let dead = false;
  let error = $state('');

  onMount(async () => {
    try {
      await prepare(settings.engine);
      const h = await attach(iframe, settings.engine);
      if (dead) {
        h.dispose?.();
        return;
      }
      handle = h;
      handle.go(url);
    } catch (e) {
      error = e.message || String(e);
    }
  });
  onDestroy(() => {
    dead = true;
    handle?.dispose?.();
    handle = null;
  });
  $effect(() => {
    reloadKey;
    if (reloadKey && handle) handle.go(url);
  });
</script>

{#if error}<div class="err">{error}</div>{/if}
<iframe bind:this={iframe} {title} {allow} allowfullscreen onload={() => onload?.()}></iframe>

<style>
  iframe {
    width: 100%;
    height: 100%;
    border: 0;
    display: block;
    background: #000;
  }
  .err {
    position: absolute;
    inset: 0;
    display: grid;
    place-items: center;
    color: var(--muted);
  }
</style>
