import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  PLAY_STORE_PACKAGE_ID,
  PUBLIC_WEB_APP_URL,
  getStorePublicationStatus,
  normalizeIosAppStoreId,
  requestAppStoreRating,
} from './storeRatingService';
import {
  resolvePlatformShareUrl,
  sanitizeShareText,
  shareMatchImageCard,
  shareMatchText,
} from './nativeShareService';

const root = process.cwd();

test('storeRatingService safely prevents broken links when app is unpublished', async () => {
  let nativeCalled = false;
  const mockBridge = {
    async requestReview() {
      nativeCalled = true;
      return { ok: true, method: 'storekit_in_app_review' };
    },
  };

  const androidUnpub = await requestAppStoreRating(
    { platform: 'android', playStoreLive: false },
    mockBridge
  );
  assert.equal(androidUnpub.ok, true);
  assert.equal(androidUnpub.status, 'not_yet_published');
  assert.equal(androidUnpub.url, undefined);
  assert.equal(nativeCalled, false);

  const iosUnpub = await requestAppStoreRating(
    { platform: 'ios', appStoreLive: true, iosAppStoreId: '' },
    mockBridge
  );
  assert.equal(iosUnpub.ok, true);
  assert.equal(iosUnpub.status, 'not_yet_published');
  assert.equal(nativeCalled, false);

  assert.equal(normalizeIosAppStoreId('id6741234567'), '6741234567');
  assert.equal(normalizeIosAppStoreId('invalid-id'), '');
});

test('storeRatingService invokes Android Google Play and iOS App Store bridges when live', async () => {
  const calls: Array<Record<string, unknown>> = [];
  const mockBridge = {
    async requestReview(opts?: { storeUrl?: string; packageId?: string; appStoreId?: string }) {
      calls.push(opts || {});
      return {
        ok: true,
        method: opts?.appStoreId ? 'storekit_in_app_review' : 'google_play_app',
      };
    },
  };

  const androidLive = await requestAppStoreRating(
    { platform: 'android', playStoreLive: true },
    mockBridge
  );
  assert.equal(androidLive.status, 'opened_store_page');
  assert.equal(
    androidLive.url,
    `https://play.google.com/store/apps/details?id=${PLAY_STORE_PACKAGE_ID}`
  );
  assert.equal(calls[0]?.packageId, PLAY_STORE_PACKAGE_ID);

  const iosLive = await requestAppStoreRating(
    { platform: 'ios', appStoreLive: true, iosAppStoreId: '6749876543' },
    mockBridge
  );
  assert.equal(iosLive.status, 'opened_native_review');
  assert.equal(iosLive.url, 'https://apps.apple.com/app/id6749876543?action=write-review');
  assert.equal(calls[1]?.appStoreId, '6749876543');

  const pubStatus = getStorePublicationStatus({
    platform: 'ios',
    appStoreLive: true,
    iosAppStoreId: '6749876543',
  });
  assert.equal(pubStatus.isLive, true);
  assert.equal(pubStatus.storeName, 'App Store');
});

test('nativeShareService resolves platform links safely and strips PII from share payloads', async () => {
  assert.equal(
    resolvePlatformShareUrl({ platform: 'android', playStoreLive: false }),
    PUBLIC_WEB_APP_URL
  );
  assert.equal(
    resolvePlatformShareUrl({ platform: 'android', playStoreLive: true }),
    `https://play.google.com/store/apps/details?id=${PLAY_STORE_PACKAGE_ID}`
  );
  assert.equal(
    resolvePlatformShareUrl({ platform: 'ios', appStoreLive: false }),
    PUBLIC_WEB_APP_URL
  );
  assert.equal(
    resolvePlatformShareUrl({ platform: 'ios', appStoreLive: true, iosAppStoreId: '6749876543' }),
    'https://apps.apple.com/app/id6749876543'
  );

  const scrubbed = sanitizeShareText(
    'Skor 3-1! hesap: player@example.com uid:abc12345 ABCD-1234-EFGH'
  );
  assert.doesNotMatch(scrubbed, /player@example\.com/);
  assert.doesNotMatch(scrubbed, /ABCD-1234-EFGH/);
  assert.doesNotMatch(scrubbed, /uid:abc12345/);

  const receivedShares: Array<Record<string, unknown>> = [];
  const mockShareBridge = {
    async share(opts: Record<string, unknown>) {
      receivedShares.push(opts);
      return { ok: true };
    },
  };

  const textRes = await shareMatchText(
    {
      title: '3-2-1 Futbol',
      text: 'Maçı 3-0 kazandım! test@mail.com',
      url: 'https://localhost/',
      platform: 'ios',
      storeConfig: { appStoreLive: false },
    },
    mockShareBridge
  );
  assert.equal(textRes, 'shared');
  assert.equal(receivedShares[0]?.url, PUBLIC_WEB_APP_URL);
  assert.doesNotMatch(String(receivedShares[0]?.text || ''), /test@mail\.com/);
  assert.doesNotMatch(String(receivedShares[0]?.text || ''), /localhost/);

  const blob = new Blob([new Uint8Array([137, 80, 78, 71])], { type: 'image/png' });
  const imgRes = await shareMatchImageCard(
    {
      blob,
      fileName: '321-futbol-skor-karti.png',
      title: '3-2-1 Futbol Skor Kartı',
      text: '🏆 Kaptan10 maçı 3-1 kazandı!',
      platform: 'android',
      storeConfig: { playStoreLive: false },
    },
    mockShareBridge
  );
  assert.equal(imgRes, 'shared');
  assert.equal(receivedShares[1]?.fileName, '321-futbol-skor-karti.png');
  assert.ok(
    typeof receivedShares[1]?.imageBase64 === 'string' &&
      (receivedShares[1]?.imageBase64 as string).length > 0
  );
});

