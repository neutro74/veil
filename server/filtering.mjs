// Relay-side filtering: block ad/tracker domains and, optionally, malware/adult domains via
// Cloudflare Families before the Wisp relay connects. The list parsing and DNS policy are
// adapted from Interstellar's src/filtering/* (AGPL-3.0-or-later,
// https://github.com/UseInterstellar/Interstellar), adjusted for wisp-js 0.5.x.
import dns from 'node:dns/promises';
import net from 'node:net';

export const ADGUARD_DNS_FILTER_URL = 'https://adguardteam.github.io/AdGuardSDNSFilter/Filters/filter.txt';
export const FAMILIES_DOH_URL = 'https://family.cloudflare-dns.com/dns-query';

export class LookupError extends Error {
  constructor(message, code, source = null) {
    super(message);
    this.name = 'LookupError';
    this.code = code;
    this.source = source;
  }
}

const PRIVATE_RANGES = new net.BlockList();
for (const [address, prefix] of [
  ['0.0.0.0', 8], ['10.0.0.0', 8], ['100.64.0.0', 10], ['127.0.0.0', 8],
  ['169.254.0.0', 16], ['172.16.0.0', 12], ['192.0.0.0', 24], ['192.168.0.0', 16],
  ['198.18.0.0', 15], ['224.0.0.0', 4], ['240.0.0.0', 4],
]) PRIVATE_RANGES.addSubnet(address, prefix, 'ipv4');
for (const [address, prefix] of [
  ['::', 128], ['::1', 128], ['fc00::', 7], ['fe80::', 10], ['ff00::', 8],
]) PRIVATE_RANGES.addSubnet(address, prefix, 'ipv6');

export function isPublicAddress(address) {
  const family = net.isIP(address);
  if (family === 0) return false;
  if (family === 6 && address.toLowerCase().startsWith('::ffff:')) {
    const mapped = address.slice(7);
    return net.isIPv4(mapped) && isPublicAddress(mapped);
  }
  return !PRIVATE_RANGES.check(address, family === 4 ? 'ipv4' : 'ipv6');
}

const HOSTNAME = /^(?=.{1,253}$)([a-z0-9-]{1,63}\.)+[a-z0-9-]{2,63}$/;

export function normalizeHostname(raw) {
  const host = String(raw).trim().toLowerCase().replace(/\.$/, '');
  if (!HOSTNAME.test(host)) throw new LookupError(`refusing non-hostname ${JSON.stringify(raw)}`, 'INVALID_HOST');
  return host;
}

export async function systemLookup(host) {
  const records = await dns.lookup(host, { all: true, verbatim: true });
  return records.map((record) => record.address);
}

/* ---------- AdGuard DNS filter ---------- */

const TRACKER_SECTION = /tracking|privacy|tracker/i;
const SOURCE_HEADER = /^!\s*Source name:\s*(.*)$/i;
const DOMAIN_RULE = /^(@@)?\|\|([a-z0-9-]+(?:\.[a-z0-9-]+)+)\^?(?:\$([a-z0-9_,~=-]+))?$/i;
const MIN_USABLE_RULES = 1000;

export function parseAdguardList(text) {
  const ads = new Set();
  const trackers = new Set();
  const allows = new Set();
  const badfilter = new Set();
  const skipped = {};
  let inTrackerSection = false;
  const skip = (reason) => { skipped[reason] = (skipped[reason] ?? 0) + 1; };

  for (const raw of String(text).split('\n')) {
    const line = raw.trim();
    if (!line || line.startsWith('[')) continue;
    if (line[0] === '!' || line[0] === '#') {
      const source = SOURCE_HEADER.exec(line);
      if (source) inTrackerSection = TRACKER_SECTION.test(source[1]);
      continue;
    }
    const match = DOMAIN_RULE.exec(line);
    if (!match) { skip('unsupported syntax'); continue; }
    const [, exception, name, modifierText] = match;
    const domain = name.toLowerCase();
    const modifiers = modifierText ? modifierText.split(',') : [];
    if (exception) {
      if (modifiers.length) skip('exception with modifiers');
      else allows.add(domain);
      continue;
    }
    if (modifiers.includes('badfilter')) { badfilter.add(domain); continue; }
    const unsupported = modifiers.find((m) => m !== 'important');
    if (unsupported) { skip(`modifier $${unsupported}`); continue; }
    (inTrackerSection ? trackers : ads).add(domain);
  }
  for (const domain of badfilter) { ads.delete(domain); trackers.delete(domain); }
  return { ads, trackers, allows, skipped };
}

