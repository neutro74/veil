// The games in the Games Shard. GameBox's built-in games run in Veil's own player (public/play/) with their
// engines and packs loaded from the neutro74/gb-build repository; Garry's Web runs on its own engine.
// Web ports (Eaglercraft, the emulated classics and the rest) are downloaded at build time by
// scripts/vendor-games.mjs into public/games/<id>/ and run in the same player as a same-origin frame.
// Art comes from Steam through the Pi for appid games, or from public/covers/ for the ports.
import { wispUrl, BASE, asset } from './engines.js';
import { ASSETS } from './assets.gen.js';
import { account } from './account.svelte.js';

export const GAMEBOX = { repo: 'neutro74/gb-build', ref: 'main' };
export const GARRYS_WEB_ROOT = new URL('play/g/gweb/', BASE).href;
export const GARRYS_WEB = GARRYS_WEB_ROOT + 'web/index.html';

export const GAMES = [
  // GameBox: the Source games, Terraria and Deltarune.
  { id: 'hl2', title: 'Half-Life 2', appid: 220, year: 2004, kind: 'Shooter', about: 'Gordon Freeman returns to a City 17 under alien rule. The physics, the gravity gun, the ride.' },
  { id: 'gmod', title: "Garry's Mod", appid: 4000, year: 2006, kind: 'Sandbox', about: 'Build anything with the Source engine’s props and tools, with friends. Runs on Garry’s Web, with its addons, workshop and servers.', gweb: true },
  { id: 'portal', title: 'Portal', appid: 400, year: 2007, kind: 'Puzzle', about: 'Think with portals through Aperture Science’s test chambers, with GLaDOS watching.' },
  { id: 'ep1', title: 'Half-Life 2: Episode One', appid: 380, year: 2006, kind: 'Shooter', about: 'Escape City 17 with Alyx as the Citadel’s core falls apart.' },
  { id: 'ep2', title: 'Half-Life 2: Episode Two', appid: 420, year: 2007, kind: 'Shooter', about: 'Out into the countryside, racing the Combine to the White Forest base.' },
  { id: 'lostcoast', title: 'Half-Life 2: Lost Coast', appid: 340, year: 2005, kind: 'Shooter', about: 'A short cliffside level made to show off HDR lighting.' },
  { id: 'hl1', port: 'Xash3D', title: 'Half-Life', appid: 70, year: 1998, kind: 'Shooter', about: 'The Black Mesa incident, from the tram ride in. The game’s own files on Xash3D, an open-source rebuild of its engine.' },
  { id: 'opfor', port: 'Xash3D', title: 'Half-Life: Opposing Force', appid: 50, year: 1999, kind: 'Shooter', about: 'Black Mesa again, as a marine sent to clean it up.' },
  { id: 'bshift', port: 'Xash3D', title: 'Half-Life: Blue Shift', appid: 130, year: 2001, kind: 'Shooter', about: 'Black Mesa through the eyes of security guard Barney Calhoun.' },
  { id: 'terraria', title: 'Terraria', appid: 105600, year: 2011, kind: 'Sandbox', about: 'Dig, build, fight and explore a 2D world full of bosses and loot.' },
  { id: 'deltarune', port: 'Butterscotch runner', title: 'Deltarune', appid: 1671210, year: 2018, kind: 'RPG', about: 'Toby Fox’s RPG of a dark world under the school, where nobody has to die. The game’s own files, on Butterscotch, a rebuilt GameMaker runner.' },

  // Eaglercraft (Minecraft Java's own code, converted to run in the browser): self-hosted official offline builds, chunked by the vendor script. Multiplayer is the
  // client's own WebSocket path to the public Eagler relays, so it must stay a plain same-origin frame.
  { id: 'mc-263', title: 'Minecraft 26.3', year: 2026, kind: 'Sandbox', port: 'Eaglercraft', web: 'games/mc-263/', cover: 'covers/mc-263.jpg', hero: 'covers/mc-263-hero.jpg', about: 'Minecraft’s newest blocks, mobs and biomes, as Eaglercraft 26.3. Multiplayer through the public Eagler relays.' },
  { id: 'mc-188', title: 'Minecraft 1.8.8', year: 2014, kind: 'Sandbox', port: 'Eaglercraft', web: 'games/mc-188/', cover: 'covers/mc-188.jpg', hero: 'covers/mc-188-hero.jpg', about: 'The 1.8.8 combat and building era, as EaglercraftX. Multiplayer through the public Eagler relays.' },
  { id: 'mc-1122', title: 'Minecraft 1.12.2', year: 2017, kind: 'Sandbox', port: 'Eaglercraft', web: 'games/mc-1122/', cover: 'covers/mc-1122.jpg', hero: 'covers/mc-1122-hero.jpg', about: 'The World of Color update: concrete, terracotta, parrots and the recipe book, in the browser.' },
  { id: 'mc-152', title: 'Minecraft 1.5.2', year: 2013, kind: 'Sandbox', port: 'Eaglercraft', web: 'games/mc-152/', cover: 'covers/mc-152.jpg', hero: 'covers/mc-152-hero.jpg', about: 'The original Eaglercraft: the Redstone-update era, light on hardware and still loved on school Chromebooks.' },

  // Eaglercraft 1.6.4 modpacks. Each archive carries a self-contained offline HTML; only that file is shipped.
  { id: 'mc-mod-ultimate', title: 'Minecraft 1.6.4 Ultimate', year: 2013, kind: 'Modded', port: 'Eaglercraft modpack', web: 'games/mc-mod-ultimate/', cover: 'covers/mc-mod-ultimate.jpg', hero: 'covers/mc-mod-ultimate-hero.jpg', about: 'Eaglercraft 1.6.4 with every mod the Eagler Modpack has ported: the tech, magic and exploration packs together. Needs the most memory; single-player.' },
  { id: 'mc-mod-magic', title: 'Minecraft 1.6.4 Magic', year: 2013, kind: 'Modded', port: 'Eaglercraft modpack', web: 'games/mc-mod-magic/', cover: 'covers/mc-mod-magic.jpg', hero: 'covers/mc-mod-magic-hero.jpg', about: 'Eaglercraft 1.6.4 with Thaumcraft, Witchery, Twilight Forest, the Aether, Lycanites Mobs and Tinkers’ Construct. Single-player.' },
  { id: 'mc-mod-tech', title: 'Minecraft 1.6.4 Tech', year: 2013, kind: 'Modded', port: 'Eaglercraft modpack', web: 'games/mc-mod-tech/', cover: 'covers/mc-mod-tech.jpg', hero: 'covers/mc-mod-tech-hero.jpg', about: 'Eaglercraft 1.6.4 with IndustrialCraft 2, BuildCraft, Thermal Expansion, Applied Energistics, Big Reactors and Galacticraft. Single-player.' },
  { id: 'mc-mod-skyfactory', title: 'Minecraft 1.6.4 SkyFactory', year: 2013, kind: 'Modded', port: 'Eaglercraft modpack', web: 'games/mc-mod-skyfactory/', cover: 'covers/mc-mod-skyfactory.jpg', hero: 'covers/mc-mod-skyfactory-hero.jpg', about: 'Eaglercraft 1.6.4 with Ex Nihilo’s sieves and hammers for skyblock play, plus Applied Energistics, Thermal Expansion and Big Reactors. Single-player.' },
  { id: 'mc-mod-explore', title: 'Minecraft 1.6.4 Explore', year: 2013, kind: 'Modded', port: 'Eaglercraft modpack', web: 'games/mc-mod-explore/', cover: 'covers/mc-mod-explore.jpg', hero: 'covers/mc-mod-explore-hero.jpg', about: 'Eaglercraft 1.6.4 with Biomes O’ Plenty, Twilight Forest, the Aether, Galacticraft, Roguelike Dungeons and Lycanites Mobs. Single-player.' },
  { id: 'mc-mod-lite', title: 'Minecraft 1.6.4 Lite', year: 2013, kind: 'Modded', port: 'Eaglercraft modpack', web: 'games/mc-mod-lite/', cover: 'covers/mc-mod-lite.jpg', hero: 'covers/mc-mod-lite-hero.jpg', about: 'Eaglercraft 1.6.4 with a lighter set of the big mods (IndustrialCraft 2, BuildCraft, Thaumcraft, Tinkers’ Construct) for machines that can’t run Ultimate. Single-player.' },
  { id: 'mc-mod-vanilla', title: 'Minecraft 1.6.4 Vanilla', year: 2013, kind: 'Sandbox', port: 'Eaglercraft modpack', web: 'games/mc-mod-vanilla/', cover: 'covers/mc-mod-vanilla.jpg', hero: 'covers/mc-mod-vanilla-hero.jpg', about: 'Eaglercraft 1.6.4 with no content mods, just Not Enough Items, Inventory Tweaks and Damage Indicators. Single-player.' },

  // Emulated classics: EmulatorJS + the ROM, both served from this app.
  { id: 'emu-nes-smb3', title: 'Super Mario Bros. 3', year: 1988, kind: 'Platformer', port: 'NES', web: 'games/emu-nes-smb3/', cover: 'covers/emu-nes-smb3.jpg', hero: 'covers/emu-nes-smb3-hero.jpg', about: 'Mario’s leaf-tailed 1988 adventure across eight worlds, with the Tanooki suit and the Koopalings.' },
  { id: 'emu-nes-zelda', title: 'The Legend of Zelda', year: 1986, kind: 'Adventure', port: 'NES', web: 'games/emu-nes-zelda/', cover: 'covers/emu-nes-zelda.jpg', hero: 'covers/emu-nes-zelda-hero.jpg', about: 'The original open-world quest: nine dungeons, the Triforce, and a sword you have to find yourself.' },
  { id: 'emu-snes-smw', title: 'Super Mario World', year: 1990, kind: 'Platformer', port: 'SNES', web: 'games/emu-snes-smw/', cover: 'covers/emu-snes-smw.jpg', hero: 'covers/emu-snes-smw-hero.jpg', about: 'Dinosaur Land, Yoshi, the Cape Feather and the Star Road, in the 16-bit Mario that set the template.' },
  { id: 'emu-snes-alttp', title: 'A Link to the Past', year: 1991, kind: 'Adventure', port: 'SNES', web: 'games/emu-snes-alttp/', cover: 'covers/emu-snes-alttp.jpg', hero: 'covers/emu-snes-alttp-hero.jpg', about: 'Link’s 16-bit quest through Hyrule and the Dark World, with the Master Sword and the seven maidens.' },
  { id: 'emu-snes-metroid', title: 'Super Metroid', year: 1994, kind: 'Action', port: 'SNES', web: 'games/emu-snes-metroid/', cover: 'covers/emu-snes-metroid.jpg', hero: 'covers/emu-snes-metroid-hero.jpg', about: 'Samus on Zebes: the map, the upgrades and the atmosphere that made the search-action genre.' },
  { id: 'emu-n64-sm64', title: 'Super Mario 64', year: 1996, kind: 'Platformer', port: 'N64', web: 'games/emu-n64-sm64/', cover: 'covers/emu-n64-sm64.jpg', hero: 'covers/emu-n64-sm64-hero.jpg', about: 'Princess Peach’s castle and 120 Power Stars, in the game that wrote the 3D platformer rulebook.' },
  { id: 'emu-n64-oot', title: 'Ocarina of Time', year: 1998, kind: 'Adventure', port: 'N64', web: 'games/emu-n64-oot/', cover: 'covers/emu-n64-oot.jpg', hero: 'covers/emu-n64-oot-hero.jpg', about: 'Link’s time-travelling quest across Hyrule, from the Great Deku Tree to the battle with Ganon.' },
  { id: 'emu-gb-tetris', title: 'Tetris', year: 1989, kind: 'Puzzle', port: 'Game Boy', web: 'games/emu-gb-tetris/', cover: 'covers/emu-gb-tetris.jpg', hero: 'covers/emu-gb-tetris-hero.jpg', about: 'The Game Boy pack-in that sold the handheld: line clears, the Rocket and the endless chase for a higher score.' },
  { id: 'emu-gba-emerald', title: 'Pokémon Emerald', year: 2004, kind: 'RPG', port: 'GBA', web: 'games/emu-gba-emerald/', cover: 'covers/emu-gba-emerald.jpg', hero: 'covers/emu-gba-emerald-hero.jpg', about: 'Hoenn, Team Aqua and Magma, and the Battle Frontier: the definitive third version of Gen III.' },
];

