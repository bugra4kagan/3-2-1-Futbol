import { registerPlugin } from '@capacitor/core';
import {
  AppPlatform,
  PUBLIC_WEB_APP_URL,
  StoreRatingConfig,
  detectAppPlatform,
  getStorePublicationStatus,
} from './storeRatingService';

interface NativeShareBridge {
  share(options: {
    title?: string;
    text?: string;
    url?: string;
    imageBase64?: string;
    fileName?: string;
    dialogTitle?: string;
  }): Promise<{
    ok: boolean;
    cancelled?: boolean;
    code?: string;
    message?: string;
  }>;
}

const NativeSharePlugin = registerPlugin<NativeShareBridge>('NativeShare');

const EMAIL_PATTERN = /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi;
const RECOVERY_CODE_PATTERN = /\b[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}\b/g;

/**
 * Paylaşım metninden kişisel hesap bilgilerini (e-posta, kurtarma kodu, iç UID) temizler.
 */
export function sanitizeShareText(input: string): string {
  return String(input || '')
    .replace(EMAIL_PATTERN, '[gizli]')
    .replace(RECOVERY_CODE_PATTERN, '[gizli]')
    .replace(/\b(?:uid|accountId|recoveryCode|friendCode)\s*[:=]\s*\S+/gi, '')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

/**
 * Platforma ve mağaza yayın durumuna göre güvenli paylaşım bağlantısını döner.
 * Asla localhost / capacitor://localhost veya yayında olmayan kırık mağaza linki döndürmez.
 */
export function resolvePlatformShareUrl(config: StoreRatingConfig = {}): string {
  const pub = getStorePublicationStatus(config);
  if (pub.isLive && pub.storeUrl) {
    return pub.storeUrl;
  }
  return PUBLIC_WEB_APP_URL;
}

export async function blobToBase64(blob: Blob): Promise<string> {
  if (typeof FileReader !== 'undefined') {
    return new Promise<string>((resolve, reject) => {
      const reader = new FileReader();
      reader.onloadend = () => {
        const result = typeof reader.result === 'string' ? reader.result : '';
        const commaIdx = result.indexOf(',');
        resolve(commaIdx >= 0 ? result.slice(commaIdx + 1) : result);
      };
      reader.onerror = () => reject(new Error('Görsel okunamadı.'));
      reader.readAsDataURL(blob);
    });
  }
  const buf = await blob.arrayBuffer();
  const bytes = new Uint8Array(buf);
  let binary = '';
  for (let i = 0; i < bytes.length; i += 1) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

export type ShareOutcome = 'shared' | 'copied' | 'downloaded' | 'cancelled' | 'unsupported';

export async function shareMatchText(
  params: {
    title: string;
    text: string;
    url?: string;
    platform?: AppPlatform;
    storeConfig?: StoreRatingConfig;
  },
  bridgeOverride?: NativeShareBridge
): Promise<ShareOutcome> {
  const platform = detectAppPlatform(params.platform ?? params.storeConfig?.platform);
  const safeTitle = sanitizeShareText(params.title);
  const safeUrl =
    params.url && /^https:\/\//i.test(params.url) && !/^https:\/\/localhost\b/i.test(params.url)
      ? params.url
      : resolvePlatformShareUrl({ ...params.storeConfig, platform });
  const safeText = sanitizeShareText(params.text);
  const textWithUrl = safeText.includes(safeUrl) ? safeText : `${safeText}\n\n${safeUrl}`;

  const bridge = bridgeOverride ?? NativeSharePlugin;
  if (platform === 'android' || platform === 'ios') {
    try {
      const res = await bridge.share({
        title: safeTitle,
        text: textWithUrl,
        url: safeUrl,
        dialogTitle: safeTitle,
      });
      if (res?.cancelled) return 'cancelled';
      if (res?.ok) return 'shared';
    } catch {
      // Fallback to Web Share API / Clipboard
    }
  }

  if (typeof navigator !== 'undefined' && typeof navigator.share === 'function') {
    try {
      await navigator.share({
        title: safeTitle,
        text: safeText,
        url: safeUrl,
      });
      return 'shared';
    } catch (err) {
      if (err instanceof DOMException && err.name === 'AbortError') {
        return 'cancelled';
      }
    }
  }

  if (typeof navigator !== 'undefined' && navigator.clipboard?.writeText) {
    try {
      await navigator.clipboard.writeText(textWithUrl);
      return 'copied';
    } catch {
      // ignore
    }
  }

  return 'unsupported';
}

export async function shareMatchImageCard(
  params: {
    blob: Blob;
    fileName: string;
    title: string;
    text: string;
    url?: string;
    platform?: AppPlatform;
    storeConfig?: StoreRatingConfig;
  },
  bridgeOverride?: NativeShareBridge
): Promise<ShareOutcome> {
  const platform = detectAppPlatform(params.platform ?? params.storeConfig?.platform);
  const safeTitle = sanitizeShareText(params.title);
  const safeUrl =
    params.url && /^https:\/\//i.test(params.url) && !/^https:\/\/localhost\b/i.test(params.url)
      ? params.url
      : resolvePlatformShareUrl({ ...params.storeConfig, platform });
  const safeText = sanitizeShareText(params.text);
  const textWithUrl = safeText.includes(safeUrl) ? safeText : `${safeText}\n${safeUrl}`;

  const bridge = bridgeOverride ?? NativeSharePlugin;
  if (platform === 'android' || platform === 'ios') {
    try {
      const imageBase64 = await blobToBase64(params.blob);
      const res = await bridge.share({
        title: safeTitle,
        text: textWithUrl,
        url: safeUrl,
        imageBase64,
        fileName: params.fileName,
        dialogTitle: safeTitle,
      });
      if (res?.cancelled) return 'cancelled';
      if (res?.ok) return 'shared';
    } catch {
      // Fallback to Web Share API / download
    }
  }

  if (typeof File !== 'undefined' && typeof navigator !== 'undefined') {
    const file = new File([params.blob], params.fileName, { type: 'image/png' });
    const canShareFiles =
      typeof navigator.share === 'function' &&
      typeof navigator.canShare === 'function' &&
      navigator.canShare({ files: [file] });

    if (canShareFiles) {
      try {
        await navigator.share({
          title: safeTitle,
          text: textWithUrl,
          files: [file],
        });
        return 'shared';
      } catch (err) {
        if (err instanceof DOMException && err.name === 'AbortError') {
          return 'cancelled';
        }
      }
    }
  }

  if (typeof document !== 'undefined' && typeof URL !== 'undefined') {
    const objectUrl = URL.createObjectURL(params.blob);
    const link = document.createElement('a');
    link.href = objectUrl;
    link.download = params.fileName;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    setTimeout(() => URL.revokeObjectURL(objectUrl), 1500);
    return 'downloaded';
  }

  return 'unsupported';
}
