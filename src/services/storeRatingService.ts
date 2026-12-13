import { Capacitor, registerPlugin } from '@capacitor/core';

export const PLAY_STORE_PACKAGE_ID = 'com.futbol321.challenge';
export const PUBLIC_WEB_APP_URL = 'https://bugra4kagan.github.io/3-2-1-Futbol/';
export const SUPPORT_CONTACT_EMAIL = '321futboloyunu@gmail.com';

interface StoreReviewBridge {
  requestReview(options?: {
    storeUrl?: string;
    packageId?: string;
    appStoreId?: string;
  }): Promise<{
    ok: boolean;
    method?: string;
    code?: string;
    message?: string;
  }>;
}

const NativeStoreReview = registerPlugin<StoreReviewBridge>('StoreReview');

export type AppPlatform = 'android' | 'ios' | 'web';

export interface StoreRatingConfig {
  platform?: AppPlatform;
  playStoreLive?: boolean;
  appStoreLive?: boolean;
  iosAppStoreId?: string;
}

export interface StorePublicationStatus {
  platform: AppPlatform;
  isLive: boolean;
  storeName: 'Google Play' | 'App Store' | 'Web';
  storeUrl: string | null;
  reviewUrl: string | null;
}

export interface RateAppResult {
  ok: boolean;
  status: 'opened_native_review' | 'opened_store_page' | 'not_yet_published' | 'fallback_support';
  storeName: string;
  message: string;
  url?: string;
}

function readEnvFlag(key: string): string {
  try {
    const metaEnv = (import.meta as unknown as { env?: Record<string, string | undefined> })?.env;
    if (metaEnv && typeof metaEnv[key] === 'string') {
      return metaEnv[key]!.trim();
    }
  } catch {
    // ignore
  }
  if (typeof process !== 'undefined' && process.env && typeof process.env[key] === 'string') {
    return process.env[key]!.trim();
  }
  return '';
}

export function detectAppPlatform(explicitPlatform?: AppPlatform): AppPlatform {
  if (explicitPlatform) return explicitPlatform;
  try {
    const p = Capacitor.getPlatform();
    if (p === 'android' || p === 'ios') return p;
  } catch {
    // ignore
  }
  return 'web';
}

export function normalizeIosAppStoreId(raw?: string): string {
  const cleaned = String(raw ?? '').trim().replace(/^id/i, '');
  return /^\d{6,15}$/.test(cleaned) ? cleaned : '';
}

export function getStorePublicationStatus(config: StoreRatingConfig = {}): StorePublicationStatus {
  const platform = detectAppPlatform(config.platform);
  const playStoreLive =
    typeof config.playStoreLive === 'boolean'
      ? config.playStoreLive
      : readEnvFlag('VITE_PLAY_STORE_LIVE') === 'true';
  const iosAppStoreId = normalizeIosAppStoreId(
    config.iosAppStoreId ?? readEnvFlag('VITE_IOS_APP_STORE_ID')
  );
  const appStoreLive =
    (typeof config.appStoreLive === 'boolean'
      ? config.appStoreLive
      : readEnvFlag('VITE_APP_STORE_LIVE') === 'true') && iosAppStoreId.length > 0;

  if (platform === 'android') {
    const storeUrl = playStoreLive
      ? `https://play.google.com/store/apps/details?id=${PLAY_STORE_PACKAGE_ID}`
      : null;
    return {
      platform,
      isLive: playStoreLive,
      storeName: 'Google Play',
      storeUrl,
      reviewUrl: storeUrl,
    };
  }

  if (platform === 'ios') {
    const storeUrl = appStoreLive ? `https://apps.apple.com/app/id${iosAppStoreId}` : null;
    const reviewUrl = appStoreLive
      ? `https://apps.apple.com/app/id${iosAppStoreId}?action=write-review`
      : null;
    return {
      platform,
      isLive: appStoreLive,
      storeName: 'App Store',
      storeUrl,
      reviewUrl,
    };
  }

  // Web: expose whichever store is officially published, or null while in closed testing
  if (playStoreLive) {
    const url = `https://play.google.com/store/apps/details?id=${PLAY_STORE_PACKAGE_ID}`;
    return {
      platform,
      isLive: true,
      storeName: 'Google Play',
      storeUrl: url,
      reviewUrl: url,
    };
  }
  if (appStoreLive) {
    const url = `https://apps.apple.com/app/id${iosAppStoreId}`;
    return {
      platform,
      isLive: true,
      storeName: 'App Store',
      storeUrl: url,
      reviewUrl: `${url}?action=write-review`,
    };
  }

  return {
    platform,
    isLive: false,
    storeName: 'Web',
    storeUrl: null,
    reviewUrl: null,
  };
}