// Modern WASM/JS ports mirrored under public/play/g/. The play service worker gives these the
// cross-origin isolation some engines need; their files are served from Veil, not from a third party.
const WEB_PORTS = [
  { id: 'superflight', title: 'Superflight', appid: 732430, year: 2017, kind: 'Arcade', port: 'Unity WebGL', web: 'play/g/superflight/', coi: false, about: 'Wingsuit flying through procedural canyons: one life, one score, and a lot of near misses. A web build of the game.' },
  { id: 'baldi-birthday', title: "Baldi's Basics: Birthday Bash", appid: 1717520, cover: 'covers/baldi-birthday.jpg', hero: 'covers/baldi-birthday-hero.jpg', year: 2018, kind: 'Horror', port: 'Unity WebGL', web: 'play/g/baldi-birthday/', coi: false, about: 'The birthday-party edition of Baldi’s Basics, in a fan-made web port of the game.' },
  { id: 'papersplease', title: 'Papers, Please', appid: 239030, year: 2013, kind: 'Puzzle', port: 'HTML5 port', web: 'play/g/papersplease/', coi: false, about: 'Inspect passports at the Grestin border. The rules keep changing, and the queue never ends.' },
  { id: 'toasterball', title: 'Toasterball', appid: 1142810, year: 2021, kind: 'Sports', port: 'Unity WebGL', web: 'play/g/toasterball/play.html', coi: true, about: 'Toasters playing football: bounce, bump and score. A web port of the game.' },
  { id: 'mindustry', title: 'Mindustry', appid: 1127400, year: 2019, kind: 'Strategy', port: 'TeaVM port', web: 'play/g/mindustry/', coi: false, about: 'Mine, conveyor and turret your way across Serpulo in the factory-building tower defense. The game’s open-source code, built for the web.' },
  { id: 'gstrike', title: 'CS 1.6: Global Strike', appid: 10, year: 2003, kind: 'Shooter', port: 'WebXash', web: 'play/g/gstrike/', coi: true, about: 'Counter-Strike 1.6 through the WebXash client. Add a WebXash server address to play; the client loads the game files from it.' },
  { id: 'rocketleague', title: 'Rocket League', appid: 252950, year: 2015, kind: 'Sports', port: 'Unofficial web port', web: 'play/g/rocketleague/', coi: true, about: 'Cars playing soccer with rocket boost. An unofficial web port of the game itself, with online matchmaking through the port’s own servers.' },
  { id: 'roblox', title: 'Veilblox', year: 2006, kind: 'Roblox', port: 'Roblox’s own engine', cover: 'covers/roblox.jpg', hero: 'covers/roblox-hero.jpg', veilblox: true, about: 'Roblox, in Veil: search and charts, your friends and where they’re playing, your account and avatar, and servers. Games run on Roblox’s own engine, right here.' },
];
GAMES.push(...WEB_PORTS);

