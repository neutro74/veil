// Discord in the Apps Shard: the real Discord web app through the proxy. Once opened it stays loaded (calls and
// messages carry on) while you're elsewhere; its unread count comes from its tab title.
export const discord = $state({ opened: false, unread: 0, mention: false, ready: false, reload: 0 });

// Discord keeps calls and messages alive while you are elsewhere, which is deliberate but costs a full web
// app's memory. This is the explicit way out: the iframe is unmounted and a later open starts fresh.
export function closeDiscord() {
  discord.opened = false;
  discord.ready = false;
  discord.unread = 0;
  discord.mention = false;
  discord.reload++;
}
