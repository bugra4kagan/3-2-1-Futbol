package com.futbol321.challenge;

import android.content.Intent;
import android.net.Uri;
import android.util.Base64;
import androidx.core.content.FileProvider;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.io.File;
import java.io.FileOutputStream;

/**
 * Native Android Share Sheet bridge using Intent.ACTION_SEND + existing FileProvider.
 * Supports sharing generated PNG match score cards alongside text with zero storage permissions.
 */
@CapacitorPlugin(name = "NativeShare")
public class NativeSharePlugin extends Plugin {
    @PluginMethod
    public void share(PluginCall call) {
        String title = call.getString("title", "3-2-1 Futbol");
        String dialogTitle = call.getString("dialogTitle", title);
        String text = call.getString("text", "");
        String imageBase64 = call.getString("imageBase64", "");
        String fileName = call.getString("fileName", "321-futbol-skor-karti.png");

        String safeFileName = fileName.replaceAll("[^a-zA-Z0-9._-]", "_");
        if (!safeFileName.endsWith(".png")) {
            safeFileName = safeFileName + ".png";
        }

        final String finalFileName = safeFileName;
        getActivity().runOnUiThread(() -> {
            JSObject result = new JSObject();
            try {
                Intent shareIntent = new Intent(Intent.ACTION_SEND);
                if (imageBase64 != null && !imageBase64.isEmpty()) {
                    byte[] decoded = Base64.decode(imageBase64, Base64.DEFAULT);
                    File shareDir = new File(getContext().getCacheDir(), "shared_cards");
                    if (!shareDir.exists()) {
                        shareDir.mkdirs();
                    }
                    File outFile = new File(shareDir, finalFileName);
                    try (FileOutputStream fos = new FileOutputStream(outFile)) {
                        fos.write(decoded);
                        fos.flush();
                    }
                    Uri contentUri = FileProvider.getUriForFile(
                        getContext(),
                        getContext().getPackageName() + ".fileprovider",
                        outFile
                    );
                    shareIntent.setType("image/png");
                    shareIntent.putExtra(Intent.EXTRA_STREAM, contentUri);
                    shareIntent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    if (text != null && !text.isEmpty()) {
                        shareIntent.putExtra(Intent.EXTRA_TEXT, text);
                    }
                    if (title != null && !title.isEmpty()) {
                        shareIntent.putExtra(Intent.EXTRA_SUBJECT, title);
                    }
                } else {
                    shareIntent.setType("text/plain");
                    shareIntent.putExtra(Intent.EXTRA_SUBJECT, title);
                    shareIntent.putExtra(Intent.EXTRA_TEXT, text);
                }

                Intent chooser = Intent.createChooser(shareIntent, dialogTitle);
                chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                getContext().startActivity(chooser);
                result.put("ok", true);
                call.resolve(result);
            } catch (Exception ex) {
                result.put("ok", false);
                result.put("code", "SHARE_FAILED");
                result.put("message", ex.getMessage());
                call.resolve(result);
            }
        });
    }
}
