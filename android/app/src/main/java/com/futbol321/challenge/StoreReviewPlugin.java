package com.futbol321.challenge;

import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.net.Uri;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

/**
 * Native Android Google Play rating bridge.
 * Opens the official Google Play Store listing via market:// with HTTPS fallback.
 * Never invoked when the app is unpublished; zero extra SDKs or permissions required.
 */
@CapacitorPlugin(name = "StoreReview")
public class StoreReviewPlugin extends Plugin {
    @PluginMethod
    public void requestReview(PluginCall call) {
        String packageId = call.getString("packageId", getContext().getPackageName());
        String fallbackUrl = call.getString(
            "storeUrl",
            "https://play.google.com/store/apps/details?id=" + packageId
        );

        getActivity().runOnUiThread(() -> {
            JSObject result = new JSObject();
            try {
                Intent marketIntent = new Intent(
                    Intent.ACTION_VIEW,
                    Uri.parse("market://details?id=" + packageId)
                );
                marketIntent.setPackage("com.android.vending");
                marketIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                getContext().startActivity(marketIntent);
                result.put("ok", true);
                result.put("method", "google_play_app");
                call.resolve(result);
            } catch (ActivityNotFoundException ex) {
                try {
                    Intent webIntent = new Intent(Intent.ACTION_VIEW, Uri.parse(fallbackUrl));
                    webIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    getContext().startActivity(webIntent);
                    result.put("ok", true);
                    result.put("method", "google_play_web");
                    call.resolve(result);
                } catch (Exception webEx) {
                    result.put("ok", false);
                    result.put("code", "STORE_OPEN_FAILED");
                    result.put("message", "Google Play değerlendirme sayfası açılamadı.");
                    call.resolve(result);
                }
            } catch (Exception ex) {
                result.put("ok", false);
                result.put("code", "STORE_OPEN_FAILED");
                result.put("message", ex.getMessage());
                call.resolve(result);
            }
        });
    }
}
