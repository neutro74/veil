<script>
  import { settings, session, live } from '../../lib/state.svelte.js';
  import Group from '../ui/Group.svelte';
  import Row from '../ui/Row.svelte';
  import Switch from '../ui/Switch.svelte';
  import Segmented from '../ui/Segmented.svelte';

  function sleepNow() {
    for (const t of session.tabs) if (t.id !== session.activeId && live[t.id]) live[t.id].awake = false;
  }
</script>

<Group>
  <Row label="Reopen tabs on start" desc="Restores your tabs and groups when Veil opens.">
    <Switch bind:checked={settings.tabs.restore} />
  </Row>
  <Row label="New tabs open">
    <Segmented bind:value={settings.tabs.position} options={[{ value: 'after', label: 'Next' }, { value: 'end', label: 'At end' }]} />
  </Row>
  <Row label="Sleep background tabs" desc="Unloads tabs you have not looked at, to save memory." stack>
    <Segmented
      bind:value={settings.tabs.sleepMinutes}
      options={[{ value: 0, label: 'Never' }, { value: 10, label: '10 min' }, { value: 30, label: '30 min' }, { value: 60, label: '1 hour' }]}
    />
  </Row>
  <Row label="Free memory now" desc="Unloads every background tab immediately. The active tab stays.">
    <button class="btn" onclick={sleepNow}>Sleep background tabs</button>
  </Row>
  <Row label="Bookmarks bar" desc="Under the toolbar in the top bar layout.">
    <Switch bind:checked={settings.bookmarksBar} />
  </Row>
</Group>

<Group title="Pages">
  <Row label="Scrollbars" desc="Hidden keeps pages clean; you can still scroll.">
    <Segmented bind:value={settings.pageScrollbars} options={[{ value: 'hidden', label: 'Hidden' }, { value: 'site', label: "Site's own" }]} />
  </Row>
  <Row label="Full address" desc="Show https:// and the whole address in the address bar.">
    <Switch bind:checked={settings.fullUrl} />
  </Row>
</Group>
