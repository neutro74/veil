<script>
  // A read-only Luau block in Veil's code colours (the assistant's answers, previews).
  import { highlightCode } from '@lezer/highlight';
  import { colors } from '../../../lib/cmtheme.js';
  import { luau } from '../../../lib/luau.js';

  let { code } = $props();
  const parser = luau().parser;
  const spans = $derived.by(() => {
    const out = [];
    try {
      highlightCode(code, parser.parse(code), colors, (text, cls) => out.push({ text, cls }), () => out.push({ text: '\n', cls: '' }));
    } catch {
      out.push({ text: code, cls: '' });
    }
    return out;
  });
</script>

<pre class="code">{#each spans as s}{#if s.cls}<span class={s.cls}>{s.text}</span>{:else}{s.text}{/if}{/each}</pre>

<style>
  .code {
    margin: 0;
    padding: 10px 12px;
    overflow-x: auto;
    font-family: var(--mono);
    font-size: 12px;
    line-height: 1.55;
    tab-size: 4;
    color: var(--text);
  }
</style>
