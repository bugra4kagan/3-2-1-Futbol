import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  exchangeAppleCredentialWithFirebase,
  isNativeIosAppleAuthPlatform,
  signInWithNativeApple,
} from './nativeAppleAuthService';
import {
  isNativeIosGoogleAuthPlatform,
  signInWithNativeIosGoogle,
} from './nativeGoogleAuthService';

test('signInWithNativeApple invokes AppleAuth bridge and handles cancel cleanly', async () => {
  const okRes = await signInWithNativeApple({
    isNativeIos: () => true,
    getBridge: () => ({
      signIn: async () => ({
        ok: true,
        idToken: 'apple-id-token-123',
        rawNonce: 'raw-nonce-abc',
        email: 'player@privaterelay.appleid.com',
        displayName: 'Kaptan',
      }),
    }),
  });
  assert.equal(okRes.idToken, 'apple-id-token-123');
  assert.equal(okRes.rawNonce, 'raw-nonce-abc');
  assert.equal(okRes.email, 'player@privaterelay.appleid.com');

  await assert.rejects(
    () =>
      signInWithNativeApple({
        isNativeIos: () => true,
        getBridge: () => ({
          signIn: async () => ({ ok: false, code: 'USER_CANCELED' }),
        }),
      }),
    /apple-auth-canceled/
  );

  assert.equal(isNativeIosAppleAuthPlatform({ isNativeIos: () => false }), false);
  await assert.rejects(
    () => signInWithNativeApple({ isNativeIos: () => false }),
    /native-apple-auth-ios-only/
  );
});

test('exchangeAppleCredentialWithFirebase links guest and recovers credential-already-in-use', async () => {
  const existingUser = { uid: 'apple-uid-1', isAnonymous: false };
  const guestUser = { uid: 'anon-1', isAnonymous: true };
  let signedInCalled = false;

  const user = await exchangeAppleCredentialWithFirebase('tok', 'nonce', {
    getCurrentUser: () => guestUser,
    buildAppleCredential: (idToken, rawNonce) => ({ idToken, rawNonce }),
    linkWithCredential: async () => {
      const err = new Error('already in use') as Error & { code: string };
      err.code = 'auth/credential-already-in-use';
      throw err;
    },
    signInWithCredential: async () => {
      signedInCalled = true;
      return { user: existingUser };
    },
  });
  assert.equal(signedInCalled, true);
  assert.equal(user.uid, 'apple-uid-1');
});

test('signInWithNativeIosGoogle handles configured token and unconfigured iOS client cleanly', async () => {
  assert.equal(isNativeIosGoogleAuthPlatform({ isNativeIos: () => true }), true);

  const okRes = await signInWithNativeIosGoogle(
    {
      isNativeIos: () => true,
      getBridge: () => ({
        signIn: async () => ({ ok: true, idToken: 'google-ios-id-token' }),
      }),
    },
    '12345.apps.googleusercontent.com'
  );
  assert.equal(okRes.idToken, 'google-ios-id-token');

  await assert.rejects(
    () =>
      signInWithNativeIosGoogle({
        isNativeIos: () => true,
        getBridge: () => ({
          signIn: async () => ({ ok: false, code: 'IOS_GOOGLE_CLIENT_NOT_CONFIGURED' }),
        }),
      }),
    /ios-google-client-not-configured/
  );
});

test('iOS project excludes AdMob/tracking, includes PrivacyInfo.xcprivacy, opaque icon, and matches v1.2.0 (build 1)', () => {
  const root = process.cwd();
  const capConfig = fs.readFileSync(path.resolve(root, 'capacitor.config.ts'), 'utf8');
  assert.match(capConfig, /includePlugins:\s*\[\s*'@capacitor\/app'\s*\]/);
  assert.doesNotMatch(capConfig, /appIdIos/);

  const spm = fs.readFileSync(path.resolve(root, 'ios/App/CapApp-SPM/Package.swift'), 'utf8');
  assert.doesNotMatch(spm, /admob|GoogleMobileAds/i);
  assert.match(spm, /CapacitorApp/);

  const infoPlist = fs.readFileSync(path.resolve(root, 'ios/App/App/Info.plist'), 'utf8');
  assert.match(infoPlist, /<key>ITSAppUsesNonExemptEncryption<\/key>\s*<false\/>/);
  assert.match(infoPlist, /<key>UIRequiresFullScreen<\/key>\s*<true\/>/);
  assert.match(infoPlist, /<string>UIInterfaceOrientationPortrait<\/string>/);
  assert.doesNotMatch(infoPlist, /UIInterfaceOrientationLandscape/);
  assert.doesNotMatch(infoPlist, /GADApplicationIdentifier|NSUserTrackingUsageDescription|SKAdNetworkItems/);

  const privacyManifest = fs.readFileSync(
    path.resolve(root, 'ios/App/App/PrivacyInfo.xcprivacy'),
    'utf8'
  );
  assert.match(privacyManifest, /<key>NSPrivacyTracking<\/key>\s*<false\/>/);
  assert.match(privacyManifest, /NSPrivacyAccessedAPICategoryUserDefaults/);
  assert.match(privacyManifest, /CA92\.1/);

  const entitlements = fs.readFileSync(
    path.resolve(root, 'ios/App/App/App.entitlements'),
    'utf8'
  );
  assert.match(entitlements, /com\.apple\.developer\.applesignin/);
  assert.match(entitlements, /com\.apple\.developer\.devicecheck\.appattest-environment/);

  const pbxproj = fs.readFileSync(
    path.resolve(root, 'ios/App/App.xcodeproj/project.pbxproj'),
    'utf8'
  );
  assert.match(pbxproj, /PRODUCT_BUNDLE_IDENTIFIER = com\.futbol321\.challenge;/);
  assert.match(pbxproj, /MARKETING_VERSION = 1\.2\.0;/);
  assert.match(pbxproj, /CURRENT_PROJECT_VERSION = 1;/);
  assert.match(pbxproj, /PrivacyInfo\.xcprivacy/);
  assert.match(pbxproj, /AppleAuthPlugin\.swift/);
  assert.match(pbxproj, /GoogleAuthPlugin\.swift/);
  assert.match(pbxproj, /AppCheckPlugin\.swift/);

  const iconPath = path.resolve(
    root,
    'ios/App/App/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png'
  );
  assert.ok(fs.existsSync(iconPath) && fs.statSync(iconPath).size > 5000);
});