function domainChain(host) {
  const labels = host.split('.');
  const chain = [];
  for (let i = 0; i < labels.length - 1; i++) chain.push(labels.slice(i).join('.'));
  return chain;
}

export class AdguardFilter {
  constructor({ url = ADGUARD_DNS_FILTER_URL, categories, refreshMs = 12 * 60 * 60 * 1000, log = console.log, warn = console.warn } = {}) {
    this.url = url;
    this.categories = categories;
    this.refreshMs = refreshMs;
    this.log = log;
    this.warn = warn;
    this.rules = null;
    this.pending = null;
    this.retryTimer = null;
  }

  start() {
    const timer = setInterval(() => this.refresh(), this.refreshMs);
    timer.unref?.();
    return this.refresh();
  }

  refresh() {
    if (!this.pending) this.pending = this.load().finally(() => { this.pending = null; });
    return this.pending;
  }

  async load() {
    try {
      const response = await fetch(this.url, { signal: AbortSignal.timeout(60000) });
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const parsed = parseAdguardList(await response.text());
      const usable = parsed.ads.size + parsed.trackers.size;
      if (usable < MIN_USABLE_RULES) throw new Error(`only ${usable} usable domain rules`);
      this.rules = parsed;
      this.log(`filter: AdGuard list loaded (${parsed.ads.size} ads, ${parsed.trackers.size} trackers, ${parsed.allows.size} allow rules)`);
    } catch (error) {
      this.warn(`filter: AdGuard list failed (${error.message})${this.rules ? ', keeping the previous list' : ''}`);
      if (!this.rules && !this.retryTimer) {
        this.retryTimer = setTimeout(() => { this.retryTimer = null; this.refresh(); }, 60000);
        this.retryTimer.unref?.();
      }
    }
  }

  check(host) {
    if (!this.rules) return { unavailable: true };
    const chain = domainChain(host);
    if (chain.some((domain) => this.rules.allows.has(domain))) return { blocked: false };
    for (const domain of chain) {
      if (this.categories.ads && this.rules.ads.has(domain)) return { blocked: true, category: 'ads' };
      if (this.categories.trackers && this.rules.trackers.has(domain)) return { blocked: true, category: 'trackers' };
    }
    return { blocked: false };
  }
}

/* ---------- Cloudflare Families ---------- */

const TYPE_A = 1, TYPE_AAAA = 28, RCODE_NOERROR = 0, RCODE_NXDOMAIN = 3;
const EDE_POLICY = /^EDE\((15|16|17|18)\)/;

