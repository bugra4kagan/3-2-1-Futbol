import { registerPlugin } from '@capacitor/core';

type Token = { token: string; expireTimeMillis: number };
interface AppCheckBridge {
  getFirebaseAppCheckToken(options: {
    projectId: string;
    iosAppId?: string;
    forceRefresh: boolean;
  }): Promise<Partial<Token> & { ok: boolean }>;
}

const native = registerPlugin<AppCheckBridge>('AppCheck');

export async function getIosAppCheckToken(
  projectId: string,
  iosAppId?: string,
  bridge = native
): Promise<Token> {
  const { ok, token, expireTimeMillis } = await bridge.getFirebaseAppCheckToken({
    projectId, iosAppId, forceRefresh: false,
  });
  if (!ok || !token || !expireTimeMillis || !Number.isFinite(expireTimeMillis) ||
      expireTimeMillis <= Date.now()) {
    throw new Error('iOS Firebase App Check token unavailable');
  }
  return { token, expireTimeMillis };
}
