import { getAnalytics, isSupported, logEvent, Analytics } from 'firebase/analytics';
import { isAnalyticsEnabled } from '../game/monetizationFlags';
import type { FirebaseApp } from 'firebase/app';
let analyticsInstance: Analytics | null = null;

export function configureAnalytics(app: FirebaseApp) {
  void isSupported()
    .then((supported) => {
      if (supported && isAnalyticsEnabled()) {
        analyticsInstance = getAnalytics(app);
      }
    })
    .catch(() => {});
}

export function trackScreenView(screenName: string): void {
  if (!isAnalyticsEnabled() || !analyticsInstance) return;
  try {
    logEvent(analyticsInstance, 'screen_view', {
      firebase_screen: screenName,
      firebase_screen_class: screenName,
    });
  } catch {
    // ignore analytics errors
  }
}

export function trackGameEvent(
  eventName: string,
  params?: Record<string, string | number | boolean>
): void {
  if (!isAnalyticsEnabled() || !analyticsInstance) return;
  try {
    logEvent(analyticsInstance, eventName, params);
  } catch {
    // ignore analytics errors
  }
}
