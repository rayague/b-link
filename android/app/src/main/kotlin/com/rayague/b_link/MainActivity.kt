package com.rayague.b_link

import android.app.UiModeManager
import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var routes: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PresenceChannel.register(this, flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "b_link/theme").setMethodCallHandler { call, result ->
            if (call.method == "set") { launchTheme(call.arguments as? String); result.success(null) } else result.notImplemented()
        }
        // Écran demandé par un raccourci ou une notification native.
        routes = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "b_link/route").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "take") result.success(take(intent)) else result.notImplemented()
            }
        }
    }

    /**
     * Thème choisi dans B-Link : l'écran de lancement prend la même teinte
     * (Android 12+). « Système » : on suit le téléphone.
     */
    private fun launchTheme(mode: String?) {
        if (Build.VERSION.SDK_INT < 31) return
        getSystemService(UiModeManager::class.java)?.setApplicationNightMode(
            when (mode) {
                "dark" -> UiModeManager.MODE_NIGHT_YES
                "system" -> UiModeManager.MODE_NIGHT_AUTO
                else -> UiModeManager.MODE_NIGHT_NO
            }
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        take(intent)?.let { routes?.invokeMethod("open", it) }
    }

    override fun onResume() {
        super.onResume()
        // Autorisation accordée depuis : la surveillance du carnet reprend.
        NewContactWatcher.start(applicationContext)
    }

    /** À consommer une seule fois. */
    private fun take(intent: Intent?): String? =
        intent?.getStringExtra(ROUTE)?.also { intent.removeExtra(ROUTE) }

    companion object {
        private const val ROUTE = "b_link_route"

        fun route(context: Context, route: String?): Intent =
            Intent(context, MainActivity::class.java).setAction(Intent.ACTION_MAIN)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra(ROUTE, route)
    }
}
