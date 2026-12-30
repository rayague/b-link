package com.rayague.b_link

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Voir lib/services/home_widget_service.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "b_link/home_widget")
            .setMethodCallHandler { call, result ->
                if (call.method == "refresh") {
                    BirthdayWidget.refresh(applicationContext)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
