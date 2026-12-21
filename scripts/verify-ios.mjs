import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { scanReleaseDirectory } from './verify-release-bundle.mjs';

const root = path.resolve(process.argv[2] || 'build/ios-web');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
const files = fs.readdirSync(root, { recursive: true });
const { scannedCount, violations } = scanReleaseDirectory(root);
assert.deepEqual(violations, []);
assert.match(read('index.html'), /3-2-1 Futbol/);
for (const page of ['gizlilik', 'privacy', 'hesap-sil', 'kullanim-kosullari']) {
  assert.match(read(page + '.html'), /iOS 1\.2\.0 \(2\)/);
}
const forbidden = /demo_victory|autostart|VITE_ENABLE_(ADS|REAL_MONEY_IAP|ANALYTICS)|AdMob|GoogleMobileAds|ca-app-pub-|priceTry|pack_coin_|football[_-]?pass|vip pass|reklam izle|reklam oynat|reklam gizlilik|verify-google-play|PlayBilling|restore_purchases|googletagmanager\.com|google-analytics\.com|G-H0C2LRZL6Q/i;
for (const file of files) {
  assert.doesNotMatch(file, /server\.mjs$|\.map$|FootballPass|InterstitialAd|RewardedAd|EnergyEmptyModal|DailyQuestsModal/i);
  if (!/\.(?:js|html|json|mjs)$/i.test(file)) continue;
  // Firebase Core's static Trusted Types list allows this URL. It does not
  // import Analytics. Reject any other use, including an actual script tag.
  let content = read(file);
  if (/^assets\/vendor-firebase-.*\.js$/.test(file)) {
    content = content.replace(/(firebase-js-sdk-policy.{0,60})https:\/\/www\.googletagmanager\.com\/gtag\/js(?=.[,].https:\/\/apis\.google\.com\/js\/api\.js)/, '$1');
  }
  const hit = content.match(forbidden);
  if (hit) throw new Error(`${file}: ${hit[0]}`);
}
const assets = files.filter(f => f.endsWith('.js')).map(read).join('\n');
for (const text of ['profile-purchase-confirm-btn', 'Botların puanları', 'bundle_vip_adfree_frame', 'getFirebaseAppCheckToken', 'matchmaking', 'challenge', 'tournament', 'room']) {
  assert.ok(assets.includes(text), 'Missing expected functionality: ' + text);
}
if (path.basename(root) === 'public') {
  const nativeConfig = fs.readFileSync(path.join(root, '..', 'capacitor.config.json'), 'utf8');
  assert.doesNotMatch(nativeConfig, /admob|ca-app-pub|GoogleMobileAds/i);
  assert.equal(JSON.parse(nativeConfig).server?.url, undefined);
}
console.log('iOS package checks passed:', scannedCount, 'files in', root);