/**
 * Kullanıcı Ayarlar ekranından isteğe bağlı olarak "Oyunu Değerlendir" butonuna bastığında çalışır.
 * - Zorunlu değerlendirme veya ödül vaadi YOKTUR.
 * - Uygulama ilgili mağazada henüz yayında değilse bozuk bağlantı açmaz; açıklayıcı bilgi döner.
 */
export async function requestAppStoreRating(
  config: StoreRatingConfig = {},
  bridgeOverride?: StoreReviewBridge
): Promise<RateAppResult> {
  const pub = getStorePublicationStatus(config);

  if (!pub.isLive || !pub.reviewUrl) {
    if (pub.platform === 'android') {
      return {
        ok: true,
        status: 'not_yet_published',
        storeName: 'Google Play',
        message: `3-2-1 Futbol şu an Google Play kapalı test aşamasında. Genel yayına çıktığında buradan doğrudan puanlayabilir, şimdilik görüşlerini ${SUPPORT_CONTACT_EMAIL} adresine iletebilirsin.`,
      };
    }
    if (pub.platform === 'ios') {
      return {
        ok: true,
        status: 'not_yet_published',
        storeName: 'App Store',
        message: `3-2-1 Futbol yakında App Store'da yayında olacak! Genel yayın açıldığında doğrudan App Store üzerinden değerlendirebilir, görüşlerini ${SUPPORT_CONTACT_EMAIL} adresine paylaşabilirsin.`,
      };
    }
    return {
      ok: true,
      status: 'not_yet_published',
      storeName: 'Web',
      message: `Mobil mağaza değerlendirmeleri genel yayın açıldığında aktif olacaktır. Geri bildirimlerin için ${SUPPORT_CONTACT_EMAIL} adresinden bize ulaşabilirsin.`,
    };
  }

  const bridge = bridgeOverride ?? NativeStoreReview;
  if (pub.platform === 'android' || pub.platform === 'ios') {
    try {
      const res = await bridge.requestReview({
        storeUrl: pub.reviewUrl,
        packageId: PLAY_STORE_PACKAGE_ID,
        appStoreId: normalizeIosAppStoreId(
          config.iosAppStoreId ?? readEnvFlag('VITE_IOS_APP_STORE_ID')
        ),
      });
      if (res?.ok) {
        return {
          ok: true,
          status:
            res.method === 'storekit_in_app_review'
              ? 'opened_native_review'
              : 'opened_store_page',
          storeName: pub.storeName,
          message:
            pub.platform === 'ios'
              ? 'App Store değerlendirme ekranı açıldı. Desteğin için teşekkürler!'
              : 'Google Play değerlendirme sayfası açıldı. Desteğin için teşekkürler!',
          url: pub.reviewUrl,
        };
      }
    } catch {
      // Safe fallback to opening verified store URL in browser below
    }
  }

  if (typeof window !== 'undefined' && typeof window.open === 'function') {
    try {
      window.open(pub.reviewUrl, '_blank', 'noopener,noreferrer');
      return {
        ok: true,
        status: 'opened_store_page',
        storeName: pub.storeName,
        message: `${pub.storeName} değerlendirme sayfası açıldı. Desteğin için teşekkürler!`,
        url: pub.reviewUrl,
      };
    } catch {
      // fall through
    }
  }

  return {
    ok: true,
    status: 'fallback_support',
    storeName: pub.storeName,
    message: `Değerlendirme sayfası açılamadı. Geri bildirimini ${SUPPORT_CONTACT_EMAIL} adresine iletebilirsin.`,
    url: pub.reviewUrl,
  };
}
