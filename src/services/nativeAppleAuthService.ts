import { Capacitor } from '@capacitor/core';

export interface NativeAppleAuthResult {
  ok: boolean;
  idToken?: string;
  rawNonce?: string;
  email?: string;
  displayName?: string;
  user?: string;
  code?: string;
  message?: string;
}

export interface NativeAppleAuthBridge {
  isAvailable?: () => Promise<{ available: boolean; provider?: string }>;
  signIn: () => Promise<NativeAppleAuthResult>;
}

export interface NativeAppleAuthEnv {
  isNativeIos?: () => boolean;
  getBridge?: () => NativeAppleAuthBridge | null;
}

function defaultIsNativeIos(): boolean {
  return Capacitor.isNativePlatform() && Capacitor.getPlatform() === 'ios';
}

function defaultGetAppleBridge(): NativeAppleAuthBridge | null {
  if (typeof window === 'undefined') return null;
  const win = window as unknown as {
    Capacitor?: {
      Plugins?: {
        AppleAuth?: NativeAppleAuthBridge;
      };
    };
  };
  return win.Capacitor?.Plugins?.AppleAuth ?? null;
}

export function isNativeIosAppleAuthPlatform(env?: NativeAppleAuthEnv): boolean {
  return env?.isNativeIos ? env.isNativeIos() : defaultIsNativeIos();
}

export async function signInWithNativeApple(
  env?: NativeAppleAuthEnv
): Promise<{ idToken: string; rawNonce: string; email?: string; displayName?: string; user?: string }> {
  if (!isNativeIosAppleAuthPlatform(env)) {
    throw new Error('native-apple-auth-ios-only');
  }

  const bridge = env?.getBridge ? env.getBridge() : defaultGetAppleBridge();
  if (!bridge || typeof bridge.signIn !== 'function') {
    throw new Error('native-apple-plugin-unavailable');
  }

  const res = await bridge.signIn();
  if (!res?.ok || !res.idToken) {
    const code = String(res?.code || '').trim();
    const msg = String(res?.message || '').trim();
    if (code === 'USER_CANCELED') {
      throw new Error('apple-auth-canceled');
    }
    throw new Error(msg || code || 'apple-auth-failed');
  }

  return {
    idToken: res.idToken.trim(),
    rawNonce: String(res.rawNonce || '').trim(),
    email: res.email,
    displayName: res.displayName,
    user: res.user,
  };
}

export interface FirebaseAppleCredentialExchangeDeps<TCred, TUser> {
  authStateReady?: () => Promise<void>;
  getCurrentUser: () => (TUser & { isAnonymous?: boolean }) | null;
  buildAppleCredential: (idToken: string, rawNonce: string) => TCred;
  linkWithCredential: (user: TUser, cred: TCred) => Promise<{ user: TUser }>;
  signInWithCredential: (cred: TCred) => Promise<{ user: TUser }>;
}

/**
 * Links an anonymous guest session with Apple ID credential or signs into an
 * existing Apple-linked Firebase Auth account cleanly on credential-already-in-use.
 */
export async function exchangeAppleCredentialWithFirebase<TCred, TUser>(
  idToken: string,
  rawNonce: string,
  deps: FirebaseAppleCredentialExchangeDeps<TCred, TUser>
): Promise<TUser> {
  if (typeof deps.authStateReady === 'function') {
    await deps.authStateReady();
  }
  const cred = deps.buildAppleCredential(idToken, rawNonce);
  const current = deps.getCurrentUser();
  if (current && current.isAnonymous) {
    try {
      const linked = await deps.linkWithCredential(current, cred);
      return linked.user;
    } catch (err) {
      const code =
        err && typeof err === 'object' && 'code' in err
          ? String((err as { code?: unknown }).code)
          : '';
      if (code.includes('credential-already-in-use') || code.includes('email-already-in-use')) {
        const signedIn = await deps.signInWithCredential(cred);
        return signedIn.user;
      }
      throw err;
    }
  }
  const signedIn = await deps.signInWithCredential(cred);
  return signedIn.user;
}
