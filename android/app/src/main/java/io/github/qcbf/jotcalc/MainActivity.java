package io.github.qcbf.jotcalc;

import android.content.Context;
import android.media.AudioAttributes;
import android.os.Build;
import android.os.VibrationAttributes;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.os.VibratorManager;
import android.provider.Settings;
import androidx.core.view.WindowCompat;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    private static final AudioAttributes LEGACY_TOUCH_ATTRIBUTES = new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build();

    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        Context context = getApplicationContext();
        MethodChannel channel = new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(),
                "io.github.qcbf.jotcalc/button_vibration");
        channel.setMethodCallHandler((call, result) -> {
            if (!"vibrate".equals(call.method)) {
                result.notImplemented();
                return;
            }
            Integer durationMs = call.argument("durationMs");
            Integer amplitude = call.argument("amplitude");
            if (durationMs == null || durationMs <= 0
                    || amplitude == null || amplitude < 1 || amplitude > 255) {
                result.error("invalid_vibration", "Invalid duration or amplitude.", null);
                return;
            }
            vibrateButton(context, durationMs, amplitude);
            result.success(null);
        });
    }

    @SuppressWarnings("deprecation")
    private static void vibrateButton(Context context, int durationMs, int amplitude) {
        if (Settings.System.getInt(context.getContentResolver(),
                Settings.System.HAPTIC_FEEDBACK_ENABLED, 1) == 0) {
            return;
        }

        Vibrator vibrator;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            VibratorManager manager = context.getSystemService(VibratorManager.class);
            vibrator = manager != null ? manager.getDefaultVibrator() : null;
        } else {
            vibrator = context.getSystemService(Vibrator.class);
        }
        if (vibrator == null || !vibrator.hasVibrator()) {
            return;
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            vibrator.vibrate(durationMs, LEGACY_TOUCH_ATTRIBUTES);
            return;
        }

        int supportedAmplitude = vibrator.hasAmplitudeControl()
                ? amplitude : VibrationEffect.DEFAULT_AMPLITUDE;
        VibrationEffect effect = VibrationEffect.createOneShot(durationMs, supportedAmplitude);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            vibrator.vibrate(effect,
                    VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH));
        } else {
            vibrator.vibrate(effect, LEGACY_TOUCH_ATTRIBUTES);
        }
    }

    @Override
    public void onPostResume() {
        super.onPostResume();
        // Flutter's edge-to-edge mode starts at Android 10.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                && Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            WindowCompat.setDecorFitsSystemWindows(getWindow(), false);
        }
    }
}
