package com.example.spending_tracker

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // Android가 이메일 앱을 선택하도록 시스템 선택기를 연다.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 카메라 권한을 다시 허용할 수 있도록 이 앱의 설정을 연다.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dadali/app_settings").setMethodCallHandler { call, result ->
            if (call.method != "open") {
                result.notImplemented()
            } else {
                try {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dadali/email_app").setMethodCallHandler { call, result ->
            if (call.method != "open" && call.method != "openGmail") {
                result.notImplemented()
            } else {
                try {
                    if (call.method == "openGmail") {
                        val intent = packageManager.getLaunchIntentForPackage("com.google.android.gm")
                        if (intent == null) result.success(false) else { startActivity(intent); result.success(true) }
                    } else {
                        val intent = Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_EMAIL)
                        startActivity(Intent.createChooser(intent, "Open email app"))
                        result.success(true)
                    }
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
        }
    }
}
