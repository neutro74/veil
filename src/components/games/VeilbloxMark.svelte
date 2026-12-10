<script>
  // The Veilblox mark (the tile with Veil's eyes), as in Veilblox's favicon.
  let { size = 20 } = $props();
  const id = 'vbm' + Math.random().toString(36).slice(2, 8);
</script>

<svg width={size} height={size} viewBox="0 0 32 32" aria-hidden="true">
  <defs>
    <linearGradient id="{id}g" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#ffffff" />
      <stop offset="1" stop-color="#c9cbd6" />
    </linearGradient>
    <mask id="{id}m">
      <rect width="32" height="32" fill="#fff" />
      <path d="M11.1 15.6a2 2.6 0 1 0 4 0a2 2.6 0 1 0 -4 0zM16.9 15.6a2 2.6 0 1 0 4 0a2 2.6 0 1 0 -4 0z" fill="#000" transform="rotate(-14 16 16)" />
    </mask>
  </defs>
  <rect x="5.5" y="5.5" width="21" height="21" rx="5.2" transform="rotate(14 16 16)" fill="url(#{id}g)" mask="url(#{id}m)" />
</svg>
