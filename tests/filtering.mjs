// Checks the relay filter's parser and DNS policy without touching the network.
import { parseAdguardList, createHostnamePolicy, LookupError, setupFiltering, isPublicAddress } from '../server/filtering.mjs';

let pass = 0;
let fail = 0;
const ok = (name, cond, extra = '') => {
  if (cond) { pass++; console.log('ok  ', name); }
  else { fail++; console.log('FAIL', name, extra); }
};

const sample = `
! Source name: AdGuard DNS filter
||ads.example^
||tracker.example^$important
@@||good.example^
||removed.example^$badfilter
||weird.example^$third-party
! Source name: AdGuard Tracking Protection filter
||pixel.example^
`;
const parsed = parseAdguardList(sample);
ok('ads domain parsed', parsed.ads.has('ads.example'));
ok('important modifier accepted', parsed.ads.has('tracker.example'));
ok('exception parsed', parsed.allows.has('good.example'));
ok('badfilter removed', !parsed.ads.has('removed.example'));
ok('tracker section classified', parsed.trackers.has('pixel.example'));
ok('unsupported modifier skipped', parsed.skipped['modifier $third-party'] === 1, JSON.stringify(parsed.skipped));

const fake = { check: (host) => host.endsWith('ads.example') ? { blocked: true, category: 'ads' } : { blocked: false } };
const policy = createHostnamePolicy({ adguard: fake, lookup: async () => ['93.184.216.34'] });
try {
  await policy('x.ads.example');
  ok('blocked host rejected', false);
} catch (e) {
  ok('blocked host rejected', e instanceof LookupError && e.code === 'BLOCKED' && e.source === 'ads');
}
ok('allowed host resolves', (await policy('good.example')) === '93.184.216.34');

const privatePolicy = createHostnamePolicy({ lookup: async () => ['127.0.0.1'] });
try {
  await privatePolicy('localhost.example');
  ok('private address rejected', false);
} catch (e) {
  ok('private address rejected', e.code === 'PRIVATE_ADDRESS');
}

ok('isPublicAddress', isPublicAddress('1.1.1.1') && !isPublicAddress('192.168.1.1') && !isPublicAddress('::1'));

const blocker = { check: () => ({ blocked: true, category: 'ads' }) };
const allowPolicy = createHostnamePolicy({ adguard: blocker, allow: ['roblox.com'], lookup: async () => ['1.2.3.4'] });
ok('allowlist exempts roblox', (await allowPolicy('ecsv2.roblox.com')) === '1.2.3.4');

const fakeWisp = { options: { allow_direct_ip: true } };
process.env.FILTER = '1';
process.env.FILTER_FAMILIES = '0';
process.env.FILTER_ADS = '1';
process.env.FILTER_TRACKERS = '0';
process.env.FILTER_LIST = 'data:text/plain,' + encodeURIComponent(Array.from({ length: 1200 }, (_, i) => `||ad${i}.example^`).join('\n'));
const state = setupFiltering({ wisp: fakeWisp, log: () => {}, warn: () => {} });
ok('filtering active', state.active === true);
ok('dns_method installed', typeof fakeWisp.options.dns_method === 'function');
ok('direct ip disabled', fakeWisp.options.allow_direct_ip === false);
await state.adguard.refresh();
ok('list loaded in background', state.adguard.rules && state.adguard.rules.ads.size === 1200, String(state.adguard.rules && state.adguard.rules.ads.size));

process.env.FILTER = '0';
ok('filtering off by default', setupFiltering({ wisp: { options: {} }, log: () => {} }).active === false);

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