// Garry's Mod Extended: the same game with the other Source content mounted (HL2, HL2: Deathmatch,
// CS:S, DoD:S). The v59 CDN build publishes game-ext-index.json and the game/ext tree through its service
// worker (a direct HTTP request 404s; the SW answers from the manifest chunks). Set VITE_GARRYS_WEB_EXT to
// another root to test a newer build.
const EXTENDED_ROOT = import.meta.env.VITE_GARRYS_WEB_EXT || GARRYS_WEB_ROOT;
GAMES.push({
  id: 'gmod-ext',
  title: "Garry's Mod: Extended",
  appid: 4000,
  year: 2006,
  kind: 'Sandbox',
  port: "Garry's Web Extended",
  gweb: true,
  edition: 'extended',
  gwebRoot: EXTENDED_ROOT,
  about: 'Garry’s Mod with Half-Life 2, HL2: Deathmatch, Counter-Strike: Source and Day of Defeat: Source content mounted. The host’s tab is the server; peers join over WebRTC.',
});

// Steam art, fetched and kept by the Pi.
export function artBase(appid) {
  const u = new URL(wispUrl(''));
  u.protocol = u.protocol === 'ws:' ? 'http:' : 'https:';
  return new URL(`art/${appid}`, u).href;
}
export const art = (appid, file) => `${artBase(appid)}/${file}`;