test('AuthModal, SettingsModal, OnboardingModal, BottomNavBar, and native plugins stay consistent across Android and iOS', () => {
  const authModal = fs.readFileSync(path.join(root, 'src/components/AuthModal.tsx'), 'utf8');
  assert.match(authModal, /const \[showPassword, setShowPassword\] = useState\(false\)/);
  assert.match(authModal, /type=\{showPassword \? 'text' : 'password'\}/);
  assert.match(authModal, /data-testid="auth-password-toggle"/);
  assert.match(authModal, /aria-pressed=\{showPassword\}/);
  assert.match(authModal, /role="dialog"/);

  const settingsModal = fs.readFileSync(path.join(root, 'src/components/SettingsModal.tsx'), 'utf8');
  assert.match(settingsModal, /data-testid="settings-rate-app-btn"/);
  assert.match(settingsModal, /Oyunu Değerlendir/);
  assert.match(settingsModal, /role="dialog"/);

  const onboardingModal = fs.readFileSync(path.join(root, 'src/components/OnboardingModal.tsx'), 'utf8');
  assert.match(onboardingModal, /ONBOARDING_STORAGE_KEY = 'hasSeenTutorial_v1'/);
  assert.match(onboardingModal, /role="dialog"/);
  assert.match(onboardingModal, /aria-current=\{step === idx \? 'step' : undefined\}/);

  const bottomNav = fs.readFileSync(path.join(root, 'src/components/BottomNavBar.tsx'), 'utf8');
  const ariaCurrentMatches = bottomNav.match(/aria-current=/g) || [];
  assert.equal(ariaCurrentMatches.length, 5, 'All 5 bottom navigation tabs must expose aria-current');

  const mainActivity = fs.readFileSync(
    path.join(root, 'android/app/src/main/java/com/futbol321/challenge/MainActivity.java'),
    'utf8'
  );
  assert.match(mainActivity, /registerPlugin\(StoreReviewPlugin\.class\)/);
  assert.match(mainActivity, /registerPlugin\(NativeSharePlugin\.class\)/);

  const mainVc = fs.readFileSync(path.join(root, 'ios/App/App/MainViewController.swift'), 'utf8');
  assert.match(mainVc, /registerPluginInstance\(StoreReviewPlugin\(\)\)/);
  assert.match(mainVc, /registerPluginInstance\(NativeSharePlugin\(\)\)/);

  const pbxproj = fs.readFileSync(
    path.join(root, 'ios/App/App.xcodeproj/project.pbxproj'),
    'utf8'
  );
  assert.match(pbxproj, /StoreReviewPlugin\.swift/);
  assert.match(pbxproj, /NativeSharePlugin\.swift/);

  // Android 1.2.0 / versionCode 10 and AD_ID removal remain consistent
  const buildGradle = fs.readFileSync(path.join(root, 'android/app/build.gradle'), 'utf8');
  assert.match(buildGradle, /versionCode 10/);
  assert.match(buildGradle, /versionName "1\.2\.0"/);
  const manifest = fs.readFileSync(
    path.join(root, 'android/app/src/main/AndroidManifest.xml'),
    'utf8'
  );
  assert.match(manifest, /com\.google\.android\.gms\.permission\.AD_ID" tools:node="remove"/);
});

test('ASO descriptions and real-game store screenshots exist and match verified source numbers', () => {
  const playAso = fs.readFileSync(path.join(root, 'store-assets/aso/google-play-tr.md'), 'utf8');
  const iosAso = fs.readFileSync(path.join(root, 'store-assets/aso/app-store-tr.md'), 'utf8');

  for (const doc of [playAso, iosAso]) {
    assert.match(doc, /24\.959/);
    assert.match(doc, /345/);
    assert.match(doc, /20 saniye/);
    assert.match(doc, /\+100 LP/);
    assert.match(doc, /-50 LP/);
    assert.match(doc, /OpenFootball/);
    assert.match(doc, /Wikidata/);
    assert.match(doc, /Wikipedia/);
    assert.match(doc, /bağımsız/i);
  }
  assert.doesNotMatch(iosAso, /Google Play|Android/i, 'App Store ASO copy must not reference Android/Google Play');

  const expectedScreens = [
    '01-ana-menu.png',
    '02-oyun-modlari.png',
    '03-canli-mac.png',
    '04-haftalik-lig.png',
    '05-arkadasla-oyna.png',
    '06-profil-ozellestirme.png',
  ];
  for (const name of expectedScreens) {
    const aStat = fs.statSync(path.join(root, 'store-assets/screenshots/android', name));
    const iStat = fs.statSync(path.join(root, 'store-assets/screenshots/ios', name));
    assert.ok(aStat.size > 50_000, `Android store visual ${name} should be a valid rendered PNG`);
    assert.ok(iStat.size > 50_000, `iOS store visual ${name} should be a valid rendered PNG`);
  }
});