async function queryType(host, type, timeoutMs) {
  const response = await fetch(`${FAMILIES_DOH_URL}?name=${encodeURIComponent(host)}&type=${type}`, {
    headers: { accept: 'application/dns-json' },
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (!response.ok) throw new LookupError(`Families DoH answered HTTP ${response.status}`, 'UPSTREAM');
  const body = await response.json();
  if (body.Status !== RCODE_NOERROR && body.Status !== RCODE_NXDOMAIN) throw new LookupError(`Families DoH returned status ${body.Status}`, 'UPSTREAM');
  const answers = (body.Answer ?? []).filter((a) => a.type === type);
  const filtered = (body.Comment ?? []).some((c) => EDE_POLICY.test(String(c)));
  return { filtered, nxdomain: body.Status === RCODE_NXDOMAIN, addresses: answers.map((a) => a.data) };
}

export async function resolveFamilies(host, timeoutMs = 3000) {
  const [ipv4, ipv6] = await Promise.all([queryType(host, TYPE_A, timeoutMs), queryType(host, TYPE_AAAA, timeoutMs)]);
  if (ipv4.filtered || ipv6.filtered) return { blocked: true, addresses: [] };
  return { blocked: false, nxdomain: ipv4.nxdomain && ipv6.nxdomain, addresses: [...ipv4.addresses, ...ipv6.addresses] };
}

/* ---------- policy ---------- */

const inAllowlist = (host, allow) => allow.some((domain) => host === domain || host.endsWith(`.${domain}`));

export function createHostnamePolicy({ adguard = null, families = false, failClosed = false, lookup = systemLookup, allow = [] } = {}) {
  return async function checkHostname(rawHost) {
    const host = normalizeHostname(rawHost);
    // Game/CDN domains are exempt: filtering a game's own telemetry should never break the game.
    const exempt = inAllowlist(host, allow);

    if (!exempt && adguard) {
      const verdict = adguard.check(host);
      if (verdict.unavailable) {
        if (failClosed) throw new LookupError(`AdGuard list not loaded, refusing ${host}`, 'FILTER_UNAVAILABLE');
      } else if (verdict.blocked) {
        throw new LookupError(`${host} is blocked by the AdGuard ${verdict.category} filter`, 'BLOCKED', verdict.category);
      }
    }

    let addresses;
    if (!exempt && families) {
      const answer = await resolveFamilies(host);
      if (answer.blocked) throw new LookupError(`${host} is blocked by Cloudflare Families`, 'BLOCKED', 'families');
      if (answer.nxdomain) throw new LookupError(`${host} does not exist`, 'NXDOMAIN');
      addresses = answer.addresses;
    } else {
      try { addresses = await lookup(host); }
      catch (error) { throw new LookupError(`lookup failed for ${host}: ${error.code ?? error.message}`, 'LOOKUP_FAILED'); }
    }

    if (!addresses.length) throw new LookupError(`${host} has no address records`, 'NOT_FOUND');
    if (addresses.some((address) => !isPublicAddress(address))) throw new LookupError(`${host} resolves to a non-public address`, 'PRIVATE_ADDRESS');
    return addresses.find((address) => net.isIPv4(address)) ?? addresses[0];
  };
}

const envOn = (name, fallback) => {
  const value = process.env[name];
  if (value === undefined || value === '') return fallback;
  return !/^(0|false|no|off)$/i.test(value);
};

// Installs the policy on the relay. Returns { active } immediately; the blocklist loads in the background.
export function setupFiltering({ wisp, log = console.log, warn = console.warn } = {}) {
  const enabled = envOn('FILTER', false);
  if (!enabled) return { active: false, policy: null };

  const families = envOn('FILTER_FAMILIES', true);
  const categories = { ads: envOn('FILTER_ADS', true), trackers: envOn('FILTER_TRACKERS', true) };
  const failClosed = envOn('FILTER_FAIL_CLOSED', false);
  const allow = String(process.env.FILTER_ALLOW || 'roblox.com,rbxcdn.com')
    .split(',').map((s) => s.trim().toLowerCase()).filter(Boolean);
  if (!families && !categories.ads && !categories.trackers) return { active: false, policy: null };

  wisp.options.allow_direct_ip = false;
  const adguard = categories.ads || categories.trackers
    ? new AdguardFilter({ url: process.env.FILTER_LIST || ADGUARD_DNS_FILTER_URL, categories, log, warn })
    : null;
  if (adguard) adguard.start().catch(() => {});

  const policy = createHostnamePolicy({ adguard, families, failClosed, allow });
  wisp.options.dns_method = policy;
  log(`filter: on (Families ${families ? 'on' : 'off'}, ads ${categories.ads ? 'on' : 'off'}, trackers ${categories.trackers ? 'on' : 'off'}; allow ${allow.join(',') || 'none'})`);
  return { active: true, adguard, families, policy };
}