// A game's card image, hero banner and (optional) wordmark. Steam games use the Pi's art; ports use the
// files in public/covers/, so every card has something even when Steam has no entry for the game.
export function coverOf(g) {
  return g.cover ? asset(g.cover) : art(g.appid, 'library_600x900_2x.jpg');
}
export function heroOf(g) {
  return g.hero ? asset(g.hero) : art(g.appid, 'library_hero.jpg');
}
export function logoOf(g) {
  if (g.logo) return asset(g.logo);
  return g.appid ? art(g.appid, 'logo.png') : null;
}

export function playUrl(g) {
  const u = new URL('play/', BASE);
  const p = { game: g.id, name: g.title };
  // Veilblox (Roblox) opens inside the Games Shard; on its own, a Roblox game uses this player too (play/?roblox=).
  if (g.veilblox) return new URL('games/roblox/', BASE).href;
  if (g.web) {
    // A self-hosted web port: public/play/ frames it same-origin. No proxy, so its own WebSockets,
    // WebAssembly and workers behave exactly as they do when the game is opened directly.
    p.frame = new URL(g.web, BASE).href;
    // Its own banner and wordmark in public/covers/ come first; a port of a Steam game fills in what it lacks
    // from the Pi's art for that appid (play/index.html reads art/library_hero.jpg and art/logo.png).
    const banner = g.hero || g.cover;
    if (banner) p.banner = new URL(banner, BASE).href;
    if (g.logo) p.logo = new URL(g.logo, BASE).href;
    if (g.appid) p.art = artBase(g.appid);
    if (g.coi) p.coi = '1';
    u.search = new URLSearchParams(p).toString();
    return u.href;
  }
  if (g.gweb) {
    // Garry's Web plays under the player's Veil name, and as their Steam account when one is linked and verified.
    const me = account.user;
    Object.assign(p, { gweb: g.gwebRoot || GARRYS_WEB_ROOT, edition: g.edition || 'base', player: me?.display || me?.username || '' });
    // Its hub's WebSocket goes over the relay's HTTPS when the network stalls WebSockets (play/index.html).
    Object.assign(p, { relay: wispUrl(''), wst: asset(ASSETS.httpTransport) });
    const steam = me?.links?.find((l) => l.kind === 'steam' && l.verified);
    if (steam && /^\d{17}$/.test(steam.id)) p.steam = String(BigInt(steam.id) - 76561197960265728n);
  } else {
    p.art = artBase(g.appid);
    Object.assign(p, { repo: GAMEBOX.repo, ref: GAMEBOX.ref });
  }
  u.search = new URLSearchParams(p).toString();
  return u.href;
}

// Download sizes, from GameBox's pack list.
let sizes = null;
export async function packSizes() {
  sizes ??= fetch(`https://cdn.staticdelivr.com/gh/${GAMEBOX.repo}/${GAMEBOX.ref}/packs/index.json`)
    .then((r) => r.json())
    .then((idx) => Object.fromEntries(Object.entries(idx).map(([k, v]) => [k, v.bytes])))
    .catch(() => ({}));
  return sizes;
}
export const formatBytes = (n) => (n > 1e9 ? `${(n / 1e9).toFixed(1)} GB` : `${Math.round(n / 1e6)} MB`);
